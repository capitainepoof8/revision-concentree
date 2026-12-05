import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Gère les notes et les précis de chaque section d'une roadmap.
///
/// Un seul fichier .md par matière, dans Application Support (l'app est sandboxée :
/// on n'écrit pas à côté des documents de l'utilisateur). Le fichier contient une
/// rubrique par section ; la relecture se fait UNIQUEMENT grâce aux marqueurs
/// `<!-- notes:N:debut -->` … `<!-- notes:N:fin -->`, si bien que l'utilisateur
/// peut écrire des titres Markdown dans ses notes sans casser l'analyse.
@MainActor
final class GestionnaireNotes: ObservableObject {

    // MARK: - Types

    enum FormatFiche {
        case markdown, pdf
    }

    // MARK: - État publié

    @Published private(set) var roadmap: Roadmap?
    /// Clé = ordre de la section. Peut aussi contenir des sections absentes de la roadmap (conservées).
    @Published private(set) var notesParSection: [Int: String] = [:]
    @Published private(set) var precisParSection: [Int: String] = [:]
    @Published private(set) var derniereSauvegarde: Date?
    @Published var erreur: String?

    // MARK: - État privé

    private var sauvegardeEnAttente: DispatchWorkItem?
    private let dossierNotes: URL

    // MARK: - Initialisation

