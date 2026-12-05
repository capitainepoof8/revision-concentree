import Foundation
import CoreML
import Vision
import CoreVideo
import ImageIO

/// Détecte la présence d'un téléphone dans une image caméra avec un modèle YOLOv8 (Core ML).
///
/// Le modèle est OPTIONNEL : il est cherché dynamiquement dans le bundle
/// (`yolov8n.mlmodelc`, ou à défaut le premier `.mlmodelc` trouvé). On n'utilise
/// donc jamais la classe Swift générée par Xcode, ce qui permet de compiler sans modèle.
///
/// Deux formats d'export YOLOv8 sont gérés :
/// 1. **Avec NMS** (`yolo export format=coreml nms=True`) : Vision renvoie des
///    `VNRecognizedObjectObservation` avec des labels (« cell phone ») et une confiance.
/// 2. **Sans NMS** (sortie brute) : Vision renvoie des `VNCoreMLFeatureValueObservation`
///    contenant un `MLMultiArray` de forme `[1, 84, N]` (4 coordonnées de boîte puis
///    80 scores de classes COCO, pour N ancres, typiquement 8400) ou transposée `[1, N, 84]`.
///    On lit alors le score maximal de la classe « cell phone » (canal 4 + 67) sur toutes les ancres.
///
/// Cette classe n'est pas thread-safe : elle doit être appelée depuis une file série.
final class DetecteurTelephone {

    // MARK: - État public

    /// Vrai si un modèle a été chargé avec succès.
    private(set) var modeleDisponible: Bool = false

    /// Meilleur score de téléphone vu lors de la dernière analyse (utile au débogage).
    private(set) var derniereConfiance: Float = 0

    // MARK: - État privé

    private var requete: VNCoreMLRequest?

    /// Pour n'afficher le message « format inconnu » qu'une seule fois.
    private var formatInconnuSignale = false

    /// Libellés (en minuscules) considérés comme un téléphone pour les modèles avec NMS.
    private static let libellesTelephone: Set<String> = [
        "cell phone", "cellphone", "cell_phone", "mobile phone", "phone"
    ]

    /// Nombre de canaux d'une sortie YOLOv8 COCO : 4 coordonnées + 80 classes.
    private static let nombreCanaux = 84

    // MARK: - Initialisation

    init() {
        guard let url = Self.trouverModele() else {
            print("[DetecteurTelephone] Aucun modèle Core ML (.mlmodelc) trouvé dans l'application : la détection de téléphone est désactivée. Ajoutez \(Constantes.nomModeleTelephone).mlpackage dans RevisionConcentree/ModelesML/.")
            return
        }
        do {
            let configuration = MLModelConfiguration()
            configuration.computeUnits = .all
            let modele = try MLModel(contentsOf: url, configuration: configuration)
            let modeleVision = try VNCoreMLModel(for: modele)
            let requete = VNCoreMLRequest(model: modeleVision)
            requete.imageCropAndScaleOption = .scaleFill
            self.requete = requete
            self.modeleDisponible = true
            print("[DetecteurTelephone] Modèle chargé : \(url.lastPathComponent)")
        } catch {
            print("[DetecteurTelephone] Échec du chargement du modèle \(url.lastPathComponent) : \(error.localizedDescription). La détection de téléphone est désactivée.")
        }
    }

    /// Cherche le modèle compilé dans le bundle principal.
    private static func trouverModele() -> URL? {
        if let url = Bundle.main.url(forResource: Constantes.nomModeleTelephone, withExtension: "mlmodelc") {
            return url
        }
        return Bundle.main.urls(forResourcesWithExtension: "mlmodelc", subdirectory: nil)?.first
    }

    // MARK: - Détection

    /// Analyse une image de façon synchrone et indique si un téléphone est visible.
    /// À appeler depuis une file d'arrière-plan série.
    func detecterTelephone(dans pixelBuffer: CVPixelBuffer,
                           orientation: CGImagePropertyOrientation = .up) -> Bool {
        derniereConfiance = 0
        guard modeleDisponible, let requete = requete else { return false }

        let gestionnaire = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                                 orientation: orientation,
                                                 options: [:])
        do {
            try gestionnaire.perform([requete])
        } catch {
            print("[DetecteurTelephone] Erreur d'analyse : \(error.localizedDescription)")
            return false
        }

