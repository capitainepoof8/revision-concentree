import XCTest
@testable import RevisionConcentree

/// Tests unitaires de `MachineEtatConcentration`.
///
/// Le temps est entièrement fourni par les horodatages des analyses :
/// aucun test n'attend réellement. Les délais sont passés explicitement
/// (3 s absence, 2 s téléphone, 2 s tête baissée, 2 s reprise) pour ne pas
/// dépendre de `Constantes`.
final class MachineEtatConcentrationTests: XCTestCase {

    // MARK: - Outils

    /// Date de référence fixe pour tous les tests.
    private let referenceTemps = Date(timeIntervalSinceReferenceDate: 0)

    /// Construit une analyse à l'instant `t` (en secondes après la référence).
    private func resultat(t: TimeInterval,
                          visage: Bool = true,
                          telephone: Bool = false,
                          teteBaissee: Bool = false) -> ResultatAnalyse {
        ResultatAnalyse(visageDetecte: visage,
                        telephoneDetecte: telephone,
                        teteBaissee: teteBaissee,
                        horodatage: referenceTemps.addingTimeInterval(t))
    }

    /// Machine avec les délais de référence des tests.
    private func machine(detectionTeteBaisseeActive: Bool = true) -> MachineEtatConcentration {
        MachineEtatConcentration(delaiAbsenceVisage: 3.0,
                                 delaiTelephone: 2.0,
                                 delaiTeteBaissee: 2.0,
                                 delaiReprise: 2.0,
                                 detectionTeteBaisseeActive: detectionTeteBaisseeActive)
    }

    // MARK: - État initial

    func test_etatInitial_estConcentre() {
        let machine = machine()
        XCTAssertEqual(machine.etat, .concentre)
        XCTAssertNil(machine.raison)
    }

    // MARK: - Visage

    func test_visagePresentEnContinu_resteConcentre() {
        var machine = machine()
        for t in stride(from: 0.0, through: 10.0, by: 1.0) {
            let etat = machine.mettreAJour(avec: resultat(t: t))
            XCTAssertEqual(etat, .concentre, "Attendu .concentre à t=\(t)")
        }
        XCTAssertNil(machine.raison)
    }

    func test_absenceVisage_moinsDe3s_resteEnAttention_puisRetourConcentre() {
        var machine = machine()
        // Absence de 0 à 1 s : simple avertissement, pas de pause.
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 0, visage: false)), .attention)
        XCTAssertEqual(machine.raison, .aucunVisage)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 1, visage: false)), .attention)
        // Le visage revient : retour immédiat à .concentre (clignement, mouvement rapide).
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 1.5)), .concentre)
        XCTAssertNil(machine.raison)
    }

    func test_absenceVisage_toujoursAbsentA3s_declencheLaPause() {
        var machine = machine()
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 0, visage: false)), .attention)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 2.9, visage: false)), .attention)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 3.0, visage: false)), .pause)
        XCTAssertEqual(machine.raison, .aucunVisage)
    }

    // MARK: - Téléphone

    func test_telephoneVisibleDe0a2s_declencheLaPause() {
        var machine = machine()
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 0, telephone: true)), .attention)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 1, telephone: true)), .attention)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 2, telephone: true)), .pause)
        XCTAssertEqual(machine.raison, .telephoneDetecte)
    }

    func test_telephoneVisibleMoins2s_nedeclenchePasLaPause() {
        var machine = machine()
        var etats: [EtatConcentration] = []
        etats.append(machine.mettreAJour(avec: resultat(t: 0, telephone: true)))
        etats.append(machine.mettreAJour(avec: resultat(t: 1.5, telephone: true)))
        // Le téléphone disparaît avant 2 s.
        etats.append(machine.mettreAJour(avec: resultat(t: 1.6)))
        etats.append(machine.mettreAJour(avec: resultat(t: 5)))
        XCTAssertFalse(etats.contains(.pause), "Aucune image ne doit mettre la session en pause : \(etats)")
        XCTAssertEqual(machine.etat, .concentre)
    }

    // MARK: - Tête baissée

    func test_teteBaisseeDeux_secondes_avecDetectionActive_declencheLaPause() {
        var machine = machine(detectionTeteBaisseeActive: true)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 0, teteBaissee: true)), .attention)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 2, teteBaissee: true)), .pause)
        XCTAssertEqual(machine.raison, .teteBaissee)
    }

    func test_teteBaissee_avecDetectionDesactivee_resteConcentre() {
        var machine = machine(detectionTeteBaisseeActive: false)
        for t in stride(from: 0.0, through: 5.0, by: 1.0) {
            let etat = machine.mettreAJour(avec: resultat(t: t, teteBaissee: true))
            XCTAssertEqual(etat, .concentre, "Attendu .concentre à t=\(t) avec détection désactivée")
        }
        XCTAssertNil(machine.raison)
    }

    // MARK: - Reprise après pause

    func test_reprise_pendantDeuxSecondesDeSuite_relanceLaConcentration() {
        var machine = machine()
        // Mise en pause par téléphone.
        _ = machine.mettreAJour(avec: resultat(t: 0, telephone: true))
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 2, telephone: true)), .pause)

        // Images correctes : encore en pause à t+1, concentré à t+2.
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 10)), .pause)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 11)), .pause)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 12)), .concentre)
        XCTAssertNil(machine.raison)
    }

    func test_reprise_interrompue_relanceLaFenetreDeDeuxSecondes() {
        var machine = machine()
        // Mise en pause par téléphone.
        _ = machine.mettreAJour(avec: resultat(t: 0, telephone: true))
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 2, telephone: true)), .pause)

        // Image correcte à t = 10, puis téléphone à t + 1 : la reprise est annulée.
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 10)), .pause)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 11, telephone: true)), .pause)
        XCTAssertEqual(machine.raison, .telephoneDetecte)

        // Fenêtre relancée à t + 1,5 : encore en pause à t + 3, concentré à t + 3,5.
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 11.5)), .pause)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 13)), .pause)
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 13.5)), .concentre)
        XCTAssertNil(machine.raison)
    }

    // MARK: - Priorité

    func test_absenceEtTelephone_auDelaDesDelais_donnentLaRaisonTelephone() {
        var machine = machine()
        _ = machine.mettreAJour(avec: resultat(t: 0, visage: false, telephone: true))
        // À t = 3 s : absence (3 s) et téléphone (3 s) sont tous deux confirmés.
        XCTAssertEqual(machine.mettreAJour(avec: resultat(t: 3, visage: false, telephone: true)), .pause)
        XCTAssertEqual(machine.raison, .telephoneDetecte)
    }

    // MARK: - Réinitialisation

    func test_reinitialiser_remetConcentreEtRaisonNil() {
        var machine = machine()
        _ = machine.mettreAJour(avec: resultat(t: 0, telephone: true))
        _ = machine.mettreAJour(avec: resultat(t: 2, telephone: true))
        XCTAssertEqual(machine.etat, .pause)

        machine.reinitialiser()

        XCTAssertEqual(machine.etat, .concentre)
        XCTAssertNil(machine.raison)
    }
}
