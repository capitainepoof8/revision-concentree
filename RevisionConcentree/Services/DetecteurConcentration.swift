import Foundation
import Vision
import CoreVideo
import Combine

/// Analyse les images de la caméra et en déduit l'état de concentration.
///
/// Pour chaque image reçue de `CameraManager` :
/// 1. Vision détecte les visages (avec l'inclinaison pitch/yaw/roll) puis les
///    points de repère du plus grand visage ;
/// 2. on détermine si la tête est fortement baissée ;
/// 3. `DetecteurTelephone` cherche un téléphone (si un modèle est disponible) ;
/// 4. le `ResultatAnalyse` obtenu est passé à `MachineEtatConcentration`, qui
///    applique les délais anti-faux-positifs ;
/// 5. l'état est publié sur le fil principal, uniquement s'il a changé.
///
/// Fils d'exécution :
/// - `analyser(pixelBuffer:)` est appelée depuis la file vidéo série de
///   `CameraManager` : le travail Vision s'y fait de façon synchrone ;
/// - la machine d'états n'est lue/écrite que depuis la file série privée
///   `revision.detecteurConcentration` ;
/// - les propriétés `@Published` ne sont modifiées que sur le fil principal.
final class DetecteurConcentration: ObservableObject {

    // MARK: - Propriétés publiées (fil principal uniquement)

    /// État de concentration courant.
    @Published private(set) var etat: EtatConcentration = .concentre

    /// Raison de l'état `.attention` ou `.pause`.
    @Published private(set) var raison: RaisonDeconcentration? = nil

    /// Dernière analyse d'image (publiée au plus 2 fois par seconde).
    @Published private(set) var dernierResultat: ResultatAnalyse? = nil

    /// Active la détection de tête baissée (persistée dans UserDefaults).
    @Published var detectionTeteBaisseeActive: Bool {
        didSet {
            UserDefaults.standard.set(detectionTeteBaisseeActive, forKey: Constantes.cleDetectionTeteBaissee)
            let valeur = detectionTeteBaisseeActive
            // La machine n'est modifiée que depuis sa file privée.
            file.async { [weak self] in
                self?.machine.detectionTeteBaisseeActive = valeur
            }
        }
    }

    /// Active ou désactive toute la détection (par ex. pendant les phases de pause
    /// de la roadmap). Non persistée. Désactivée : aucun traitement Vision ni
    /// Core ML n'est effectué. Chaque changement remet la machine d'états à zéro.
    @Published var detectionActive: Bool = true {
        didSet {
            let active = detectionActive
            // Copie privée lue depuis la file d'analyse, mise à jour sur la file privée.
            file.async { [weak self] in
                guard let self else { return }
                self.detectionActiveFile = active
                // Repart de zéro : pas de réutilisation d'anciens horodatages.
                self.machine.reinitialiser()
                self.etatPublie = .concentre
                self.raisonPubliee = nil
                self.resultatPublie = nil
                self.datePublicationResultat = nil
            }
            let remiseAZero = { [weak self] in
                guard let self else { return }
                self.etat = .concentre
                self.raison = nil
            }
            if Thread.isMainThread {
                remiseAZero()
            } else {
                DispatchQueue.main.async(execute: remiseAZero)
            }
        }
    }

    /// Vrai si un modèle de détection de téléphone est chargé.
    var telephoneDetectable: Bool { detecteurTelephone.modeleDisponible }

    // MARK: - Dépendances et état interne

    /// Détecteur de téléphone (appelé uniquement depuis la file vidéo série).
    private let detecteurTelephone: DetecteurTelephone

    /// File série protégeant la machine d'états et le suivi des publications.
    private let file = DispatchQueue(label: "revision.detecteurConcentration")

    /// Machine d'états (accès uniquement via `file`).
    private var machine: MachineEtatConcentration

    /// Copie privée de `detectionActive` (accès uniquement via `file`).
    private var detectionActiveFile: Bool = true

    /// Dernières valeurs publiées, pour ne publier que les changements (accès via `file`).
    private var etatPublie: EtatConcentration = .concentre
    private var raisonPubliee: RaisonDeconcentration? = nil
    private var resultatPublie: ResultatAnalyse? = nil
    private var datePublicationResultat: Date? = nil

