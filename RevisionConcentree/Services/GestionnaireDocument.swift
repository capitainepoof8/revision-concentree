import Foundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Demande à la vue PDF de se placer sur une page.
///
/// Le jeton change à chaque demande : deux demandes successives vers la même
/// page sont ainsi distinctes et la vue réagit à chacune.
struct DemandeNavigationPage: Equatable {
    /// Index (à partir de 0) de la page dans le `PDFDocument` affiché.
    let page: Int
    /// Identifiant unique de la demande.
    let jeton: UUID
}

/// Gère le document de cours affiché (PDF, image, texte), en particulier son
/// ouverture aux pages d'une section du roadmap.
///
/// Sandbox : choisir `roadmap.json` dans un panneau ne donne accès qu'à ce
/// fichier, pas aux documents situés à côté. Quand un document de section est
/// illisible, on demande donc UNE fois par session et par dossier à
/// l'utilisateur d'autoriser le dossier, puis on mémorise un signet
/// security-scoped pour ne plus avoir à le redemander aux lancements suivants.
@MainActor
final class GestionnaireDocument: ObservableObject {

    // MARK: - Types

    enum TypeDocument: Equatable {
        case pdf, image, texte
    }

    /// Types de fichiers que l'on peut ouvrir.
    static let typesAcceptes: [UTType] = {
        var types: [UTType] = [.pdf, .image, .plainText, .text]
        if let markdown = UTType(filenameExtension: "md") {
            types.append(markdown)
        }
        return types
    }()

    // MARK: - État publié

    @Published private(set) var documentURL: URL?
    @Published private(set) var typeDocument: TypeDocument?
    /// PDF affiché : le document complet, ou une copie ne contenant que les pages de la section.
    @Published private(set) var documentPDF: PDFDocument?
    @Published private(set) var image: NSImage?
    @Published private(set) var contenuTexte: String?

    /// Pages de la section demandées (numérotation à partir de 1, dans le document original).
    @Published private(set) var plagePages: ClosedRange<Int>?

    /// Dernière demande de navigation adressée à la vue PDF.
    @Published private(set) var demandeNavigation: DemandeNavigationPage?

    /// Nom du fichier quand le document d'une section n'a pas pu être ouvert.
    @Published private(set) var documentIntrouvable: String?

    @Published var erreur: String?

    /// Si vrai, un PDF ouvert avec une plage n'affiche que les pages de la section.
    @Published var afficherUniquementPagesSection: Bool {
        didSet {
            guard afficherUniquementPagesSection != oldValue else { return }
            UserDefaults.standard.set(afficherUniquementPagesSection,
                                      forKey: Constantes.cleAfficherUniquementPagesSection)
            // Recharge le document courant avec la même plage, selon le nouveau mode.
            if let url = documentURL, typeDocument == .pdf {
                charger(url: url, pages: plagePages)
            }
        }
    }

    // MARK: - État privé

    /// Fichier dont on a démarré l'accès security-scoped (ouvert individuellement).
    private var urlAccesFichier: URL?

    /// Dossiers dont l'accès security-scoped est ouvert pour toute la vie de l'app.
    private var dossiersAutorises: [URL] = []

    /// Dossiers pour lesquels on a déjà demandé l'accès pendant cette session
    /// (évite toute boucle de panneaux).
    private var dossiersDejaDemandes: Set<String> = []

    /// Nombre de pages du PDF original (avant extraction de la plage).
    private var nombrePagesOriginal: Int = 0

    /// Plage réellement affichée, bornée au nombre de pages, quand on n'affiche
    /// QUE les pages de la section (nil si le document complet est affiché).
    private var plageExtraite: ClosedRange<Int>?

    /// Plage bornée au document, utilisée pour le libellé (mode complet ou extrait).
    private var plageBornee: ClosedRange<Int>?

    // MARK: - Propriétés calculées

    var nomDocument: String {
        documentURL?.lastPathComponent ?? "Aucun document"
    }

    /// Exemple : « Pages 1–12 sur 48 » (nil sans PDF ou sans plage valide).
    var libellePagesAffichees: String? {
        guard typeDocument == .pdf, let plage = plageBornee, nombrePagesOriginal > 0 else { return nil }
        if plage.lowerBound == plage.upperBound {
            return "Page \(plage.lowerBound) sur \(nombrePagesOriginal)"
        }
        return "Pages \(plage.lowerBound)–\(plage.upperBound) sur \(nombrePagesOriginal)"
    }

