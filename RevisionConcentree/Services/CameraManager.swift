import AVFoundation
import AppKit
import Combine

/// Gère la caméra : autorisation, capture vidéo, envoi d'une image sur N vers l'analyse
/// et enregistrement optionnel de la session dans un fichier .mov.
final class CameraManager: NSObject, ObservableObject {

    // MARK: - API publique

    /// Session de capture (utilisée par l'aperçu).
    let session = AVCaptureSession()

    /// Statut de l'autorisation d'accès à la caméra.
    @Published private(set) var autorisation: StatutAutorisationCamera

    /// Vrai quand la session de capture tourne.
    @Published private(set) var sessionActive: Bool = false

    /// Vrai pendant l'enregistrement d'un fichier vidéo.
    @Published private(set) var enregistrementEnCours: Bool = false

    /// Option de l'utilisateur : enregistrer la session (persistée).
    @Published var enregistrerSession: Bool {
        didSet {
            UserDefaults.standard.set(enregistrerSession, forKey: Constantes.cleEnregistrerSession)
        }
    }

    /// Dossier où sont enregistrées les vidéos (restauré depuis un signet).
    @Published private(set) var dossierEnregistrement: URL?

    /// Dernier message d'erreur à afficher.
    @Published var messageErreur: String?

    /// Appelée SUR LA FILE VIDÉO (pas le thread principal) pour 1 image sur N.
    var surNouvelleImage: ((CVPixelBuffer) -> Void)?

    // MARK: - État interne

    /// File série dédiée à la configuration et au démarrage/arrêt de la session.
    private let fileSession = DispatchQueue(label: "revision.camera.session")

    /// File série qui reçoit les images vidéo.
    private let fileVideo = DispatchQueue(label: "revision.camera.video")

    /// Sortie fournissant les images brutes pour l'analyse.
    private let sortieVideo = AVCaptureVideoDataOutput()

    /// Sortie qui écrit le fichier .mov.
    private let sortieFilm = AVCaptureMovieFileOutput()

    /// Vrai une fois la session configurée (accédé uniquement sur la file de session).
    private var sessionConfiguree = false

    /// Compteur d'images pour le modulo (accédé uniquement sur la file vidéo).
    private var compteurImages = 0

    /// Dossier dont l'accès security-scoped est actuellement ouvert (accédé sur le main thread).
    private var dossierAccesOuvert: URL?

    /// Observateur des erreurs d'exécution de la session.
    private var observateurErreur: NSObjectProtocol?

    // MARK: - Initialisation

