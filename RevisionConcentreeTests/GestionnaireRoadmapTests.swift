import XCTest
@testable import RevisionConcentree

/// Tests unitaires de `GestionnaireRoadmap` : enchaînement, statistiques et progression.
///
/// Roadmap de test : 3 sections, chacune 10 min de révision et 5 min de précis,
/// pause de 5 min entre sections. Durée totale prévue : 3 × 15 + 2 × 5 = 55 min (3300 s).
@MainActor
final class GestionnaireRoadmapTests: XCTestCase {

    private var gestionnaire: GestionnaireRoadmap!

    override func setUp() {
        super.setUp()
        gestionnaire = GestionnaireRoadmap()
    }

    override func tearDown() {
        gestionnaire = nil
        super.tearDown()
    }

    // MARK: - Outils

    private func section(_ ordre: Int) -> SectionRoadmap {
        SectionRoadmap(ordre: ordre,
                       titre: "Section \(ordre)",
                       document: "cours.pdf",
                       pages: [1, 10],
                       difficulte: .facile,
                       dureeRevisionMin: 10,
                       dureePrecisMin: 5,
                       objectifs: ["Objectif"],
                       consignePrecis: "Consigne")
    }

    private func roadmap(pause: Int = 5) -> Roadmap {
        Roadmap(matiere: "Test",
                dureeTotaleMin: 55,
                pauseEntreSectionsMin: pause,
                sections: [section(1), section(2), section(3)])
    }

    /// Installe la roadmap de test dans le gestionnaire, sans dossier de documents.
    private func chargerRoadmap(pause: Int = 5) {
        gestionnaire.charger(roadmap(pause: pause), dossier: nil)
    }

    /// Enchaîne `nombre` transitions et renvoie les transitions obtenues.
    private func passer(_ nombre: Int) -> [TransitionRoadmap] {
        (0..<nombre).map { _ in gestionnaire.passerPhaseSuivante() }
    }

    // MARK: - État initial

    func test_etatInitial_apresChargement_section1EnRevision() {
        chargerRoadmap()

        XCTAssertEqual(gestionnaire.indexSection, 0)
        XCTAssertEqual(gestionnaire.phase, .revision)
        XCTAssertFalse(gestionnaire.estTerminee)
        XCTAssertEqual(gestionnaire.dureePhaseCourante, 600, accuracy: 0.001)
    }

    // MARK: - Enchaînement

    func test_enchainementComplet_transitionsAttendues_jusquAFinRoadmap() {
        chargerRoadmap()

        let attendues: [TransitionRoadmap] = [
            .nouvellePhase,   // révision -> précis (section 1)
            .nouvellePhase,   // précis -> pause
            .nouvelleSection, // pause -> révision (section 2)
            .nouvellePhase,   // révision -> précis (section 2)
            .nouvellePhase,   // précis -> pause
            .nouvelleSection, // pause -> révision (section 3)
            .nouvellePhase,   // révision -> précis (section 3)
            .finRoadmap       // précis de la dernière section : aucune pause finale
        ]

        XCTAssertEqual(passer(attendues.count), attendues)
        XCTAssertTrue(gestionnaire.estTerminee)
        XCTAssertNotEqual(gestionnaire.phase, .pause, "Aucune pause ne doit suivre la dernière section")
        XCTAssertEqual(gestionnaire.nombreSectionsTerminees, 3)
    }

    func test_sectionTerminee_apresPrecis_etNonAvant() {
        chargerRoadmap()

        _ = passer(1) // révision -> précis : section 1 pas encore terminée
        XCTAssertFalse(gestionnaire.statistiques[1]?.terminee ?? false)

        _ = passer(1) // précis -> pause : section 1 terminée
        XCTAssertTrue(gestionnaire.statistiques[1]?.terminee ?? false)
        XCTAssertFalse(gestionnaire.statistiques[2]?.terminee ?? false)
        XCTAssertEqual(gestionnaire.nombreSectionsTerminees, 1)
    }

    func test_pauseNulle_passageDirectALaSectionSuivante() {
        chargerRoadmap(pause: 0)

        XCTAssertEqual(passer(1), [.nouvellePhase])   // révision -> précis
        XCTAssertEqual(passer(1), [.nouvelleSection]) // précis -> section 2, sans pause

        XCTAssertEqual(gestionnaire.indexSection, 1)
        XCTAssertEqual(gestionnaire.phase, .revision)
        XCTAssertTrue(gestionnaire.statistiques[1]?.terminee ?? false)
    }

    // MARK: - Sauts de section

    func test_passerSectionSuivante_depuisRevision_nEstPasTerminee() {
        chargerRoadmap()

        XCTAssertEqual(gestionnaire.passerSectionSuivante(), .nouvelleSection)

        XCTAssertEqual(gestionnaire.indexSection, 1)
        XCTAssertFalse(gestionnaire.statistiques[1]?.terminee ?? false)
    }