    init() {
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory,
                                                    in: .userDomainMask,
                                                    appropriateFor: nil,
                                                    create: true))
            ?? FileManager.default.temporaryDirectory
        dossierNotes = support
            .appendingPathComponent("RevisionConcentree", isDirectory: true)
            .appendingPathComponent("Notes", isDirectory: true)
    }

    // MARK: - Fichier de la matière

    /// Fichier .md de la matière courante.
    var urlFichier: URL? {
        guard let roadmap else { return nil }
        return dossierNotes.appendingPathComponent(Self.normaliser(roadmap.matiere) + ".md")
    }

    /// Minuscules, sans accents, caractères non alphanumériques remplacés par « - », tirets fusionnés.
    private static func normaliser(_ nom: String) -> String {
        let sansAccents = nom.folding(options: .diacriticInsensitive, locale: .current).lowercased()
        var resultat = ""
        var dernierEstTiret = false
        for caractere in sansAccents {
            if caractere.isLetter || caractere.isNumber {
                resultat.append(caractere)
                dernierEstTiret = false
            } else if !dernierEstTiret {
                resultat.append("-")
                dernierEstTiret = true
            }
        }
        let nettoye = resultat.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return nettoye.isEmpty ? "matiere" : nettoye
    }

    // MARK: - Chargement

    func chargerRoadmap(_ roadmap: Roadmap) {
        // On ne perd jamais les notes de la matière précédente.
        sauvegarderMaintenant()

        self.roadmap = roadmap
        notesParSection = [:]
        precisParSection = [:]
        derniereSauvegarde = nil

        guard let url = urlFichier,
              FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let contenu = try String(contentsOf: url, encoding: .utf8)
            let (notes, precis) = Self.analyser(contenu)
            notesParSection = notes
            precisParSection = precis
        } catch {
            erreur = "Impossible de lire le fichier de notes : \(error.localizedDescription)"
        }
    }

    func dechargerRoadmap() {
        sauvegarderMaintenant()
        roadmap = nil
        notesParSection = [:]
        precisParSection = [:]
        derniereSauvegarde = nil
    }

    // MARK: - Accès aux textes

    func notes(pour ordre: Int) -> String { notesParSection[ordre] ?? "" }

    func definirNotes(_ texte: String, pour ordre: Int) {
        guard notes(pour: ordre) != texte else { return }
        notesParSection[ordre] = texte
        programmerSauvegarde()
    }

    func precis(pour ordre: Int) -> String { precisParSection[ordre] ?? "" }

    func definirPrecis(_ texte: String, pour ordre: Int) {
        guard precis(pour: ordre) != texte else { return }
        precisParSection[ordre] = texte
        programmerSauvegarde()
    }

    func liaisonNotes(ordre: Int) -> Binding<String> {
        Binding(get: { self.notes(pour: ordre) },
                set: { self.definirNotes($0, pour: ordre) })
    }

    func liaisonPrecis(ordre: Int) -> Binding<String> {
        Binding(get: { self.precis(pour: ordre) },
                set: { self.definirPrecis($0, pour: ordre) })
    }

    func precisRedige(ordre: Int) -> Bool {
        !precis(pour: ordre).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func nombreMots(_ texte: String) -> Int {
        texte.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    // MARK: - Sauvegarde

    private func programmerSauvegarde() {
        sauvegardeEnAttente?.cancel()
        let tache = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.sauvegarderMaintenant() }
        }
        sauvegardeEnAttente = tache
        DispatchQueue.main.asyncAfter(deadline: .now() + Constantes.delaiSauvegardeAutomatique,
                                      execute: tache)
    }

    func sauvegarderMaintenant() {
        sauvegardeEnAttente?.cancel()
        sauvegardeEnAttente = nil
        guard roadmap != nil, let url = urlFichier else { return }

        let toutVide = notesParSection.values.allSatisfy { $0.isEmpty }
            && precisParSection.values.allSatisfy { $0.isEmpty }
        // Pas de fichier créé pour rien.
        if toutVide && !FileManager.default.fileExists(atPath: url.path) { return }

        do {
            try FileManager.default.createDirectory(at: dossierNotes, withIntermediateDirectories: true)
            try genererFichierMatiere().write(to: url, atomically: true, encoding: .utf8)
            derniereSauvegarde = Date()
        } catch {
            erreur = "Impossible de sauvegarder les notes : \(error.localizedDescription)"
        }
    }

    // MARK: - Écriture / analyse du fichier .md

    private static func marqueur(_ type: String, _ ordre: Int, _ bord: String) -> String {
        "<!-- \(type):\(ordre):\(bord) -->"
    }

    /// Bloc « Notes » + « Précis » d'une section, avec les marqueurs.
    private func blocTextes(ordre: Int) -> String {
        var s = "### Notes\n"
        s += Self.marqueur("notes", ordre, "debut") + "\n"
        s += notes(pour: ordre) + "\n"
        s += Self.marqueur("notes", ordre, "fin") + "\n\n"
        s += "### Précis\n"
        s += Self.marqueur("precis", ordre, "debut") + "\n"
        s += precis(pour: ordre) + "\n"
        s += Self.marqueur("precis", ordre, "fin") + "\n\n"
        return s
    }

    private func genererFichierMatiere() -> String {
        guard let roadmap else { return "" }
        let date = Date().formatted(date: .long, time: .shortened)
        var s = "# \(roadmap.matiere) — Notes de révision\n\n"
        s += "> Fichier mis à jour automatiquement par Révision Concentrée le \(date)\n\n"

        let ordresRoadmap = Set(roadmap.sections.map { $0.ordre })
        for section in roadmap.sections.sorted(by: { $0.ordre < $1.ordre }) {
            s += "## Section \(section.ordre) : \(section.titre)\n\n"
            s += blocTextes(ordre: section.ordre)
        }

        // Sections retirées de la roadmap : on les garde pour ne jamais perdre de texte.
        let orphelins = Set(notesParSection.keys).union(precisParSection.keys)
            .subtracting(ordresRoadmap)
            .filter { !notes(pour: $0).isEmpty || !precis(pour: $0).isEmpty }
            .sorted()
        if !orphelins.isEmpty {
            s += "## Sections retirées de la roadmap\n\n"
            for ordre in orphelins {
                s += "#### Ancienne section \(ordre)\n\n"
                s += blocTextes(ordre: ordre)
            }
        }
        return s
    }

    /// Extrait les textes entre marqueurs, sans tenir compte des titres Markdown.
    static func analyser(_ contenu: String) -> (notes: [Int: String], precis: [Int: String]) {
        var notes: [Int: String] = [:]
        var precis: [Int: String] = [:]
        guard let regex = try? NSRegularExpression(pattern: "<!-- (notes|precis):(\\d+):debut -->") else {
            return (notes, precis)
        }
        let nsContenu = contenu as NSString
        let correspondances = regex.matches(in: contenu, range: NSRange(location: 0, length: nsContenu.length))
        var finPrecedente = 0
        for correspondance in correspondances {
            // Ignore un marqueur situé dans un texte déjà extrait.
            if correspondance.range.location < finPrecedente { continue }
            let type = nsContenu.substring(with: correspondance.range(at: 1))
            guard let ordre = Int(nsContenu.substring(with: correspondance.range(at: 2))) else { continue }
            let debut = correspondance.range.location + correspondance.range.length
            let marqueurFin = marqueur(type, ordre, "fin")
            let reste = NSRange(location: debut, length: nsContenu.length - debut)
            let rangFin = nsContenu.range(of: marqueurFin, options: [], range: reste)
            guard rangFin.location != NSNotFound else { continue }
            var texte = nsContenu.substring(with: NSRange(location: debut, length: rangFin.location - debut))
            // Retire uniquement le retour à la ligne ajouté avant et après.
            if texte.hasPrefix("\n") { texte.removeFirst() }
            if texte.hasSuffix("\n") { texte.removeLast() }
            if type == "notes" { notes[ordre] = texte } else { precis[ordre] = texte }
            finPrecedente = rangFin.location + rangFin.length
        }
        return (notes, precis)
    }

    // MARK: - Fiche de révision

    private func sectionsTriees() -> [SectionRoadmap] {
        (roadmap?.sections ?? []).sorted { $0.ordre < $1.ordre }
    }

    func genererFicheMarkdown() -> String {
        guard let roadmap else { return "" }
        let date = Date().formatted(date: .long, time: .omitted)
        var s = "# Fiche de révision : \(roadmap.matiere)\n\n"
        s += "Exportée le \(date)\n\n"
        for section in sectionsTriees() {
            s += "## \(section.ordre). \(section.titre)\n\n"
            s += "*Difficulté : \(section.difficulte.libelle) · \(section.libellePages) · document : \(section.document)*\n\n"
            s += "**Objectifs**\n\n"
            for objectif in section.objectifs { s += "- \(objectif)\n" }
            s += "\n> Consigne : \(section.consignePrecis)\n\n"
            s += precisRedige(ordre: section.ordre) ? precis(pour: section.ordre) : "_Précis non rédigé._"
            s += "\n\n---\n\n"
        }
        return s
    }

    private func genererFichePDFTexte() -> NSAttributedString {
        let resultat = NSMutableAttributedString()
        guard let roadmap else { return resultat }

        let titre: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 22)]
        let titreSection: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 16)]
        let meta: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11),
                                                   .foregroundColor: NSColor.gray]
        let corps: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12)]
        let gras: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 12)]
        let citation: [NSAttributedString.Key: Any] = [
            .font: NSFontManager.shared.convert(NSFont.systemFont(ofSize: 12), toHaveTrait: .italicFontMask)
        ]

        func ajouter(_ texte: String, _ attributs: [NSAttributedString.Key: Any]) {
            resultat.append(NSAttributedString(string: texte, attributes: attributs))
        }

        ajouter("Fiche de révision : \(roadmap.matiere)\n", titre)
        ajouter("Exportée le \(Date().formatted(date: .long, time: .omitted))\n\n", meta)

        for section in sectionsTriees() {
            ajouter("\(section.ordre). \(section.titre)\n", titreSection)
            ajouter("Difficulté : \(section.difficulte.libelle) · \(section.libellePages) · document : \(section.document)\n\n", meta)
            ajouter("Objectifs\n", gras)
            for objectif in section.objectifs { ajouter("•  \(objectif)\n", corps) }
            ajouter("\nConsigne : \(section.consignePrecis)\n\n", citation)
            if precisRedige(ordre: section.ordre) {
                ajouter(precis(pour: section.ordre) + "\n", corps)
            } else {
                ajouter("Précis non rédigé.\n", citation)
            }
            ajouter("\n\n", corps)
        }
        return resultat
    }

    // MARK: - Export

    func exporterFiche(format: FormatFiche) {
        guard let roadmap else {
            erreur = "Aucune roadmap chargée : rien à exporter."
            return
        }
        let panneau = NSSavePanel()
        panneau.canCreateDirectories = true
        switch format {
        case .markdown:
            panneau.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
            panneau.nameFieldStringValue = "Fiche de révision - \(roadmap.matiere).md"
        case .pdf:
            panneau.allowedContentTypes = [.pdf]
            panneau.nameFieldStringValue = "Fiche de révision - \(roadmap.matiere).pdf"
        }
        guard panneau.runModal() == .OK, let destination = panneau.url else { return }

        switch format {
        case .markdown:
            do {
                try genererFicheMarkdown().write(to: destination, atomically: true, encoding: .utf8)
            } catch {
                erreur = "Impossible d'exporter la fiche : \(error.localizedDescription)"
            }
        case .pdf:
            exporterPDF(vers: destination)
        }
    }

    private func exporterPDF(vers url: URL) {
        let largeurPage: CGFloat = 595
        let marge: CGFloat = 50
        let largeurTexte = largeurPage - 2 * marge

        let vue = NSTextView(frame: NSRect(x: 0, y: 0, width: largeurTexte, height: 100))
        vue.textContainerInset = .zero
        vue.textContainer?.containerSize = NSSize(width: largeurTexte, height: .greatestFiniteMagnitude)
        vue.textContainer?.widthTracksTextView = true
        vue.isVerticallyResizable = true
        vue.isHorizontallyResizable = false
        vue.textStorage?.setAttributedString(genererFichePDFTexte())

        // Calcule la hauteur nécessaire pour que toute la fiche soit paginée.
        if let gestionnaire = vue.layoutManager, let conteneur = vue.textContainer {
            gestionnaire.ensureLayout(for: conteneur)
            let hauteur = gestionnaire.usedRect(for: conteneur).height
            vue.setFrameSize(NSSize(width: largeurTexte, height: max(hauteur, 100)))
        }

        let infos = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        infos.paperSize = NSSize(width: 595, height: 842)
        infos.topMargin = marge
        infos.bottomMargin = marge
        infos.leftMargin = marge
        infos.rightMargin = marge
        infos.horizontalPagination = .fit
        infos.verticalPagination = .automatic
        infos.jobDisposition = .save
        infos.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url

        let operation = NSPrintOperation(view: vue, printInfo: infos)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        if !operation.run() {
            erreur = "L'export PDF a échoué."
        }
    }
}
