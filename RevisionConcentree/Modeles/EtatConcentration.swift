import SwiftUI

/// État de concentration affiché dans le volet caméra.
enum EtatConcentration: Equatable {
    /// L'utilisateur est concentré, aucun signe de déconcentration.
    case concentre
    /// Un signe de déconcentration est apparu, mais le délai n'est pas encore écoulé.
    case attention
    /// La déconcentration est confirmée : le timer est mis en pause.
    case pause

    /// Couleur associée à l'état.
    var couleur: Color {
        switch self {
        case .concentre: return .green
        case .attention: return .orange
        case .pause: return .red
        }
    }

    /// Libellé court affiché à l'utilisateur.
    var libelle: String {
        switch self {
        case .concentre: return "Concentré"
        case .attention: return "Attention"
        case .pause: return "Pause"
        }
    }
}

/// Raison d'une déconcentration détectée.
enum RaisonDeconcentration: Equatable {
    /// Aucun visage n'est détecté dans l'image.
    case aucunVisage
    /// Un téléphone est visible.
    case telephoneDetecte
    /// La tête est fortement baissée.
    case teteBaissee

    /// Message explicatif affiché à l'utilisateur.
    var message: String {
        switch self {
        case .aucunVisage: return "Aucun visage détecté"
        case .telephoneDetecte: return "Téléphone détecté"
        case .teteBaissee: return "Tête baissée"
        }
    }
}

/// Résultat de l'analyse d'une image par la caméra.
struct ResultatAnalyse: Equatable {
    /// Un visage a été détecté dans l'image.
    var visageDetecte: Bool
    /// Un téléphone a été détecté dans l'image.
    var telephoneDetecte: Bool
    /// La tête est détectée comme fortement baissée.
    var teteBaissee: Bool
    /// Moment où l'image a été analysée.
    var horodatage: Date
}

/// Statut de l'autorisation d'accès à la caméra.
enum StatutAutorisationCamera: Equatable {
    /// L'utilisateur n'a pas encore répondu à la demande d'accès.
    case nonDeterminee
    /// L'accès à la caméra est accordé.
    case autorisee
    /// L'accès à la caméra a été refusé.
    case refusee
    /// L'accès est limité par une règle système (contrôle parental, MDM…).
    case restreinte
}
