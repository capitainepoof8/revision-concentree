import Foundation

/// Constantes partagées de l'application.
///
/// Les délais ci-dessous évitent les faux positifs : un clignement des yeux,
/// un mouvement rapide de la tête ou une image floue ne doivent pas mettre
/// la session en pause. On peut les ajuster ici sans toucher au reste du code.
enum Constantes {

    // MARK: - Délais de détection (en secondes)

    /// Durée sans visage détecté avant de considérer l'utilisateur absent.
    static let delaiAbsenceVisage: TimeInterval = 3.0

    /// Durée pendant laquelle un téléphone doit être visible avant d'être signalé.
    static let delaiTelephoneDetecte: TimeInterval = 2.0

    /// Durée pendant laquelle la tête doit rester baissée avant d'être signalée.
    static let delaiTeteBaissee: TimeInterval = 2.0

    /// Durée de concentration retrouvée avant de relancer le timer après une pause.
    static let delaiReprise: TimeInterval = 2.0

    // MARK: - Analyse vidéo

    /// Angle d'inclinaison (pitch) au-delà duquel la tête est considérée baissée, en radians (environ 20 degrés).
    /// Augmenter cette valeur pour réduire les faux positifs.
    static let seuilPitchTeteBaissee: Double = 0.35

    /// On analyse une image sur N pour économiser le processeur.
    static let intervalleAnalyseImages: Int = 4

    /// Confiance minimale (0 à 1) pour qu'une détection de téléphone soit retenue.
    static let seuilConfianceTelephone: Float = 0.5

    /// Nom du modèle Core ML compilé (.mlmodelc) attendu dans le bundle.
    static let nomModeleTelephone: String = "yolov8n"

    /// Index de la classe « cell phone » dans le jeu de données COCO.
    static let indexClasseTelephoneCOCO: Int = 67

    // MARK: - Timer Pomodoro

    /// Durées de session proposées à l'utilisateur, en minutes.
    static let dureesSessionMinutes: [Int] = [25, 45, 60]

    /// Durée de session sélectionnée par défaut, en minutes.
    static let dureeParDefautMinutes: Int = 25

    // MARK: - Clés de préférences (UserDefaults / AppStorage)

    /// Signet (bookmark) du dossier d'enregistrement choisi par l'utilisateur.
    static let cleDossierEnregistrement = "signetDossierEnregistrement"

    /// Indique si la session vidéo est enregistrée.
    static let cleEnregistrerSession = "enregistrerSession"

    /// Indique si le son est actif.
    static let cleSonActive = "sonActive"

    /// Indique si la détection de tête baissée est activée.
    static let cleDetectionTeteBaissee = "detectionTeteBaisseeActive"

    // MARK: - Sauvegarde

    /// Délai d'attente après la dernière modification avant la sauvegarde automatique des notes, en secondes.
    static let delaiSauvegardeAutomatique: TimeInterval = 1.0

    // MARK: - Roadmap, phases et alertes (V2)

    // Note : en V2, `dureesSessionMinutes` et `dureeParDefautMinutes` ne servent plus,
    // car les durées sont fournies par la roadmap. Elles sont conservées pour compatibilité.

    /// Compte à rebours affiché et bips joués pendant les N dernières secondes d'une phase.
    static let secondesCompteARebours: Int = 10

    /// Fréquence du bip d'alerte, en hertz.
    static let frequenceBipHz: Double = 880

    /// Durée d'un bip court, en secondes.
    static let dureeBipCourt: TimeInterval = 0.12

    /// Durée d'un bip long, en secondes.
    static let dureeBipLong: TimeInterval = 0.6

    /// Volume des bips, de 0 (silence) à 1 (maximum).
    static let volumeBip: Float = 0.25

    /// Flou appliqué au document pendant la phase PRÉCIS.
    static let rayonFlouPrecis: Double = 28

    /// Écart toléré (en proportion) entre `duree_totale_min` et la somme des phases
    /// avant d'afficher un avertissement.
    static let ecartToleranceDureeTotale: Double = 0.10

    /// Clé de préférence : bips activés.
    static let cleBipsActifs: String = "bipsActifs"

    /// Clé de préférence : notifications activées.
    static let cleNotificationsActives: String = "notificationsActives"

    /// Clé de préférence : signets des dossiers de documents.
    static let cleSignetsDossiersDocuments: String = "signetsDossiersDocuments"

    /// Clé de préférence : n'afficher que les pages de la section courante.
    static let cleAfficherUniquementPagesSection: String = "afficherUniquementPagesSection"
}
