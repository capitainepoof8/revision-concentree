import XCTest
@testable import RevisionConcentree

/// Tests unitaires de `ValidateurRoadmap` : erreurs bloquantes et avertissements.
final class ValidateurRoadmapTests: XCTestCase {

    // MARK: - Outils

    /// Valide une chaîne JSON (sans dossier de documents).
    private func valider(_ json: String, dossier: URL? = nil) throws -> ResultatValidationRoadmap {
        try ValidateurRoadmap.valider(donnees: Data(json.utf8), dossierDocuments: dossier)
    }

    /// Renvoie les messages de l'erreur levée par la validation.
    /// Échoue si le JSON est accepté ou si l'erreur n'est pas une `ErreurRoadmap`.
    private func messagesErreur(_ json: String,
                                file: StaticString = #filePath,
                                line: UInt = #line) -> [String] {
        do {
            _ = try valider(json)
            XCTFail("Une erreur de validation était attendue", file: file, line: line)
            return []
        } catch let erreur as ErreurRoadmap {
            return erreur.messages
        } catch {
            XCTFail("Erreur inattendue : \(error)", file: file, line: line)
            return []
        }
    }

    /// Construit le JSON d'une section. Par défaut : 10 min de révision, 5 min de précis, objectif présent.
    /// Les valeurs de type JSON (nombres, tableaux) sont passées telles quelles, entre guillemets si besoin.
    private func section(ordre: Int,
                         titre: String = "Titre",
                         document: String = "cours.pdf",
                         pages: String = "[1, 10]",
                         difficulte: String = "facile",
                         revision: String = "10",
                         precis: String = "5",
                         objectifs: String = "[\"Objectif\"]",
                         consigne: String = "\"Consigne\"") -> String {
        """
        {
          "ordre": \(ordre),
          "titre": "\(titre)",
          "document": "\(document)",
          "pages": \(pages),
          "difficulte": "\(difficulte)",
          "duree_revision_min": \(revision),
          "duree_precis_min": \(precis),
          "objectifs": \(objectifs),
          "consigne_precis": \(consigne)
        }
        """
    }

    /// Construit le JSON d'une roadmap à partir de sections déjà écrites.
    private func roadmap(sections: [String],
                         matiere: String = "Maths",
                         dureeTotale: Int = 55,
                         pause: Int = 5) -> String {
        """
        {
          "matiere": "\(matiere)",
          "duree_totale_min": \(dureeTotale),
          "pause_entre_sections_min": \(pause),
          "sections": [
        \(sections.joined(separator: ",\n"))
          ]
        }
        """
    }

    /// Roadmap valide de trois sections : 3 × 15 min + 2 pauses de 5 min = 55 min.
    private func roadmapValide(ordres: [Int] = [1, 2, 3]) -> String {
        roadmap(sections: ordres.map { section(ordre: $0) })
    }

    // MARK: - Cas valides

    func test_roadmapValide_troisSections_succes() throws {
        let resultat = try valider(roadmapValide())

        XCTAssertEqual(resultat.roadmap.sections.count, 3)
        XCTAssertEqual(resultat.roadmap.dureeCalculeeMin, 55)
        XCTAssertTrue(resultat.avertissements.isEmpty, "Aucun avertissement attendu : \(resultat.avertissements)")
    }

    func test_sectionsDansLeDesordre_sontTrieesParOrdre() throws {
        let resultat = try valider(roadmapValide(ordres: [3, 1, 2]))

        XCTAssertEqual(resultat.roadmap.sections.map { $0.ordre }, [1, 2, 3])
        XCTAssertEqual(resultat.roadmap.dureeCalculeeMin, 55)
    }

    // MARK: - JSON et décodage

    func test_donneesVides_messageFichierVide() {
        XCTAssertEqual(messagesErreur(""), ["Le fichier est vide."])
    }

    // Remarque : le Foundation récent accepte les virgules finales ; on teste donc
    // un JSON réellement mal formé (virgule manquante et accolade non fermée).
    func test_jsonMalForme_messageJSONValide() {
        let messages = messagesErreur("{ \"matiere\": \"Maths\" \"sections\": [")

        XCTAssertTrue(messages.first?.contains("JSON valide") ?? false, "Message inattendu : \(messages)")
    }