        guard let resultats = requete.results, !resultats.isEmpty else { return false }

        var meilleur: Float = 0
        var formatReconnu = false

        for resultat in resultats {
            if let objet = resultat as? VNRecognizedObjectObservation {
                // Format 1 : modèle avec NMS, labels déjà décodés.
                formatReconnu = true
                for label in objet.labels
                where Self.libellesTelephone.contains(label.identifier.lowercased()) {
                    meilleur = max(meilleur, label.confidence)
                }
            } else if let valeur = resultat as? VNCoreMLFeatureValueObservation,
                      let tableau = valeur.featureValue.multiArrayValue {
                // Format 2 : sortie brute sans NMS.
                if let score = Self.meilleurScoreTelephone(dans: tableau) {
                    formatReconnu = true
                    meilleur = max(meilleur, score)
                }
            }
        }

        if !formatReconnu && !formatInconnuSignale {
            formatInconnuSignale = true
            print("[DetecteurTelephone] Format de sortie du modèle non reconnu (attendu : YOLOv8 avec ou sans NMS). Aucun téléphone ne sera détecté.")
        }

        derniereConfiance = meilleur
        return meilleur >= Constantes.seuilConfianceTelephone
    }

    // MARK: - Lecture de la sortie brute YOLOv8

    /// Renvoie le score maximal de la classe « téléphone » dans un tableau `[1, 84, N]`
    /// ou `[1, N, 84]`, ou nil si la forme n'est pas celle attendue.
    private static func meilleurScoreTelephone(dans tableau: MLMultiArray) -> Float? {
        let forme = tableau.shape.map { $0.intValue }
        let pas = tableau.strides.map { $0.intValue }
        guard forme.count >= 2, forme.count == pas.count else { return nil }

        // On ignore les axes de taille 1 (batch) pour ne garder que canaux et ancres.
        let axes = forme.indices.filter { forme[$0] > 1 }
        guard axes.count == 2 else { return nil }
        let (a, b) = (axes[0], axes[1])

        // Détermine l'axe des canaux (taille 84) ; en cas d'ambiguïté, le premier axe.
        let axeCanaux: Int
        let axeAncres: Int
        if forme[a] == nombreCanaux {
            axeCanaux = a; axeAncres = b
        } else if forme[b] == nombreCanaux {
            axeCanaux = b; axeAncres = a
        } else {
            return nil
        }

        let canalTelephone = 4 + Constantes.indexClasseTelephoneCOCO
        guard canalTelephone < forme[axeCanaux] else { return nil }

        let nombreAncres = forme[axeAncres]
        let pasAncres = pas[axeAncres]
        let base = canalTelephone * pas[axeCanaux]

        // Lecture des scores selon le type de données, en tenant compte des strides.
        var maximum = -Float.greatestFiniteMagnitude
        var minimum = Float.greatestFiniteMagnitude

        func accumuler(_ v: Float) {
            if v > maximum { maximum = v }
            if v < minimum { minimum = v }
        }

        switch tableau.dataType {
        case .float32:
            let p = tableau.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<nombreAncres { accumuler(p[base + i * pasAncres]) }
        case .double:
            let p = tableau.dataPointer.assumingMemoryBound(to: Double.self)
            for i in 0..<nombreAncres { accumuler(Float(p[base + i * pasAncres])) }
        default:
            // Float16 (et autres) : lecture par subscript NSNumber, plus lente mais sûre.
            for i in 0..<nombreAncres {
                accumuler(tableau[base + i * pasAncres].floatValue)
            }
        }

        guard maximum.isFinite else { return nil }

        // Si les valeurs sortent de [0, 1], ce sont des logits : on applique une sigmoïde.
        if maximum > 1 || minimum < 0 {
            maximum = 1 / (1 + exp(-maximum))
        }
        return maximum
    }
}
