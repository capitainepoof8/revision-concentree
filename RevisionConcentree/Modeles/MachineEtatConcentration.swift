import Foundation

/// Machine d'états de concentration, logique PURE et testable.
///
/// Elle ne dépend ni de Vision ni de l'horloge système : le temps est
/// entièrement donné par `ResultatAnalyse.horodatage`. On peut donc la tester
/// en lui fournissant une suite d'analyses aux horodatages choisis.
///
/// Logique anti-faux-positifs :
/// - un problème (pas de visage, téléphone, tête baissée) doit durer SANS
///   INTERRUPTION pendant son délai avant de déclencher la pause. Une seule
///   image correcte remet son compteur à zéro : un clignement, un mouvement
///   rapide ou une image floue isolée ne suffisent donc jamais ;
/// - pendant le délai, l'état est `.attention` (simple avertissement visuel) ;
/// - une fois en pause, il faut des images correctes pendant `delaiReprise`
///   secondes de suite pour revenir à `.concentre` : on évite ainsi une
///   alternance pause / reprise si l'utilisateur est à la limite d'un seuil.
struct MachineEtatConcentration {

    // MARK: - Réglages

    /// Durée sans visage avant la pause.
    var delaiAbsenceVisage: TimeInterval
    /// Durée avec un téléphone visible avant la pause.
    var delaiTelephone: TimeInterval
    /// Durée avec la tête baissée avant la pause.
    var delaiTeteBaissee: TimeInterval
    /// Durée d'images correctes consécutives nécessaire pour reprendre.
    var delaiReprise: TimeInterval
    /// Si faux, la tête baissée n'est jamais considérée comme un problème.
    var detectionTeteBaisseeActive: Bool

    // MARK: - État

    /// État de concentration courant.
    private(set) var etat: EtatConcentration = .concentre
    /// Raison de l'état `.attention` ou `.pause` (nil si concentré).
    private(set) var raison: RaisonDeconcentration? = nil

    /// Horodatage de début de chaque problème en cours (nil si absent sur la dernière image).
    private var debutAbsenceVisage: Date?
    private var debutTelephone: Date?
    private var debutTeteBaissee: Date?

    /// Horodatage de la première image correcte depuis le début de la pause.
    private var debutReprise: Date?

    // MARK: - Initialisation

    init(delaiAbsenceVisage: TimeInterval = Constantes.delaiAbsenceVisage,
         delaiTelephone: TimeInterval = Constantes.delaiTelephoneDetecte,
         delaiTeteBaissee: TimeInterval = Constantes.delaiTeteBaissee,
         delaiReprise: TimeInterval = Constantes.delaiReprise,
         detectionTeteBaisseeActive: Bool = true) {
        self.delaiAbsenceVisage = delaiAbsenceVisage
        self.delaiTelephone = delaiTelephone
        self.delaiTeteBaissee = delaiTeteBaissee
        self.delaiReprise = delaiReprise
        self.detectionTeteBaisseeActive = detectionTeteBaisseeActive
    }

    // MARK: - Mise à jour

    /// Intègre une nouvelle analyse d'image et renvoie le nouvel état.
    @discardableResult
    mutating func mettreAJour(avec resultat: ResultatAnalyse) -> EtatConcentration {
        let instant = resultat.horodatage

        // 1. Problèmes présents sur CETTE image.
        let absence = !resultat.visageDetecte
        let telephone = resultat.telephoneDetecte
        // La tête baissée n'a de sens que si un visage est visible.
        let teteBaissee = resultat.visageDetecte && resultat.teteBaissee && detectionTeteBaisseeActive

        // 2. Mémorise le début de chaque problème ; une image sans le problème
        //    remet son compteur à zéro (anti-faux-positifs).
        debutAbsenceVisage = absence ? (debutAbsenceVisage ?? instant) : nil
        debutTelephone = telephone ? (debutTelephone ?? instant) : nil
        debutTeteBaissee = teteBaissee ? (debutTeteBaissee ?? instant) : nil

        // Problème actuel le plus prioritaire (téléphone, puis tête baissée, puis absence).
        let problemeActuel = Self.prioritaire(telephone: telephone,
                                              teteBaissee: teteBaissee,
                                              absence: absence)

        if etat == .pause {
            // 3a. En pause : on attend des images correctes pendant delaiReprise.
            if let probleme = problemeActuel {
                // Une image incorrecte annule la reprise en cours.
                debutReprise = nil
                raison = probleme
            } else {
                if debutReprise == nil {
                    debutReprise = instant
                }
                if let debut = debutReprise, instant.timeIntervalSince(debut) >= delaiReprise {
                    etat = .concentre
                    raison = nil
                    debutAbsenceVisage = nil
                    debutTelephone = nil
                    debutTeteBaissee = nil
                    debutReprise = nil
                }
            }
            return etat
        }

        // 3b. Hors pause : un problème a-t-il dépassé son délai ?
        let telephoneConfirme = Self.depasse(debutTelephone, delaiTelephone, instant)
        let teteConfirmee = Self.depasse(debutTeteBaissee, delaiTeteBaissee, instant)
        let absenceConfirmee = Self.depasse(debutAbsenceVisage, delaiAbsenceVisage, instant)

        if let probleme = Self.prioritaire(telephone: telephoneConfirme,
                                           teteBaissee: teteConfirmee,
                                           absence: absenceConfirmee) {
            etat = .pause
            raison = probleme
            debutReprise = nil
        } else if let probleme = problemeActuel {
            // Problème en cours mais délai pas encore écoulé : simple avertissement.
            etat = .attention
            raison = probleme
        } else {
            etat = .concentre
            raison = nil
        }
        return etat
    }

    /// Remet la machine à son état initial (les réglages sont conservés).
    mutating func reinitialiser() {
        etat = .concentre
        raison = nil
        debutAbsenceVisage = nil
        debutTelephone = nil
        debutTeteBaissee = nil
        debutReprise = nil
    }

    // MARK: - Outils

    /// Vrai si le problème commencé à `debut` dure depuis au moins `delai`.
    private static func depasse(_ debut: Date?, _ delai: TimeInterval, _ instant: Date) -> Bool {
        guard let debut else { return false }
        return instant.timeIntervalSince(debut) >= delai
    }

    /// Renvoie la raison la plus prioritaire parmi les problèmes indiqués.
    private static func prioritaire(telephone: Bool,
                                    teteBaissee: Bool,
                                    absence: Bool) -> RaisonDeconcentration? {
        if telephone { return .telephoneDetecte }
        if teteBaissee { return .teteBaissee }
        if absence { return .aucunVisage }
        return nil
    }
}