    /// Intervalle minimal entre deux publications de `dernierResultat` (2 fois par seconde).
    private static let intervalleMinPublicationResultat: TimeInterval = 0.5

    /// Seuil de l'estimation de secours par points de repère : rapport
    /// (distance verticale yeux-nez) / (distance verticale nez-bouche) au-delà
    /// duquel la tête est considérée baissée. De face, ce rapport vaut environ
    /// 1 à 1,5 ; augmenter la valeur pour réduire les faux positifs.
    private static let seuilRapportYeuxNezBouche: Double = 2.2

    // MARK: - Initialisation

    init(detecteurTelephone: DetecteurTelephone = DetecteurTelephone()) {
        self.detecteurTelephone = detecteurTelephone
        // Préférence persistée, vraie par défaut si jamais enregistrée.
        let active = UserDefaults.standard.object(forKey: Constantes.cleDetectionTeteBaissee) as? Bool ?? true
        self.detectionTeteBaisseeActive = active
        self.machine = MachineEtatConcentration(detectionTeteBaisseeActive: active)
    }

    // MARK: - Analyse

    /// Analyse une image de la caméra. Appelée depuis la file vidéo série de
    /// `CameraManager` (déjà limitée à une image sur N). Traitement synchrone.
    func analyser(pixelBuffer: CVPixelBuffer) {
        // Détection désactivée (pause) : aucun traitement Vision ni Core ML.
        guard file.sync(execute: { detectionActiveFile }) else { return }

        let detectionTeteActive = file.sync { machine.detectionTeteBaisseeActive }

        // 1. Visage et inclinaison. nil = erreur technique : l'image est ignorée
        //    (on ne veut pas déclencher une pause à cause d'un incident Vision).
        guard let visage = analyserVisage(dans: pixelBuffer, detectionTeteActive: detectionTeteActive) else {
            return
        }

        // 2. Téléphone (renvoie false si aucun modèle n'est disponible).
        let telephone = detecteurTelephone.detecterTelephone(dans: pixelBuffer)

        let resultat = ResultatAnalyse(visageDetecte: visage.detecte,
                                       telephoneDetecte: telephone,
                                       teteBaissee: visage.teteBaissee,
                                       horodatage: Date())

        // 3. Machine d'états et décision de publication, sur la file privée.
        let publication: Publication? = file.sync {
            machine.mettreAJour(avec: resultat)
            return preparerPublication(pour: resultat)
        }

        // 4. Publication sur le fil principal, seulement si quelque chose a changé.
        if let publication {
            DispatchQueue.main.async { [weak self] in
                self?.appliquer(publication)
            }
        }
    }

    /// Remet la machine et les propriétés publiées à l'état initial.
    func reinitialiser() {
        file.sync {
            machine.reinitialiser()
            etatPublie = .concentre
            raisonPubliee = nil
            resultatPublie = nil
            datePublicationResultat = nil
        }
        let remiseAZero = { [weak self] in
            guard let self else { return }
            self.etat = .concentre
            self.raison = nil
            self.dernierResultat = nil
        }
        if Thread.isMainThread {
            remiseAZero()
        } else {
            DispatchQueue.main.async(execute: remiseAZero)
        }
    }

    // MARK: - Publication

    /// Changements à appliquer sur le fil principal.
    private struct Publication {
        /// Nouvel état et nouvelle raison, si l'un des deux a changé.
        var etatEtRaison: (EtatConcentration, RaisonDeconcentration?)?
        /// Nouveau dernier résultat, s'il doit être publié.
        var resultat: ResultatAnalyse?
    }