    func test_passerSectionSuivante_depuisPause_terminee() {
        chargerRoadmap()
        _ = passer(2) // révision -> précis -> pause

        XCTAssertEqual(gestionnaire.phase, .pause)
        XCTAssertEqual(gestionnaire.passerSectionSuivante(), .nouvelleSection)

        XCTAssertEqual(gestionnaire.indexSection, 1)
        XCTAssertTrue(gestionnaire.statistiques[1]?.terminee ?? false)
    }

    func test_allerASection_remetEnRevisionEtBorneLIndex() {
        chargerRoadmap()

        gestionnaire.allerASection(index: 2)
        XCTAssertEqual(gestionnaire.indexSection, 2)
        XCTAssertEqual(gestionnaire.phase, .revision)
        XCTAssertFalse(gestionnaire.estTerminee)

        gestionnaire.allerASection(index: 99)
        XCTAssertEqual(gestionnaire.indexSection, 2, "L'index doit être borné au maximum")

        gestionnaire.allerASection(index: -4)
        XCTAssertEqual(gestionnaire.indexSection, 0, "L'index doit être borné au minimum")
    }

    // MARK: - Statistiques

    func test_enregistrerDeconcentrationEtTemps_comptesSurLaSectionCourante() {
        chargerRoadmap()

        gestionnaire.enregistrerDeconcentration()
        gestionnaire.enregistrerTempsConcentre(30)

        XCTAssertEqual(gestionnaire.statistiques[1]?.deconcentrations, 1)
        XCTAssertEqual(gestionnaire.statistiques[1]?.tempsConcentre ?? 0, 30, accuracy: 0.001)
    }

    func test_enregistrementsPendantLaPause_sontIgnores() {
        chargerRoadmap()
        _ = passer(2) // pause

        gestionnaire.enregistrerDeconcentration()
        gestionnaire.enregistrerTempsConcentre(30)

        XCTAssertEqual(gestionnaire.statistiques[1]?.deconcentrations ?? 0, 0)
        XCTAssertEqual(gestionnaire.statistiques[1]?.tempsConcentre ?? 0, 0, accuracy: 0.001)
    }

    func test_enregistrements_apresChangementDeSection_visentLaNouvelleSection() {
        chargerRoadmap()
        _ = passer(3) // section 2 en révision

        gestionnaire.enregistrerDeconcentration()

        XCTAssertEqual(gestionnaire.statistiques[2]?.deconcentrations, 1)
        XCTAssertEqual(gestionnaire.statistiques[1]?.deconcentrations ?? 0, 0)
    }

    // MARK: - Progression globale

    func test_progressionGlobale_zeroAuDepart() {
        chargerRoadmap()

        XCTAssertEqual(gestionnaire.progressionGlobale(tempsEcoulePhase: 0), 0, accuracy: 0.0001)
    }

    func test_progressionGlobale_augmenteAvecLeTempsEcoule() {
        chargerRoadmap()

        // 300 s écoulées sur 3300 s prévues.
        XCTAssertEqual(gestionnaire.progressionGlobale(tempsEcoulePhase: 300), 300.0 / 3300.0, accuracy: 1e-9)
    }

    func test_progressionGlobale_croitPendantLEnchainementEtVautUnALaFin() {
        chargerRoadmap()

        var valeurs = [gestionnaire.progressionGlobale(tempsEcoulePhase: 0)]
        for _ in 0..<8 {
            _ = gestionnaire.passerPhaseSuivante()
            valeurs.append(gestionnaire.progressionGlobale(tempsEcoulePhase: 0))
        }

        XCTAssertEqual(valeurs, valeurs.sorted(), "La progression ne doit jamais reculer : \(valeurs)")
        XCTAssertEqual(valeurs.last ?? 0, 1, accuracy: 0.0001)
    }

    func test_progressionGlobale_precisDerniereSection_toutLeTempsEcoule_vaut1() {
        chargerRoadmap()
        _ = passer(7) // précis de la section 3, sans encore terminer la roadmap

        XCTAssertFalse(gestionnaire.estTerminee)
        XCTAssertEqual(gestionnaire.progressionGlobale(tempsEcoulePhase: 300), 1, accuracy: 0.0001)
    }

    // MARK: - Réinitialisation

    func test_reinitialiser_conserveLaRoadmap_etRemetToutAZero() {
        chargerRoadmap()
        _ = passer(2)
        gestionnaire.enregistrerDeconcentration()
        gestionnaire.enregistrerTempsConcentre(10)

        gestionnaire.reinitialiser()

        XCTAssertEqual(gestionnaire.roadmap?.sections.count, 3, "La roadmap doit être conservée")
        XCTAssertEqual(gestionnaire.indexSection, 0)
        XCTAssertEqual(gestionnaire.phase, .revision)
        XCTAssertFalse(gestionnaire.estTerminee)
        XCTAssertTrue(gestionnaire.statistiques.isEmpty)
        XCTAssertNil(gestionnaire.dateDebutSession)
        XCTAssertEqual(gestionnaire.progressionGlobale(tempsEcoulePhase: 0), 0, accuracy: 0.0001)
    }
}
