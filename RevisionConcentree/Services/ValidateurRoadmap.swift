import Foundation

/// Erreur de validation du roadmap : une ou plusieurs raisons lisibles.
struct ErreurRoadmap: LocalizedError, Equatable {
    let messages: [String]

    var errorDescription: String? {
        let lignes = messages.map { "• \($0)" }.joined(separator: "\n")
        return "Le fichier roadmap est invalide :\n" + lignes
    }
}

/// Roadmap validé, accompagné des avertissements non bloquants.
struct ResultatValidationRoadmap {
    let roadmap: Roadmap
    let avertissements: [String]
}

/// Valide un fichier roadmap.json et produit des messages d'erreur clairs en français.
enum ValidateurRoadmap {

    /// Extensions de documents acceptées.
    static let extensionsAcceptees: Set<String> = ["pdf", "png", "jpg", "jpeg", "heic", "tiff", "gif", "txt", "md"]

    // MARK: - Point d'entrée

    /// Valide les données JSON. Lance `ErreurRoadmap` si le fichier est invalide.
    static func valider(donnees: Data, dossierDocuments: URL?) throws -> ResultatValidationRoadmap {
        // 1. Données vides ou JSON mal formé.
        guard !donnees.isEmpty else {
            throw ErreurRoadmap(messages: ["Le fichier est vide."])
        }
        do {
            _ = try JSONSerialization.jsonObject(with: donnees)
        } catch {
            let nsErreur = error as NSError
            let detail = (nsErreur.userInfo[NSDebugDescriptionErrorKey] as? String) ?? error.localizedDescription
            throw ErreurRoadmap(messages: ["Le fichier n'est pas un JSON valide : \(detail)"])
        }

        // 2. Décodage, avec traduction des erreurs en français.
        let roadmap: Roadmap
        do {
            roadmap = try JSONDecoder().decode(Roadmap.self, from: donnees)
        } catch let erreur as DecodingError {
            throw ErreurRoadmap(messages: [traduire(erreur)])
        } catch {
            throw ErreurRoadmap(messages: ["Lecture impossible : \(error.localizedDescription)"])
        }

        // 3. Contrôles métier : on collecte toutes les erreurs avant de lancer.
        let erreurs = controlerRoadmap(roadmap)
        if !erreurs.isEmpty {
            throw ErreurRoadmap(messages: erreurs)
        }

        // 4. Avertissements non bloquants.
        let avertissements = collecterAvertissements(roadmap, dossierDocuments: dossierDocuments)

        // 5. Sections triées par ordre croissant.
        let triees = roadmap.sections.sorted { $0.ordre < $1.ordre }
        let final = Roadmap(matiere: roadmap.matiere,
                            dureeTotaleMin: roadmap.dureeTotaleMin,
                            pauseEntreSectionsMin: roadmap.pauseEntreSectionsMin,
                            sections: triees)
        return ResultatValidationRoadmap(roadmap: final, avertissements: avertissements)
    }

    /// Résout l'URL d'un document : chemin absolu ou relatif au dossier du roadmap.
    static func urlDocument(_ nom: String, dossier: URL?) -> URL? {
        if nom.hasPrefix("/") || nom.hasPrefix("~") {
            return URL(fileURLWithPath: (nom as NSString).expandingTildeInPath)
        }
        guard let dossier else { return nil }
        return dossier.appendingPathComponent(nom)
    }

    // MARK: - Contrôles métier

    private static func controlerRoadmap(_ roadmap: Roadmap) -> [String] {
        var erreurs: [String] = []

        if roadmap.matiere.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            erreurs.append("La matière (« matiere ») ne doit pas être vide.")
        }
        if roadmap.dureeTotaleMin < 1 {
            erreurs.append("« duree_totale_min » doit être supérieur ou égal à 1.")
        }
        if roadmap.pauseEntreSectionsMin < 0 {
            erreurs.append("« pause_entre_sections_min » ne peut pas être négatif.")
        }
        if roadmap.sections.isEmpty {
            erreurs.append("Le roadmap doit contenir au moins une section.")
        }

        // Ordres uniques.
        var comptes: [Int: Int] = [:]
        for section in roadmap.sections { comptes[section.ordre, default: 0] += 1 }
        let doublons = comptes.filter { $0.value > 1 }.keys.sorted()
        if !doublons.isEmpty {
            let liste = doublons.map(String.init).joined(separator: ", ")
            erreurs.append("Les numéros d'ordre doivent être uniques. Doublons : \(liste).")
        }

        // Contrôles section par section.
        for section in roadmap.sections {
            let nom = "Section n° \(section.ordre) « \(section.titre) »"

            if section.titre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                erreurs.append("Section n° \(section.ordre) : le titre ne doit pas être vide.")
            }

