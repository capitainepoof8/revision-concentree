import Foundation
import Combine

/// Minuteur d'UNE phase de la roadmap (révision, précis ou pause).
///
/// Un coordinateur enchaîne les phases grâce aux rappels (`surFinPhase`, etc.).
/// Pendant la révision et le précis, le minuteur se met en pause automatiquement
/// quand la concentration est perdue (`EtatConcentration.pause`) et reprend quand
/// elle revient. Pendant la pause, `surveillanceActive` est désactivée.
/// Aucun son ici : les sons sont gérés par les rappels.
@MainActor
final class MinuteurPhase: ObservableObject {

    // MARK: - Types

    enum EtatMinuteur: Equatable {
        /// Phase configurée mais pas démarrée.
        case arrete
        /// Le temps s'écoule.
        case enCours
        /// L'utilisateur a mis la phase en pause.
        case pauseManuelle
        /// Pause suite à une déconcentration détectée.
        case pauseAutomatique
        /// Le temps de la phase est écoulé.
        case termine
    }

    // MARK: - Propriétés publiées

    @Published private(set) var dureePhase: TimeInterval = 0
    @Published private(set) var tempsRestant: TimeInterval = 0

    @Published private(set) var etat: EtatMinuteur = .arrete {
        didSet {
            if oldValue != etat {
                mettreAJourTimerInterne()
            }
        }
    }

    /// Cumul de toute la session, compté seulement en `.enCours` ET surveillance active.
    @Published private(set) var tempsConcentre: TimeInterval = 0

    /// Cumul de toute la session.
    @Published private(set) var nombreDeconcentrations: Int = 0

    /// Désactivée pendant la pause : plus de pause automatique ni de temps concentré.
    @Published var surveillanceActive: Bool = true {
        didSet {
            if !surveillanceActive && etat == .pauseAutomatique {
                etat = .enCours
            }
        }
    }

    // MARK: - Rappels

    var surFinPhase: (() -> Void)?
    /// Appelé à chaque nouvelle seconde entière restante comprise entre 1 et `secondesCompteARebours`.
    var surSecondeEntiere: ((Int) -> Void)?
    var surDeconcentration: (() -> Void)?
    /// Appelé avec le delta de temps concentré à chaque tic où il augmente.
    var surTempsConcentre: ((TimeInterval) -> Void)?

    // MARK: - Propriétés calculées

    var secondesRestantesEntieres: Int { Int(ceil(tempsRestant)) }

