import SwiftUI

/// Niveau de difficulté d'une section du roadmap.
enum DifficulteSection: String, Codable, CaseIterable {
    case facile, moyenne, difficile

    /// Libellé affiché à l'utilisateur.
    var libelle: String {
        switch self {
        case .facile: return "Facile"
        case .moyenne: return "Moyenne"
        case .difficile: return "Difficile"
        }
    }

    /// Couleur associée à la difficulté.
    var couleur: Color {
        switch self {
        case .facile: return .green
        case .moyenne: return .orange
        case .difficile: return .red
        }
    }
}

/// Une section du roadmap : révision d'un passage du document, puis précis.
struct SectionRoadmap: Codable, Identifiable, Equatable, Hashable {
    let ordre: Int
    let titre: String
    /// Nom de fichier relatif au dossier du roadmap.json, ou chemin absolu.
    let document: String
    /// Une ou deux valeurs : [début, fin].
    let pages: [Int]
    let difficulte: DifficulteSection
    let dureeRevisionMin: Int
    let dureePrecisMin: Int
    let objectifs: [String]
    let consignePrecis: String

    /// Clés JSON en snake_case.
    enum CodingKeys: String, CodingKey {
        case ordre
        case titre
        case document
        case pages
        case difficulte
        case dureeRevisionMin = "duree_revision_min"
        case dureePrecisMin = "duree_precis_min"
        case objectifs
        case consignePrecis = "consigne_precis"
    }

    var id: Int { ordre }

    /// Première page à lire.
    var pageDebut: Int { pages.first ?? 1 }

    /// Dernière page à lire.
    var pageFin: Int { pages.last ?? pageDebut }

    /// Plage de pages (toujours valide, même si les données sont incohérentes).
    var plagePages: ClosedRange<Int> { pageDebut...max(pageDebut, pageFin) }

    /// Libellé lisible : « Page 4 » ou « Pages 1–12 ».
    var libellePages: String {
        pageDebut == pageFin ? "Page \(pageDebut)" : "Pages \(pageDebut)–\(pageFin)"
    }

    /// Durée de la phase de révision, en secondes.
    var dureeRevision: TimeInterval { TimeInterval(dureeRevisionMin * 60) }

    /// Durée de la phase de précis, en secondes.
    var dureePrecis: TimeInterval { TimeInterval(dureePrecisMin * 60) }
}

/// Plan de révision complet importé depuis un fichier JSON.
struct Roadmap: Codable, Equatable {
    let matiere: String
    let dureeTotaleMin: Int
    let pauseEntreSectionsMin: Int
    let sections: [SectionRoadmap]

    /// Clés JSON en snake_case.
    enum CodingKeys: String, CodingKey {
        case matiere
        case dureeTotaleMin = "duree_totale_min"
        case pauseEntreSectionsMin = "pause_entre_sections_min"
        case sections
    }

    /// Durée d'une pause entre deux sections, en secondes.
    var dureePause: TimeInterval { TimeInterval(pauseEntreSectionsMin * 60) }

    /// Somme des révisions, des précis et des pauses ENTRE sections (nombre de sections - 1).
    var dureeCalculeeMin: Int {
        let phases = sections.reduce(0) { $0 + $1.dureeRevisionMin + $1.dureePrecisMin }
        let nombrePauses = max(0, sections.count - 1)
        return phases + nombrePauses * pauseEntreSectionsMin
    }

    /// Durée totale prévue d'après le calcul, en secondes.
    var dureeTotalePrevue: TimeInterval { TimeInterval(dureeCalculeeMin * 60) }
}

/// Phase en cours à l'intérieur d'une section.
enum PhaseSection: Equatable, CaseIterable {
    case revision, precis, pause

    /// Libellé en majuscules.
    var libelle: String {
        switch self {
        case .revision: return "RÉVISION"
        case .precis: return "PRÉCIS"
        case .pause: return "PAUSE"
        }
    }

    /// Libellé utilisé dans les annonces.
    var libelleAnnonce: String {
        switch self {
        case .revision: return "Révision"
        case .precis: return "Précis"
        case .pause: return "Pause"
        }
    }

    /// Couleur de la phase.
    var couleur: Color {
        switch self {
        case .revision: return .blue
        case .precis: return .purple
        case .pause: return .green
        }
    }

    /// Nom du symbole SF Symbols.
    var icone: String {
        switch self {
        case .revision: return "book.fill"
        case .precis: return "pencil.and.outline"
        case .pause: return "cup.and.saucer.fill"
        }
    }

    /// La surveillance de la concentration n'est active que hors pause.
    var detectionActive: Bool {
        self != .pause
    }
}