    // MARK: - Initialisation

    init() {
        afficherUniquementPagesSection =
            UserDefaults.standard.object(forKey: Constantes.cleAfficherUniquementPagesSection) as? Bool ?? true
        restaurerSignetsDossiers()
    }

    // MARK: - Signets de dossiers

    /// Signets mémorisés : chemin du dossier -> données du signet.
    private var signetsMemorises: [String: Data] {
        get {
            UserDefaults.standard.dictionary(forKey: Constantes.cleSignetsDossiersDocuments) as? [String: Data] ?? [:]
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Constantes.cleSignetsDossiersDocuments)
        }
    }

    /// Résout chaque signet et ouvre son accès (conservé pendant toute la vie de l'app).
    private func restaurerSignetsDossiers() {
        var signets = signetsMemorises
        var modifie = false
        for (chemin, donnees) in signets {
            var perime = false
            guard let url = try? URL(resolvingBookmarkData: donnees,
                                     options: .withSecurityScope,
                                     relativeTo: nil,
                                     bookmarkDataIsStale: &perime) else {
                // Signet inutilisable (dossier supprimé…) : on l'oublie.
                signets[chemin] = nil
                modifie = true
                continue
            }
            guard url.startAccessingSecurityScopedResource() else { continue }
            dossiersAutorises.append(url)
            // Signet périmé : on le recrée pendant que l'accès est ouvert.
            if perime, let nouveau = try? url.bookmarkData(options: .withSecurityScope,
                                                           includingResourceValuesForKeys: nil,
                                                           relativeTo: nil) {
                signets[chemin] = nil
                signets[url.standardizedFileURL.path] = nouveau
                modifie = true
            }
        }
        if modifie { signetsMemorises = signets }
    }

    /// Vrai si `url` est dans un dossier déjà autorisé par signet.
    private func estCouvertParDossierAutorise(_ url: URL) -> Bool {
        let chemin = url.standardizedFileURL.path
        return dossiersAutorises.contains { dossier in
            let base = dossier.standardizedFileURL.path
            return chemin == base || chemin.hasPrefix(base.hasSuffix("/") ? base : base + "/")
        }
    }

    /// Demande à l'utilisateur d'autoriser un dossier, puis mémorise un signet
    /// security-scoped et ouvre son accès.
    @discardableResult
    func demanderAccesDossier(_ dossier: URL) -> Bool {
        dossiersDejaDemandes.insert(dossier.standardizedFileURL.path)

        let panneau = NSOpenPanel()
        panneau.canChooseDirectories = true
        panneau.canChooseFiles = false
        panneau.allowsMultipleSelection = false
        panneau.directoryURL = dossier
        panneau.prompt = "Autoriser"
        panneau.message = "Autorisez l'accès au dossier contenant les documents de votre roadmap."

        guard panneau.runModal() == .OK, let choisi = panneau.url else { return false }

        do {
            let signet = try choisi.bookmarkData(options: .withSecurityScope,
                                                 includingResourceValuesForKeys: nil,
                                                 relativeTo: nil)
            var signets = signetsMemorises
            signets[choisi.standardizedFileURL.path] = signet
            signetsMemorises = signets
        } catch {
            erreur = "Impossible de mémoriser l'accès au dossier : \(error.localizedDescription)"
        }
        // L'URL du panneau donne déjà accès pendant cette session ; on ouvre
        // malgré tout l'accès scoped pour le conserver jusqu'à la fin de l'app.
        if choisi.startAccessingSecurityScopedResource() {
            dossiersAutorises.append(choisi)
        }
        dossiersDejaDemandes.insert(choisi.standardizedFileURL.path)
        return true
    }

    // MARK: - Ouverture

    /// Choix manuel d'un fichier, sans plage de pages.
    func ouvrirAvecPanneau() {
        let panneau = NSOpenPanel()
        panneau.allowedContentTypes = Self.typesAcceptes
        panneau.allowsMultipleSelection = false
        panneau.canChooseDirectories = false
        panneau.message = "Choisissez un document de cours"
        if panneau.runModal() == .OK, let url = panneau.url {
            ouvrir(url: url)
        }
    }

    /// Ouvre un document, éventuellement aux pages `pages` (numérotation 1).
    /// Si c'est déjà le document ouvert avec la même plage, on se contente de
    /// revenir à la première page.
    @discardableResult
    func ouvrir(url: URL, pages: ClosedRange<Int>? = nil) -> Bool {
        if let actuel = documentURL,
           actuel.standardizedFileURL == url.standardizedFileURL,
           plagePages == pages {
            documentIntrouvable = nil
            if typeDocument == .pdf {
                allerALaPage(plageBornee?.lowerBound ?? 1)
            }
            return true
        }
        return charger(url: url, pages: pages)
    }

    /// Ouvre le document d'une section du roadmap.
    /// - nomFichier : chemin relatif au dossier du roadmap, ou absolu (« / » ou « ~ »).
    @discardableResult
    func ouvrirDocumentDeSection(nomFichier: String, dossier: URL?, pages: ClosedRange<Int>) -> Bool {
        let estAbsolu = nomFichier.hasPrefix("/") || nomFichier.hasPrefix("~")
        let url: URL
        if estAbsolu {
            url = URL(fileURLWithPath: Self.developperTilde(nomFichier))
        } else if let dossier {
            url = dossier.appendingPathComponent(nomFichier)
        } else {
            return echecSection(nomFichier)
        }

        // Fichier illisible : la sandbox bloque peut-être l'accès au dossier.
        // On demande l'autorisation au plus une fois par dossier et par session,
        // et seulement si ce dossier n'est pas déjà couvert par un signet
        // (dans ce cas le fichier est vraiment absent : inutile de redemander).
        if !FileManager.default.isReadableFile(atPath: url.path), let dossier {
            // Chemin absolu : c'est le dossier du fichier lui-même qu'il faut autoriser.
            let dossierCible = estAbsolu ? url.deletingLastPathComponent() : dossier
            let cle = dossierCible.standardizedFileURL.path
            if !dossiersDejaDemandes.contains(cle), !estCouvertParDossierAutorise(url) {
                demanderAccesDossier(dossierCible)
            }
        }

        // Une seule tentative (après l'éventuelle demande d'accès).
        guard FileManager.default.isReadableFile(atPath: url.path),
              ouvrir(url: url, pages: pages) else {
            return echecSection(nomFichier)
        }
        return true
    }

    /// Échec final d'ouverture d'un document de section : pas d'alerte bloquante,
    /// on vide l'affichage et on signale le fichier introuvable.
    private func echecSection(_ nomFichier: String) -> Bool {
        fermer()
        documentIntrouvable = nomFichier
        return false
    }

    /// Développe « ~ » vers le VRAI dossier personnel (dans la sandbox,
    /// `expandingTildeInPath` renverrait le dossier du conteneur).
    private static func developperTilde(_ chemin: String) -> String {
        guard chemin.hasPrefix("~") else { return chemin }
        var maison = NSHomeDirectory()
        if let entree = getpwuid(getuid()), let repertoire = entree.pointee.pw_dir {
            maison = String(cString: repertoire)
        }
        return maison + chemin.dropFirst()
    }

    /// Charge réellement le document (sans le raccourci « déjà ouvert »).
    @discardableResult
    private func charger(url: URL, pages: ClosedRange<Int>?) -> Bool {
        let accesObtenu = url.startAccessingSecurityScopedResource()
        func relacher() { if accesObtenu { url.stopAccessingSecurityScopedResource() } }

        let type = Self.determinerType(url)
        var nouveauPDF: PDFDocument?
        var nouvelleImage: NSImage?
        var nouveauTexte: String?
        var nombrePages = 0
        var extrait: ClosedRange<Int>?
        var bornee: ClosedRange<Int>?
        var navigation: Int?
        var messageErreur: String?

        switch type {
        case .pdf:
            guard let original = PDFDocument(url: url) else { return echecOuverture(url, relacher) }
            nombrePages = original.pageCount
            nouveauPDF = original

            if let pages {
                // Plage bornée aux pages existantes (les pages hors limites sont ignorées).
                let debut = max(1, pages.lowerBound)
                let fin = min(nombrePages, pages.upperBound)
                if debut <= fin {
                    bornee = debut...fin
                    if afficherUniquementPagesSection {
                        // Nouveau document ne contenant que des copies des pages de la section.
                        let sousDocument = PDFDocument()
                        for numero in debut...fin {
                            if let page = original.page(at: numero - 1)?.copy() as? PDFPage {
                                sousDocument.insert(page, at: sousDocument.pageCount)
                            }
                        }
                        if sousDocument.pageCount > 0 {
                            nouveauPDF = sousDocument
                            extrait = debut...fin
                            navigation = 0
                        } else {
                            navigation = debut - 1
                        }
                    } else {
                        navigation = debut - 1
                    }
                } else {
                    // Plage entièrement hors du document : on affiche tout.
                    messageErreur = "Les pages \(pages.lowerBound)–\(pages.upperBound) n'existent pas dans « \(url.lastPathComponent) » (\(nombrePages) pages) : le document complet est affiché."
                    navigation = 0
                }
            }
        case .image:
            nouvelleImage = NSImage(contentsOf: url)
            if nouvelleImage == nil { return echecOuverture(url, relacher) }
        case .texte:
            if let texte = try? String(contentsOf: url, encoding: .utf8) {
                nouveauTexte = texte
            } else if let texte = try? String(contentsOf: url, encoding: .isoLatin1) {
                nouveauTexte = texte
            } else {
                return echecOuverture(url, relacher)
            }
        case nil:
            erreur = "Format non pris en charge : \(url.lastPathComponent). Choisissez un PDF, une image ou un fichier texte."
            relacher()
            return false
        }

        // Succès : on libère l'ancien accès et on installe le nouveau document.
        // (start/stop sont comptés : un rechargement du même fichier reste équilibré.)
        urlAccesFichier?.stopAccessingSecurityScopedResource()
        urlAccesFichier = accesObtenu ? url : nil

        documentURL = url
        typeDocument = type
        documentPDF = nouveauPDF
        image = nouvelleImage
        contenuTexte = nouveauTexte
        plagePages = pages
        nombrePagesOriginal = nombrePages
        plageExtraite = extrait
        plageBornee = bornee
        documentIntrouvable = nil
        erreur = messageErreur
        if let navigation {
            demandeNavigation = DemandeNavigationPage(page: navigation, jeton: UUID())
        } else {
            demandeNavigation = nil
        }
        return true
    }

    private func echecOuverture(_ url: URL, _ relacher: () -> Void) -> Bool {
        erreur = "Impossible d'ouvrir « \(url.lastPathComponent) »."
        relacher()
        return false
    }

    /// Détermine le type de document d'après l'extension / le type de contenu.
    private static func determinerType(_ url: URL) -> TypeDocument? {
        let type = UTType(filenameExtension: url.pathExtension)
            ?? (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        guard let type else { return nil }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .text) || type.conforms(to: .plainText) { return .texte }
        return nil
    }

    // MARK: - Navigation

    /// Va à la page `numero` (numérotation 1 du document ORIGINAL), convertie
    /// en index dans le document affiché (qui peut ne contenir que la section).
    func allerALaPage(_ numero: Int) {
        guard typeDocument == .pdf, let pdf = documentPDF, pdf.pageCount > 0 else { return }
        let index: Int
        if let extrait = plageExtraite {
            index = numero - extrait.lowerBound
        } else {
            index = numero - 1
        }
        let indexBorne = min(max(0, index), pdf.pageCount - 1)
        demandeNavigation = DemandeNavigationPage(page: indexBorne, jeton: UUID())
    }

    // MARK: - Fermeture

    /// Ferme le document affiché et libère l'accès au fichier.
    func fermer() {
        urlAccesFichier?.stopAccessingSecurityScopedResource()
        urlAccesFichier = nil
        documentURL = nil
        typeDocument = nil
        documentPDF = nil
        image = nil
        contenuTexte = nil
        plagePages = nil
        demandeNavigation = nil
        documentIntrouvable = nil
        nombrePagesOriginal = 0
        plageExtraite = nil
        plageBornee = nil
    }
}
