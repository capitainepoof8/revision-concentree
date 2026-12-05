import XCTest
@testable import RevisionConcentree

@MainActor
final class MinuteurPhaseTests: XCTestCase {

    private func creerMinuteur(duree: TimeInterval = 1200, demarre: Bool = true) -> MinuteurPhase {
        let minuteur = MinuteurPhase()
        minuteur.configurerPhase(duree: duree, demarrerAutomatiquement: demarre)
        return minuteur
    }

    func testConfigurationEtFormat() {
        let minuteur = creerMinuteur(demarre: false)
        XCTAssertEqual(minuteur.etat, .arrete)
        XCTAssertEqual(minuteur.tempsRestantFormate, "20:00")
        XCTAssertEqual(minuteur.dureePhaseFormatee, "20:00")
        XCTAssertEqual(minuteur.progressionPhase, 0, accuracy: 0.0001)
        XCTAssertEqual(minuteur.libelleBoutonPrincipal, "Démarrer")
    }

    func testDecompte() {
        let minuteur = creerMinuteur()
        XCTAssertEqual(minuteur.etat, .enCours)
        minuteur.avancer(de: 60)
        XCTAssertEqual(minuteur.tempsRestant, 1140, accuracy: 0.0001)
        XCTAssertEqual(minuteur.tempsRestantFormate, "19:00")
        XCTAssertEqual(minuteur.tempsConcentre, 60, accuracy: 0.0001)
        XCTAssertEqual(minuteur.progressionPhase, 0.05, accuracy: 0.0001)
    }

    func testFinDePhase() {
        let minuteur = creerMinuteur(duree: 5)
        var appels = 0
        var etatPendantRappel: MinuteurPhase.EtatMinuteur?
        minuteur.surFinPhase = {
            appels += 1
            etatPendantRappel = minuteur.etat
        }
        minuteur.avancer(de: 10)
        XCTAssertEqual(minuteur.etat, .termine)
        XCTAssertEqual(etatPendantRappel, .termine)
        XCTAssertEqual(appels, 1)
        XCTAssertEqual(minuteur.tempsRestant, 0)
        // Plus d'avancement une fois terminé.
        minuteur.avancer(de: 1)
        XCTAssertEqual(appels, 1)
        minuteur.demarrer()
        XCTAssertEqual(minuteur.etat, .termine)
    }

    func testSecondesEntieresDixAUn() {
        let minuteur = creerMinuteur(duree: 12)
        var recues: [Int] = []
        minuteur.surSecondeEntiere = { recues.append($0) }
        for _ in 0..<48 {
            minuteur.avancer(de: 0.25)
        }
        XCTAssertEqual(recues, [10, 9, 8, 7, 6, 5, 4, 3, 2, 1])
    }

    func testCompteAReboursVisible() {
        let minuteur = creerMinuteur(duree: 20)
        minuteur.avancer(de: 10.5) // 9,5 s restantes
        XCTAssertTrue(minuteur.compteAReboursVisible)

        let autre = creerMinuteur(duree: 20)
        autre.avancer(de: 9) // 11 s restantes
        XCTAssertFalse(autre.compteAReboursVisible)
    }

    func testDeconcentrationMetEnPauseAutomatique() {
        let minuteur = creerMinuteur()
        var rappels = 0
        minuteur.surDeconcentration = { rappels += 1 }
        minuteur.appliquerEtatConcentration(.pause)
        XCTAssertEqual(minuteur.etat, .pauseAutomatique)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 1)
        XCTAssertEqual(rappels, 1)
        XCTAssertTrue(minuteur.superpositionVisible)
        // Le temps ne s'écoule pas en pause automatique.
        minuteur.avancer(de: 5)
        XCTAssertEqual(minuteur.tempsRestant, 1200, accuracy: 0.0001)
    }

    func testRepriseSurConcentre() {
        let minuteur = creerMinuteur()
        minuteur.appliquerEtatConcentration(.pause)
        minuteur.appliquerEtatConcentration(.concentre)
        XCTAssertEqual(minuteur.etat, .enCours)
        XCTAssertFalse(minuteur.superpositionVisible)
    }

    func testAttentionSansEffet() {
        let minuteur = creerMinuteur()
        minuteur.appliquerEtatConcentration(.attention)
        XCTAssertEqual(minuteur.etat, .enCours)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 0)
    }

    func testSurveillanceDesactivee() {
        let minuteur = creerMinuteur()
        minuteur.surveillanceActive = false
        minuteur.appliquerEtatConcentration(.pause)
        XCTAssertEqual(minuteur.etat, .enCours)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 0)
        minuteur.avancer(de: 10)
        XCTAssertEqual(minuteur.tempsConcentre, 0, accuracy: 0.0001)
        XCTAssertEqual(minuteur.tempsRestant, 1190, accuracy: 0.0001)
    }

    func testSortieAutomatiqueDePauseAutomatique() {
        let minuteur = creerMinuteur()
        minuteur.appliquerEtatConcentration(.pause)
        XCTAssertEqual(minuteur.etat, .pauseAutomatique)
        minuteur.surveillanceActive = false
        XCTAssertEqual(minuteur.etat, .enCours)
    }

    func testConfigurerPhaseConserveLesCompteurs() {
        let minuteur = creerMinuteur()
        minuteur.avancer(de: 30)
        minuteur.appliquerEtatConcentration(.pause)
        minuteur.appliquerEtatConcentration(.concentre)
        minuteur.configurerPhase(duree: 300, demarrerAutomatiquement: false)
        XCTAssertEqual(minuteur.tempsConcentre, 30, accuracy: 0.0001)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 1)
        XCTAssertEqual(minuteur.tempsRestant, 300, accuracy: 0.0001)
        XCTAssertEqual(minuteur.etat, .arrete)
    }

    func testReinitialiser() {
        let minuteur = creerMinuteur()
        minuteur.avancer(de: 30)
        minuteur.appliquerEtatConcentration(.pause)
        minuteur.reinitialiser()
        XCTAssertEqual(minuteur.etat, .arrete)
        XCTAssertEqual(minuteur.tempsRestant, 1200, accuracy: 0.0001)
        XCTAssertEqual(minuteur.tempsConcentre, 0)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 0)
    }

    func testMettreEnPauseDepuisPauseAutomatique() {
        let minuteur = creerMinuteur()
        minuteur.appliquerEtatConcentration(.pause)
        XCTAssertTrue(minuteur.superpositionVisible)
        minuteur.mettreEnPause()
        XCTAssertEqual(minuteur.etat, .pauseManuelle)
        XCTAssertFalse(minuteur.superpositionVisible)
        XCTAssertEqual(minuteur.libelleBoutonPrincipal, "Reprendre")
    }

    func testDemarrageDejaDeconcentre() {
        let minuteur = creerMinuteur(demarre: false)
        minuteur.appliquerEtatConcentration(.pause)
        minuteur.demarrer()
        XCTAssertEqual(minuteur.etat, .pauseAutomatique)
        XCTAssertEqual(minuteur.nombreDeconcentrations, 0)
    }
}
