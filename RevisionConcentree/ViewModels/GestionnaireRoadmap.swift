import Foundation
import AppKit
import UniformTypeIdentifiers

/// Statistiques d'une section de la roadmap.
struct StatistiquesSection: Equatable {
    /// Temps réellement concentré pendant la révision et le précis.
    var tempsConcentre: TimeInterval = 0
    /// Nombre de pauses automatiques dues à une déconcentration.
    var deconcentrations: Int = 0
    /// Vrai une fois le précis de la section terminé (ou la pause qui suit passée).
    var terminee: Bool = false
}

/// Nature d'un changement d'étape de la roadmap.
enum TransitionRoadmap: Equatable {
    /// Nouvelle phase dans la même section (révision -> précis, précis -> pause).
    case nouvellePhase
    /// Passage à la section suivante (en révision).
    case nouvelleSection
    /// La dernière section est terminée.
    case finRoadmap
}

/// État PUR de la progression dans la roadmap : section, phase, statistiques.
///
/// Aucun son, aucune vue, aucune caméra : cette classe est testable unitairement.
/// L'enchaînement d'une section est : RÉVISION -> PRÉCIS -> PAUSE (sauf après la
/// dernière section, et sauf si la pause dure 0 minute) -> section suivante.
@MainActor
final class GestionnaireRoadmap: ObservableObject {

    // MARK: - État publié

    @Published private(set) var roadmap: Roadmap?
    /// Dossier du fichier roadmap.json (les documents y sont cherchés).
    @Published private(set) var dossierRoadmap: URL?
    @Published private(set) var indexSection: Int = 0
    @Published private(set) var phase: PhaseSection = .revision
    @Published private(set) var estTerminee: Bool = false
    /// Statistiques par section (clé = `ordre` de la section).
    @Published private(set) var statistiques: [Int: StatistiquesSection] = [:]
    /// Avertissements non bloquants issus de la validation.
    @Published private(set) var avertissements: [String] = []
    @Published private(set) var dateDebutSession: Date?
    @Published private(set) var dateFinSession: Date?

    /// Message d'erreur du dernier import raté.
    @Published var erreurImport: String?

    // MARK: - Propriétés calculées

    var sectionCourante: SectionRoadmap? {
        guard let sections = roadmap?.sections, sections.indices.contains(indexSection) else { return nil }
        return sections[indexSection]
    }

    var sectionSuivante: SectionRoadmap? {
        guard let sections = roadmap?.sections, sections.indices.contains(indexSection + 1) else { return nil }
        return sections[indexSection + 1]
    }

    var nombreSections: Int { roadmap?.sections.count ?? 0 }

    /// Numéro de la section courante, à partir de 1.
    var numeroSection: Int { indexSection + 1 }

    var nombreSectionsTerminees: Int {
        statistiques.values.filter { $0.terminee }.count
    }

    var statistiquesCourantes: StatistiquesSection {
        guard let ordre = sectionCourante?.ordre else { return StatistiquesSection() }
        return statistiques[ordre] ?? StatistiquesSection()
    }

    /// Durée prévue de la phase courante, en secondes.
    var dureePhaseCourante: TimeInterval {
        guard let roadmap, let section = sectionCourante else { return 0 }
        switch phase {
        case .revision: return section.dureeRevision
        case .precis: return section.dureePrecis
        case .pause: return roadmap.dureePause
        }
    }

    /// Avancement global de 0 à 1 : durées prévues des phases déjà passées,
    /// plus le temps écoulé dans la phase courante, rapportés à la durée totale prévue.
    func progressionGlobale(tempsEcoulePhase: TimeInterval) -> Double {
        if estTerminee { return 1 }
        guard let roadmap, roadmap.dureeTotalePrevue > 0 else { return 0 }

        var passe: TimeInterval = 0
        // Sections entièrement passées : révision + précis + pause qui les suit.
        for index in 0..<min(indexSection, roadmap.sections.count) {
            let section = roadmap.sections[index]
            passe += section.dureeRevision + section.dureePrecis
            // Une pause suit chaque section sauf la dernière.
            if index < roadmap.sections.count - 1 {
                passe += roadmap.dureePause
            }
        }
        // Phases déjà passées dans la section courante.
        if let section = sectionCourante {
            switch phase {
            case .revision: break
            case .precis: passe += section.dureeRevision
            case .pause: passe += section.dureeRevision + section.dureePrecis
            }
        }
        passe += max(0, tempsEcoulePhase)
        return min(1, max(0, passe / roadmap.dureeTotalePrevue))
    }

    /// Durée de la session : jusqu'à la fin si elle est terminée, sinon jusqu'à maintenant.
    var tempsTotalSession: TimeInterval {
        guard let debut = dateDebutSession else { return 0 }
        return max(0, (dateFinSession ?? Date()).timeIntervalSince(debut))
    }

    // MARK: - Import