    override init() {
        // Lit le statut système actuel de l'autorisation.
        autorisation = CameraManager.convertir(AVCaptureDevice.authorizationStatus(for: .video))
        // Restaure l'option d'enregistrement.
        enregistrerSession = UserDefaults.standard.bool(forKey: Constantes.cleEnregistrerSession)
        super.init()

        // Restaure le dossier d'enregistrement depuis le signet.
        dossierEnregistrement = restaurerDossier()

        // Écoute les erreurs d'exécution de la session de capture.
        observateurErreur = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            let erreur = notification.userInfo?[AVCaptureSessionErrorKey] as? NSError
            self?.messageErreur = "Erreur de caméra : \(erreur?.localizedDescription ?? "inconnue")"
        }
    }

    deinit {
        if let observateurErreur {
            NotificationCenter.default.removeObserver(observateurErreur)
        }
    }

    // MARK: - Autorisation

    /// Demande l'accès à la caméra si l'utilisateur n'a pas encore répondu.
    func demanderAutorisation() async {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        // Met à jour le statut publié sur le thread principal.
        let statut = CameraManager.convertir(AVCaptureDevice.authorizationStatus(for: .video))
        await MainActor.run { self.autorisation = statut }
    }

    /// Convertit le statut AVFoundation vers le type de l'application.
    private static func convertir(_ statut: AVAuthorizationStatus) -> StatutAutorisationCamera {
        switch statut {
        case .authorized: return .autorisee
        case .denied: return .refusee
        case .restricted: return .restreinte
        case .notDetermined: return .nonDeterminee
        @unknown default: return .refusee
        }
    }

    /// Ouvre les réglages de confidentialité de la caméra.
    func ouvrirReglagesConfidentialite() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Démarrage / arrêt

    /// Configure (une seule fois) puis démarre la session, hors du thread principal.
    func demarrer() {
        // Rien à faire sans autorisation.
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }

        fileSession.async { [weak self] in
            guard let self else { return }

            // Configuration unique de la session.
            if !self.sessionConfiguree {
                guard self.configurerSession() else { return }
                self.sessionConfiguree = true
            }

            // Démarre la capture si besoin.
            if !self.session.isRunning {
                self.session.startRunning()
            }
            let active = self.session.isRunning
            DispatchQueue.main.async { self.sessionActive = active }
        }
    }

    /// Arrête l'enregistrement éventuel puis la session.
    func arreter() {
        fileSession.async { [weak self] in
            guard let self else { return }
            // Termine proprement le fichier en cours.
            if self.sortieFilm.isRecording {
                self.sortieFilm.stopRecording()
            }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async { self.sessionActive = false }
        }
    }

    /// Configure entrées et sorties. À appeler uniquement sur la file de session.
    private func configurerSession() -> Bool {
        // Cherche une caméra.
        guard let camera = AVCaptureDevice.default(for: .video) else {
            DispatchQueue.main.async { self.messageErreur = "Aucune caméra détectée" }
            return false
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // Qualité de capture.
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }

        // Entrée vidéo (pas d'audio).
        do {
            let entree = try AVCaptureDeviceInput(device: camera)
            guard session.canAddInput(entree) else {
                DispatchQueue.main.async { self.messageErreur = "Impossible d'utiliser la caméra" }
                return false
            }
            session.addInput(entree)
        } catch {
            let description = error.localizedDescription
            DispatchQueue.main.async { self.messageErreur = "Erreur de caméra : \(description)" }
            return false
        }

        // Sortie des images pour l'analyse.
        sortieVideo.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        sortieVideo.alwaysDiscardsLateVideoFrames = true
        sortieVideo.setSampleBufferDelegate(self, queue: fileVideo)
        if session.canAddOutput(sortieVideo) {
            session.addOutput(sortieVideo)
        }

        // Sortie d'enregistrement du fichier .mov.
        if session.canAddOutput(sortieFilm) {
            session.addOutput(sortieFilm)
        }
        return true
    }

    // MARK: - Dossier d'enregistrement

    /// Demande à l'utilisateur de choisir le dossier des vidéos.
    @MainActor @discardableResult
    func choisirDossierEnregistrement() -> Bool {
        let panneau = NSOpenPanel()
        panneau.canChooseDirectories = true
        panneau.canChooseFiles = false
        panneau.canCreateDirectories = true
        panneau.allowsMultipleSelection = false
        panneau.prompt = "Choisir"
        panneau.message = "Choisissez le dossier où seront enregistrées les vidéos de vos sessions de révision."

        guard panneau.runModal() == .OK, let url = panneau.url else { return false }

        // Crée et enregistre un signet security-scoped.
        do {
            let signet = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(signet, forKey: Constantes.cleDossierEnregistrement)
            dossierEnregistrement = url
            return true
        } catch {
            messageErreur = "Impossible de mémoriser le dossier : \(error.localizedDescription)"
            return false
        }
    }

    /// Restaure le dossier depuis le signet enregistré (recrée le signet s'il est périmé).
    private func restaurerDossier() -> URL? {
        guard let donnees = UserDefaults.standard.data(forKey: Constantes.cleDossierEnregistrement) else {
            return nil
        }
        var perime = false
        guard let url = try? URL(
            resolvingBookmarkData: donnees,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &perime
        ) else { return nil }

        // Signet périmé : on en crée un nouveau pendant que l'accès est ouvert.
        if perime {
            let acces = url.startAccessingSecurityScopedResource()
            if let nouveau = try? url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                UserDefaults.standard.set(nouveau, forKey: Constantes.cleDossierEnregistrement)
            }
            if acces { url.stopAccessingSecurityScopedResource() }
        }
        return url
    }

    // MARK: - Enregistrement

    /// Démarre l'enregistrement d'un fichier .mov dans le dossier choisi.
    @MainActor
    func demarrerEnregistrement() {
        // Déjà en cours : rien à faire.
        guard !enregistrementEnCours else { return }

        // Pas de dossier : on le demande, et on abandonne si l'utilisateur annule.
        if dossierEnregistrement == nil {
            guard choisirDossierEnregistrement() else {
                enregistrerSession = false
                return
            }
        }
        guard let dossier = dossierEnregistrement else { return }

        // Ouvre l'accès security-scoped au dossier (fermé à la fin de l'enregistrement).
        if dossierAccesOuvert == nil, dossier.startAccessingSecurityScopedResource() {
            dossierAccesOuvert = dossier
        }

        // Nom de fichier horodaté.
        let formateur = DateFormatter()
        formateur.locale = Locale(identifier: "en_US_POSIX")
        formateur.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let fichier = dossier.appendingPathComponent("Session-\(formateur.string(from: Date())).mov")

        enregistrementEnCours = true

        // Lance l'enregistrement sur la file de session.
        fileSession.async { [weak self] in
            guard let self else { return }
            guard self.session.isRunning, !self.sortieFilm.isRecording else {
                // La session ne tourne pas : on annule proprement.
                DispatchQueue.main.async { self.terminerAcces(enregistrement: false) }
                return
            }
            self.sortieFilm.startRecording(to: fichier, recordingDelegate: self)
        }
    }

    /// Arrête l'enregistrement en cours.
    @MainActor
    func arreterEnregistrement() {
        guard enregistrementEnCours else { return }
        fileSession.async { [weak self] in
            guard let self, self.sortieFilm.isRecording else { return }
            self.sortieFilm.stopRecording()
        }
    }

    /// Ferme l'accès au dossier et met à jour l'état (appelé sur le thread principal).
    private func terminerAcces(enregistrement: Bool) {
        dossierAccesOuvert?.stopAccessingSecurityScopedResource()
        dossierAccesOuvert = nil
        enregistrementEnCours = enregistrement
    }
}

// MARK: - Images vidéo

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {

    /// Reçoit chaque image ; n'en transmet qu'une sur N à l'analyse.
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        compteurImages += 1
        guard compteurImages % Constantes.intervalleAnalyseImages == 0 else { return }
        guard let tampon = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        surNouvelleImage?(tampon)
    }
}

// MARK: - Fin d'enregistrement

extension CameraManager: AVCaptureFileOutputRecordingDelegate {

    /// Appelée quand le fichier .mov est terminé (ou en erreur).
    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        // Une erreur « terminée avec succès » n'en est pas une.
        var message: String?
        if let erreur = error as NSError? {
            let reussi = (erreur.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
            if !reussi {
                message = "Erreur d'enregistrement : \(erreur.localizedDescription)"
            }
        }
        DispatchQueue.main.async {
            self.terminerAcces(enregistrement: false)
            if let message { self.messageErreur = message }
        }
    }
}