    /// Temps restant au format mm:ss, arrondi à la seconde supérieure comme en V1.
    var tempsRestantFormate: String {
        let total = max(0, Int(tempsRestant.rounded(.up)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var dureePhaseFormatee: String {
        let total = max(0, Int(dureePhase.rounded(.up)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    /// Avancement de la phase de 0 à 1.
    var progressionPhase: Double {
        guard dureePhase > 0 else { return 0 }
        return min(1, max(0, 1 - tempsRestant / dureePhase))
    }

    var superpositionVisible: Bool { etat == .pauseAutomatique }

    var compteAReboursVisible: Bool {
        etat == .enCours && tempsRestant > 0
            && secondesRestantesEntieres <= Constantes.secondesCompteARebours
    }

    var libelleBoutonPrincipal: String {
        switch etat {
        case .arrete, .termine: return "Démarrer"
        case .enCours, .pauseAutomatique: return "Pause"
        case .pauseManuelle: return "Reprendre"
        }
    }

    // MARK: - État interne

    private var dernierEtatConcentration: EtatConcentration = .concentre
    private var derniereSecondeEntiere: Int = 0
    private var timerInterne: Timer?
    private var dateDernierTic: Date?
    private let intervalleTic: TimeInterval = 0.25

    // MARK: - Formatage

    /// Formate une durée en mm:ss, ou h:mm:ss au-delà d'une heure.
    static func formater(_ duree: TimeInterval) -> String {
        let totalSecondes = max(0, Int(duree.rounded(.down)))
        let heures = totalSecondes / 3600
        let minutes = (totalSecondes % 3600) / 60
        let secondes = totalSecondes % 60
        if heures > 0 {
            return String(format: "%d:%02d:%02d", heures, minutes, secondes)
        }
        return String(format: "%02d:%02d", minutes, secondes)
    }

    // MARK: - Commandes

    /// Prépare une nouvelle phase. Ne remet pas à zéro les compteurs de la session.
    func configurerPhase(duree: TimeInterval, demarrerAutomatiquement: Bool) {
        dureePhase = max(0, duree)
        tempsRestant = dureePhase
        derniereSecondeEntiere = secondesRestantesEntieres
        if demarrerAutomatiquement {
            etat = etatDeDemarrage()
        } else {
            etat = .arrete
        }
    }

    func demarrer() {
        switch etat {
        case .arrete, .pauseManuelle:
            etat = etatDeDemarrage()
        case .enCours, .pauseAutomatique, .termine:
            return
        }
    }

    func mettreEnPause() {
        guard etat == .enCours || etat == .pauseAutomatique else { return }
        etat = .pauseManuelle
    }

    func basculerDemarrerPause() {
        switch etat {
        case .arrete, .termine, .pauseManuelle:
            demarrer()
        case .enCours, .pauseAutomatique:
            mettreEnPause()
        }
    }

    func reinitialiser() {
        etat = .arrete
        tempsRestant = dureePhase
        derniereSecondeEntiere = secondesRestantesEntieres
        tempsConcentre = 0
        nombreDeconcentrations = 0
    }

    /// Si l'utilisateur est déjà déconcentré, on passe directement en pause
    /// automatique, sans compter de nouvelle déconcentration.
    private func etatDeDemarrage() -> EtatMinuteur {
        (surveillanceActive && dernierEtatConcentration == .pause) ? .pauseAutomatique : .enCours
    }

    // MARK: - Réaction à la concentration

    func appliquerEtatConcentration(_ etatConcentration: EtatConcentration) {
        dernierEtatConcentration = etatConcentration
        guard surveillanceActive else { return }
        switch etatConcentration {
        case .pause:
            if etat == .enCours {
                etat = .pauseAutomatique
                nombreDeconcentrations += 1
                surDeconcentration?()
            }
        case .concentre:
            if etat == .pauseAutomatique {
                etat = .enCours
            }
        case .attention:
            break
        }
    }

    // MARK: - Écoulement du temps

    /// Logique d'un tic, exposée pour les tests.
    func avancer(de secondes: TimeInterval) {
        guard etat == .enCours, secondes > 0 else { return }
        let decompte = min(secondes, tempsRestant)
        tempsRestant = max(0, tempsRestant - secondes)

        if surveillanceActive && decompte > 0 {
            tempsConcentre += decompte
            surTempsConcentre?(decompte)
        }

        let secondeEntiere = secondesRestantesEntieres
        if secondeEntiere != derniereSecondeEntiere {
            derniereSecondeEntiere = secondeEntiere
            if (1...Constantes.secondesCompteARebours).contains(secondeEntiere) {
                surSecondeEntiere?(secondeEntiere)
            }
        }

        if tempsRestant <= 0 {
            tempsRestant = 0
            // État mis à jour AVANT le rappel : le coordinateur reconfigure la phase suivante.
            etat = .termine
            surFinPhase?()
        }
    }

    // MARK: - Timer interne

    private func mettreAJourTimerInterne() {
        if etat == .enCours {
            demarrerTimerInterne()
        } else {
            arreterTimerInterne()
        }
    }

    /// Timer sur la boucle principale en mode `.common` (continue pendant un défilement).
    private func demarrerTimerInterne() {
        arreterTimerInterne()
        dateDernierTic = Date()
        let timer = Timer(timeInterval: intervalleTic, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tic()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        timerInterne = timer
    }

    private func arreterTimerInterne() {
        timerInterne?.invalidate()
        timerInterne = nil
        dateDernierTic = nil
    }

    private func tic() {
        let maintenant = Date()
        let ecoule = maintenant.timeIntervalSince(dateDernierTic ?? maintenant)
        dateDernierTic = maintenant
        avancer(de: ecoule)
    }
}