    /// Compare avec les dernières valeurs publiées. À appeler depuis `file`.
    private func preparerPublication(pour resultat: ResultatAnalyse) -> Publication? {
        var publication = Publication()

        if machine.etat != etatPublie || machine.raison != raisonPubliee {
            etatPublie = machine.etat
            raisonPubliee = machine.raison
            publication.etatEtRaison = (machine.etat, machine.raison)
        }

        // dernierResultat : publié seulement si son contenu (hors horodatage) a
        // changé, et au plus toutes les 0,5 s pour ne pas saturer SwiftUI.
        // Un changement retardé n'est pas perdu : il sera publié à l'image suivante
        // qui arrive après l'intervalle.
        let contenuChange = resultatPublie.map {
            $0.visageDetecte != resultat.visageDetecte
                || $0.telephoneDetecte != resultat.telephoneDetecte
                || $0.teteBaissee != resultat.teteBaissee
        } ?? true
        let intervalleEcoule = datePublicationResultat.map {
            resultat.horodatage.timeIntervalSince($0) >= Self.intervalleMinPublicationResultat
        } ?? true
        if contenuChange && intervalleEcoule {
            resultatPublie = resultat
            datePublicationResultat = resultat.horodatage
            publication.resultat = resultat
        }

        if publication.etatEtRaison == nil && publication.resultat == nil {
            return nil
        }
        return publication
    }

    /// Applique une publication. Fil principal uniquement.
    private func appliquer(_ publication: Publication) {
        if let changement = publication.etatEtRaison {
            if etat != changement.0 { etat = changement.0 }
            if raison != changement.1 { raison = changement.1 }
        }
        if let resultat = publication.resultat {
            dernierResultat = resultat
        }
    }

    // MARK: - Vision

    /// Résultat de l'analyse du visage pour une image.
    private struct AnalyseVisage {
        var detecte: Bool
        var teteBaissee: Bool
    }

    /// Détecte le visage et son inclinaison. Renvoie nil si l'image doit être
    /// ignorée (erreur technique de Vision).
    private func analyserVisage(dans pixelBuffer: CVPixelBuffer,
                                detectionTeteActive: Bool) -> AnalyseVisage? {
        let gestionnaire = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                                 orientation: .up,
                                                 options: [:])

        // Révision 3 : fournit pitch / yaw / roll (macOS 12+).
        let requeteVisages = VNDetectFaceRectanglesRequest()
        requeteVisages.revision = VNDetectFaceRectanglesRequestRevision3

        do {
            try gestionnaire.perform([requeteVisages])
        } catch {
            return gererErreurVision(error)
        }

        let visages = requeteVisages.results ?? []
        // Le plus grand visage est celui de l'utilisateur, assis devant l'écran.
        guard let visage = visages.max(by: { Self.aire($0.boundingBox) < Self.aire($1.boundingBox) }) else {
            return AnalyseVisage(detecte: false, teteBaissee: false)
        }

        // Inutile de mesurer l'inclinaison si la détection est désactivée.
        guard detectionTeteActive else {
            return AnalyseVisage(detecte: true, teteBaissee: false)
        }

        // Points de repère du visage principal (pour l'estimation de secours).
        let requeteReperes = VNDetectFaceLandmarksRequest()
        requeteReperes.inputFaceObservations = [visage]
        var visageAvecReperes: VNFaceObservation?
        do {
            try gestionnaire.perform([requeteReperes])
            visageAvecReperes = requeteReperes.results?.first
        } catch {
            // Les points de repère ne sont qu'un complément : en cas d'échec,
            // on garde le visage détecté et on se contente du pitch s'il existe.
            visageAvecReperes = nil
        }