    /// Demande à l'utilisateur de choisir un fichier roadmap.json puis l'importe.
    @discardableResult
    func importerAvecPanneau() -> Bool {
        let panneau = NSOpenPanel()
        panneau.allowedContentTypes = [.json]
        panneau.allowsMultipleSelection = false
        panneau.canChooseDirectories = false
        panneau.canChooseFiles = true
        panneau.message = "Choisissez le fichier roadmap.json de votre plan de révision"
        guard panneau.runModal() == .OK, let url = panneau.url else { return false }
        return importer(url: url)
    }

    /// Lit et valide un fichier roadmap. En cas d'échec, l'état actuel est conservé
    /// et `erreurImport` contient un message clair.
    @discardableResult
    func importer(url: URL) -> Bool {
        // Accès sandbox au fichier choisi (sans effet s'il n'est pas security-scoped).
        let acces = url.startAccessingSecurityScopedResource()
        defer { if acces { url.stopAccessingSecurityScopedResource() } }

        let donnees: Data
        do {
            donnees = try Data(contentsOf: url)
        } catch {
            erreurImport = "Impossible de lire « \(url.lastPathComponent) » : \(error.localizedDescription)"
            return false
        }

        do {
            let dossier = url.deletingLastPathComponent()
            let resultat = try ValidateurRoadmap.valider(donnees: donnees, dossierDocuments: dossier)
            charger(resultat.roadmap, dossier: dossier, avertissements: resultat.avertissements)
            return true
        } catch {
            // ErreurRoadmap fournit déjà un message lisible en français.
            erreurImport = error.localizedDescription
            return false
        }
    }

    /// Installe une roadmap et réinitialise toute la progression (utilisée aussi par les tests).
    func charger(_ roadmap: Roadmap, dossier: URL?, avertissements: [String] = []) {
        self.roadmap = roadmap
        self.dossierRoadmap = dossier
        self.avertissements = avertissements
        erreurImport = nil
        reinitialiser()
    }

    // MARK: - Enchaînement

    /// Fin normale de la phase courante : passe à l'étape suivante.
    @discardableResult
    func passerPhaseSuivante() -> TransitionRoadmap {
        guard !estTerminee, let roadmap, let section = sectionCourante else { return .finRoadmap }

        switch phase {
        case .revision:
            phase = .precis
            return .nouvellePhase

        case .precis:
            marquerTerminee(section)
            if indexSection >= roadmap.sections.count - 1 {
                return terminerRoadmap()
            }
            if roadmap.dureePause > 0 {
                // Pause entre deux sections : même index de section.
                phase = .pause
                return .nouvellePhase
            }
            // Pas de pause : on enchaîne directement sur la section suivante.
            allerALaSuivante()
            return .nouvelleSection

        case .pause:
            allerALaSuivante()
            return .nouvelleSection
        }
    }

    /// Bouton « Section suivante » : saute à la section suivante. La section
    /// courante n'est comptée comme terminée que si l'on était déjà en pause.
    @discardableResult
    func passerSectionSuivante() -> TransitionRoadmap {
        guard !estTerminee, let roadmap, let section = sectionCourante else { return .finRoadmap }
        if phase == .pause {
            marquerTerminee(section)
        }
        if indexSection >= roadmap.sections.count - 1 {
            return terminerRoadmap()
        }
        allerALaSuivante()
        return .nouvelleSection
    }

    /// Va directement à une section (index borné), en révision.
    func allerASection(index: Int) {
        guard nombreSections > 0 else { return }
        indexSection = min(max(0, index), nombreSections - 1)
        phase = .revision
        estTerminee = false
        dateFinSession = nil
    }

    private func allerALaSuivante() {
        indexSection += 1
        phase = .revision
    }

    private func terminerRoadmap() -> TransitionRoadmap {
        estTerminee = true
        dateFinSession = Date()
        return .finRoadmap
    }

    private func marquerTerminee(_ section: SectionRoadmap) {
        statistiques[section.ordre, default: StatistiquesSection()].terminee = true
    }

    // MARK: - Statistiques

    /// Mémorise l'heure de début de la session (au premier démarrage seulement).
    func marquerDebutSessionSiBesoin() {
        if dateDebutSession == nil {
            dateDebutSession = Date()
        }
    }

    /// Ajoute du temps concentré à la section courante (ignoré pendant la pause).
    func enregistrerTempsConcentre(_ delta: TimeInterval) {
        guard delta > 0, phase != .pause, !estTerminee, let ordre = sectionCourante?.ordre else { return }
        statistiques[ordre, default: StatistiquesSection()].tempsConcentre += delta
    }

    /// Compte une déconcentration sur la section courante (ignorée pendant la pause).
    func enregistrerDeconcentration() {
        guard phase != .pause, !estTerminee, let ordre = sectionCourante?.ordre else { return }
        statistiques[ordre, default: StatistiquesSection()].deconcentrations += 1
    }

    // MARK: - Réinitialisation

    /// Repart du début de la roadmap actuelle (statistiques et dates effacées).
    func reinitialiser() {
        indexSection = 0
        phase = .revision
        estTerminee = false
        statistiques = [:]
        dateDebutSession = nil
        dateFinSession = nil
    }

    /// Décharge complètement la roadmap.
    func fermerRoadmap() {
        roadmap = nil
        dossierRoadmap = nil
        avertissements = []
        erreurImport = nil
        reinitialiser()
    }
}