    func test_titreManquant_deuxiemeSection_messageAvecTitreEtNumero() {
        let s2 = section(ordre: 2).replacingOccurrences(of: "\"titre\": \"Titre\",\n", with: "")
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1), s2, section(ordre: 3)]))

        XCTAssertTrue(messages.contains { $0.contains("titre") && $0.contains("section n° 2") },
                      "Message inattendu : \(messages)")
    }

    func test_typeIncorrect_dureeRevisionEnTexte_messageAvecNomDuChamp() {
        let s2 = section(ordre: 2, revision: "\"dix\"")
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1), s2, section(ordre: 3)]))

        XCTAssertTrue(messages.contains { $0.contains("duree_revision_min") }, "Message inattendu : \(messages)")
    }

    func test_difficulteInvalide_messageAvecValeursAcceptees() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1, difficulte: "extreme")]))

        XCTAssertTrue(messages.contains { $0.contains("facile, moyenne ou difficile") }, "Message inattendu : \(messages)")
    }

    // MARK: - Contrôles métier

    func test_sectionsVides_messageAuMoinsUneSection() {
        let messages = messagesErreur(roadmap(sections: []))

        XCTAssertTrue(messages.contains { $0.contains("au moins une section") }, "Message inattendu : \(messages)")
    }

    func test_ordresEnDouble_messageAvecDoublons() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1), section(ordre: 1), section(ordre: 2)]))

        XCTAssertTrue(messages.contains { $0.contains("Doublons : 1") }, "Message inattendu : \(messages)")
    }

    func test_pagesDansLOrdreInverse_refusees() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1, pages: "[12, 1]")]))

        XCTAssertTrue(messages.contains { $0.contains("inférieure ou égale") }, "Message inattendu : \(messages)")
    }

    func test_pagesVides_refusees() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1, pages: "[]")]))

        XCTAssertTrue(messages.contains { $0.contains("1 ou 2 entiers") }, "Message inattendu : \(messages)")
    }

    func test_extensionDocx_refusee() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1, document: "cours.docx")]))

        XCTAssertTrue(messages.contains { $0.contains("format de document non accepté") }, "Message inattendu : \(messages)")
    }

    func test_dureePrecisNulle_refusee() {
        let messages = messagesErreur(roadmap(sections: [section(ordre: 1, precis: "0")]))

        XCTAssertTrue(messages.contains { $0.contains("duree_precis_min") }, "Message inattendu : \(messages)")
    }

    func test_plusieursErreurs_sontCollectees() {
        let json = roadmap(sections: [section(ordre: 1, pages: "[]", precis: "0")], matiere: "  ")
        let messages = messagesErreur(json)

        XCTAssertGreaterThanOrEqual(messages.count, 2, "Plusieurs erreurs attendues : \(messages)")
    }

    // MARK: - Avertissements

    func test_ecartDeDureeTotale_produitUnAvertissement() throws {
        // Annoncé 100 min, calculé 55 min : écart supérieur à 10 %.
        let resultat = try valider(roadmap(sections: [section(ordre: 1), section(ordre: 2), section(ordre: 3)],
                                           dureeTotale: 100))

        XCTAssertTrue(resultat.avertissements.contains { $0.contains("diffère de la somme des phases") },
                      "Avertissement attendu : \(resultat.avertissements)")
    }

    func test_sectionSansObjectifs_produitUnAvertissement() throws {
        let resultat = try valider(roadmap(sections: [section(ordre: 1, objectifs: "[]"),
                                                      section(ordre: 2),
                                                      section(ordre: 3)]))

        XCTAssertTrue(resultat.avertissements.contains { $0.contains("Aucun objectif") },
                      "Avertissement attendu : \(resultat.avertissements)")
    }

    func test_documentIntrouvable_produitUnAvertissement() throws {
        let dossier = FileManager.default.temporaryDirectory
        let resultat = try valider(roadmap(sections: [section(ordre: 1, document: "inexistant_xyz_123.pdf"),
                                                      section(ordre: 2),
                                                      section(ordre: 3)]),
                                   dossier: dossier)

        XCTAssertTrue(resultat.avertissements.contains { $0.contains("inexistant_xyz_123.pdf") },
                      "Avertissement attendu : \(resultat.avertissements)")
    }

    // MARK: - Résolution des URL de documents

    func test_urlDocument_nomRelatif_resoluDansLeDossier() {
        let dossier = URL(fileURLWithPath: "/Users/exemple/cours", isDirectory: true)

        XCTAssertEqual(ValidateurRoadmap.urlDocument("cours.pdf", dossier: dossier)?.path,
                       "/Users/exemple/cours/cours.pdf")
    }

    func test_urlDocument_cheminAbsolu_utiliseTelQuel() {
        let dossier = URL(fileURLWithPath: "/Users/exemple/cours", isDirectory: true)

        XCTAssertEqual(ValidateurRoadmap.urlDocument("/tmp/autre/notes.txt", dossier: dossier)?.path,
                       "/tmp/autre/notes.txt")
    }

    func test_urlDocument_nomRelatifSansDossier_renvoieNil() {
        XCTAssertNil(ValidateurRoadmap.urlDocument("cours.pdf", dossier: nil))
    }

    // MARK: - Fichier d'exemple du dépôt

    func test_fichierExemple_estValideSansErreur_etDureeCoherente() throws {
        // #filePath : .../RevisionConcentreeTests/ValidateurRoadmapTests.swift
        // Deux dossiers plus haut : la racine du projet, puis Exemples/.
        let racine = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = racine.appendingPathComponent("Exemples").appendingPathComponent("roadmap_exemple.json")
        let donnees = try Data(contentsOf: url)

        let resultat = try ValidateurRoadmap.valider(donnees: donnees, dossierDocuments: nil)

        XCTAssertEqual(resultat.roadmap.dureeTotaleMin, resultat.roadmap.dureeCalculeeMin)
    }
}