        let teteBaissee = estTeteBaissee(visage: visage, visageAvecReperes: visageAvecReperes)
        return AnalyseVisage(detecte: true, teteBaissee: teteBaissee)
    }

    /// Décide si la tête est fortement baissée.
    ///
    /// Méthode principale : l'angle `pitch` (radians) fourni par Vision.
    /// ATTENTION : la convention de signe du pitch de Vision doit être vérifiée
    /// sur la machine (regarder ses notes et observer la valeur de `pitch`).
    /// On suppose ici qu'une tête penchée vers le bas donne un pitch POSITIF ;
    /// si ce n'est pas le cas, il suffit d'inverser le test
    /// (`pitch < -Constantes.seuilPitchTeteBaissee`).
    ///
    /// Le délai de `MachineEtatConcentration` (2 s) évite qu'un simple coup d'œil
    /// au clavier ne déclenche la pause.
    private func estTeteBaissee(visage: VNFaceObservation, visageAvecReperes: VNFaceObservation?) -> Bool {
        if let pitch = visage.pitch ?? visageAvecReperes?.pitch {
            return pitch.doubleValue > Constantes.seuilPitchTeteBaissee
        }
        // Pas de pitch disponible : estimation de secours par les points de repère.
        if let reperes = visageAvecReperes?.landmarks,
           let estimation = Self.estimerTeteBaissee(reperes: reperes) {
            return estimation
        }
        // Aucune information fiable : on ne signale rien (pas de faux positif).
        return false
    }

    /// Estimation de secours de la tête baissée à partir des points de repère.
    ///
    /// Les points sont normalisés dans la boîte du visage (origine en bas à
    /// gauche, y vers le haut). On mesure :
    /// - la distance verticale entre le milieu des yeux et le bout du nez ;
    /// - la distance verticale entre le bout du nez et le centre de la bouche.
    ///
    /// De face, ces deux distances sont comparables (rapport ≈ 1 à 1,5). Quand
    /// la tête se penche vers l'avant, la perspective rapproche le bout du nez
    /// de la bouche à l'image : la seconde distance diminue et le rapport
    /// augmente. Au-delà de `seuilRapportYeuxNezBouche`, la tête est jugée
    /// baissée. Si le nez passe sous la bouche, la tête est très baissée.
    /// Renvoie nil si les points sont absents ou incohérents.
    private static func estimerTeteBaissee(reperes: VNFaceLandmarks2D) -> Bool? {
        guard let oeilGauche = reperes.leftEye?.normalizedPoints, !oeilGauche.isEmpty,
              let oeilDroit = reperes.rightEye?.normalizedPoints, !oeilDroit.isEmpty,
              let nez = reperes.nose?.normalizedPoints, !nez.isEmpty,
              let levres = reperes.outerLips?.normalizedPoints, !levres.isEmpty else {
            return nil
        }

        let yYeux = moyenneY(oeilGauche + oeilDroit)
        // Le bout du nez est le point le plus bas de la région du nez.
        let yNez = Double(nez.map { $0.y }.min() ?? 0)
        let yBouche = moyenneY(levres)

        let distanceYeuxNez = yYeux - yNez
        let distanceNezBouche = yNez - yBouche

        // Yeux sous le nez : points incohérents, on ne conclut rien.
        guard distanceYeuxNez > 0 else { return nil }
        // Nez au niveau ou sous la bouche : tête très baissée.
        guard distanceNezBouche > 0.001 else { return true }

        return distanceYeuxNez / distanceNezBouche > seuilRapportYeuxNezBouche
    }

    /// Ordonnée moyenne d'un ensemble de points.
    private static func moyenneY(_ points: [CGPoint]) -> Double {
        guard !points.isEmpty else { return 0 }
        return points.reduce(0) { $0 + Double($1.y) } / Double(points.count)
    }

    /// Aire d'un rectangle normalisé.
    private static func aire(_ rectangle: CGRect) -> CGFloat {
        rectangle.width * rectangle.height
    }

    /// Traite une erreur Vision.
    /// - Erreur technique (mémoire, image invalide, requête non prise en charge…) :
    ///   renvoie nil, l'image est ignorée et l'état ne bouge pas.
    /// - Autre erreur : l'image est traitée comme une image sans visage. Grâce au
    ///   délai d'absence (3 s), une erreur isolée ne provoque jamais de pause.
    private func gererErreurVision(_ erreur: Error) -> AnalyseVisage? {
        let erreurNS = erreur as NSError
        if erreurNS.domain == VNErrorDomain, let codeVision = VNErrorCode(rawValue: erreurNS.code) {
            switch codeVision {
            case .requestCancelled, .internalError, .outOfMemory, .ioError,
                 .invalidImage, .invalidFormat, .invalidArgument, .invalidOption,
                 .missingOption, .invalidOperation, .invalidModel, .notImplemented,
                 .unsupportedRevision, .unsupportedRequest, .operationFailed:
                print("[DetecteurConcentration] Erreur technique Vision, image ignorée : \(erreur.localizedDescription)")
                return nil
            default:
                break
            }
        }
        print("[DetecteurConcentration] Erreur Vision, image traitée comme sans visage : \(erreur.localizedDescription)")
        return AnalyseVisage(detecte: false, teteBaissee: false)
    }
}