            let document = section.document.trimmingCharacters(in: .whitespacesAndNewlines)
            if document.isEmpty {
                erreurs.append("\(nom) : le document ne doit pas être vide.")
            } else {
                let extensionFichier = (document as NSString).pathExtension.lowercased()
                if !extensionsAcceptees.contains(extensionFichier) {
                    let formats = extensionsAcceptees.sorted().joined(separator: ", ")
                    erreurs.append("\(nom) : format de document non accepté (« \(document) »). Formats acceptés : \(formats).")
                }
            }

            if section.pages.isEmpty || section.pages.count > 2 {
                erreurs.append("\(nom) : « pages » doit contenir 1 ou 2 entiers ([début, fin]).")
            } else if section.pages.contains(where: { $0 < 1 }) {
                erreurs.append("\(nom) : les numéros de page doivent être supérieurs ou égaux à 1.")
            } else if section.pages.count == 2 && section.pages[0] > section.pages[1] {
                erreurs.append("\(nom) : la page de début (\(section.pages[0])) doit être inférieure ou égale à la page de fin (\(section.pages[1])).")
            }

            if section.dureeRevisionMin < 1 {
                erreurs.append("\(nom) : « duree_revision_min » doit être supérieur ou égal à 1.")
            }
            if section.dureePrecisMin < 1 {
                erreurs.append("\(nom) : « duree_precis_min » doit être supérieur ou égal à 1.")
            }
            if section.consignePrecis.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                erreurs.append("\(nom) : « consigne_precis » ne doit pas être vide.")
            }
        }
        return erreurs
    }

    // MARK: - Avertissements

    private static func collecterAvertissements(_ roadmap: Roadmap, dossierDocuments: URL?) -> [String] {
        var avertissements: [String] = []

        for section in roadmap.sections {
            if section.objectifs.isEmpty {
                avertissements.append("Aucun objectif pour la section n° \(section.ordre) « \(section.titre) ».")
            }
        }

        // Écart relatif de plus de 10 % entre la durée annoncée et la somme des phases.
        let calculee = roadmap.dureeCalculeeMin
        let annoncee = roadmap.dureeTotaleMin
        if annoncee > 0 {
            let ecart = abs(Double(annoncee - calculee)) / Double(annoncee)
            if ecart > 0.10 {
                avertissements.append("La durée totale annoncée (\(annoncee) min) diffère de la somme des phases (\(calculee) min).")
            }
        }

        // Documents introuvables (seulement si on connaît le dossier).
        if dossierDocuments != nil {
            for section in roadmap.sections {
                if let url = urlDocument(section.document, dossier: dossierDocuments),
                   !FileManager.default.fileExists(atPath: url.path) {
                    avertissements.append("Document introuvable pour la section n° \(section.ordre) : \(section.document)")
                }
            }
        }
        return avertissements
    }

    // MARK: - Traduction des erreurs de décodage

    /// Chemin lisible d'un champ, au format « sections[2].titre ».
    private static func chemin(_ cles: [CodingKey]) -> String {
        var resultat = ""
        for cle in cles {
            if let index = cle.intValue {
                resultat += "[\(index)]"
            } else {
                resultat += resultat.isEmpty ? cle.stringValue : ".\(cle.stringValue)"
            }
        }
        return resultat
    }

    /// Numéro (à partir de 1) de la section concernée, si le chemin passe par « sections ».
    private static func numeroSection(_ cles: [CodingKey]) -> Int? {
        guard let position = cles.firstIndex(where: { $0.stringValue == "sections" && $0.intValue == nil }),
              position + 1 < cles.count,
              let index = cles[position + 1].intValue else { return nil }
        return index + 1
    }

    /// Description du type attendu, en français.
    private static func descriptionType(_ type: Any.Type) -> String {
        if type is String.Type { return "un texte" }
        if type is Int.Type { return "un nombre entier" }
        if String(describing: type).hasPrefix("Array") { return "un tableau" }
        return "un objet"
    }

    private static func traduire(_ erreur: DecodingError) -> String {
        switch erreur {
        case .keyNotFound(let cle, let contexte):
            let cles = contexte.codingPath + [cle]
            var message = "Champ obligatoire manquant : « \(chemin(cles)) »"
            if let numero = numeroSection(cles) {
                message += " (section n° \(numero))"
            }
            return message + "."

        case .typeMismatch(let type, let contexte):
            let nom = chemin(contexte.codingPath)
            return "Type incorrect pour « \(nom) » : \(descriptionType(type)) est attendu."

        case .valueNotFound(_, let contexte):
            return "Valeur manquante (null) pour « \(chemin(contexte.codingPath)) »."

        case .dataCorrupted(let contexte):
            let nom = chemin(contexte.codingPath)
            if contexte.codingPath.last?.stringValue == "difficulte" {
                return "Valeur invalide pour « \(nom) » : utilisez facile, moyenne ou difficile."
            }
            return "Valeur invalide pour « \(nom.isEmpty ? "racine" : nom) » : \(contexte.debugDescription)"

        @unknown default:
            return "Le fichier ne correspond pas au format attendu."
        }
    }
}
