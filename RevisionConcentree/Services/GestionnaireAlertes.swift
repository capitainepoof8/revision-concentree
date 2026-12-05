import Foundation
import AVFoundation
import AppKit
import UserNotifications

/// Gère les alertes de la session : notifications système, bips générés pendant
/// le compte à rebours et son de déconcentration. Tout est local.
@MainActor
final class GestionnaireAlertes: NSObject, ObservableObject {

    // MARK: - Préférences publiées (persistées dans UserDefaults)

    /// Bips pendant les 10 dernières secondes d'une phase.
    @Published var bipsActifs: Bool {
        didSet { UserDefaults.standard.set(bipsActifs, forKey: Constantes.cleBipsActifs) }
    }

    /// Notifications système au début de chaque phase.
    @Published var notificationsActives: Bool {
        didSet { UserDefaults.standard.set(notificationsActives, forKey: Constantes.cleNotificationsActives) }
    }

    /// Son joué lors d'une déconcentration.
    @Published var sonDeconcentrationActif: Bool {
        didSet { UserDefaults.standard.set(sonDeconcentrationActif, forKey: Constantes.cleSonActive) }
    }

    // MARK: - Bips

    /// Moteur audio, démarré paresseusement au premier bip.
    private let moteurAudio = AVAudioEngine()

    /// Lecteur des bips.
    private let lecteurBips = AVAudioPlayerNode()

    /// Format commun : Float32 mono à 44 100 Hz.
    private let formatBips: AVAudioFormat?

    /// Bip court (chaque seconde) et bip long (à zéro), générés une fois.
    private var tamponCourt: AVAudioPCMBuffer?
    private var tamponLong: AVAudioPCMBuffer?

    /// Vrai une fois le moteur démarré et le graphe connecté.
    private var moteurPret = false

    /// Observateur des changements de configuration audio.
    private var observateurConfiguration: NSObjectProtocol?

    // MARK: - Initialisation

    override init() {
        let defauts = UserDefaults.standard
        bipsActifs = defauts.object(forKey: Constantes.cleBipsActifs) as? Bool ?? true
        notificationsActives = defauts.object(forKey: Constantes.cleNotificationsActives) as? Bool ?? true
        sonDeconcentrationActif = defauts.object(forKey: Constantes.cleSonActive) as? Bool ?? true
        formatBips = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
        super.init()

        // Génère les deux bips en mémoire (aucun fichier audio).
        if let format = formatBips {
            tamponCourt = Self.genererBip(duree: Constantes.dureeBipCourt, format: format)
            tamponLong = Self.genererBip(duree: Constantes.dureeBipLong, format: format)
        }

        // Le centre de notifications nous demande s'il faut afficher une bannière.
        UNUserNotificationCenter.current().delegate = self

        // Si le moteur est arrêté par un changement de périphérique, on le redémarrera au bip suivant.
        observateurConfiguration = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: moteurAudio,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.moteurPret = false
            }
        }
    }

    deinit {
        if let observateurConfiguration {
            NotificationCenter.default.removeObserver(observateurConfiguration)
        }
    }

    // MARK: - Notifications

    /// Demande l'autorisation d'envoyer des notifications.
    func demanderAutorisationNotifications() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            print("[GestionnaireAlertes] Autorisation des notifications impossible : \(error.localizedDescription)")
        }
    }

    /// Envoie une notification immédiate, sans son.
    private func notifier(titre: String, corps: String) {
        guard notificationsActives else { return }
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        contenu.body = corps
        contenu.sound = nil
        let requete = UNNotificationRequest(identifier: UUID().uuidString, content: contenu, trigger: nil)
        UNUserNotificationCenter.current().add(requete) { erreur in
            if let erreur {
                print("[GestionnaireAlertes] Notification impossible : \(erreur.localizedDescription)")
            }
        }
    }

    // MARK: - Notifications de phase

    /// Notifie le début d'une phase (si les notifications sont activées).
    func annoncerDebutPhase(section: SectionRoadmap,
                            nombreSections: Int,
                            phase: PhaseSection,
                            duree: TimeInterval,
                            sectionSuivante: SectionRoadmap?) {
        let minutes = Self.libelleMinutes(duree)
        let texte: String
        let titre: String
        switch phase {
        case .revision, .precis:
            texte = "Section \(section.ordre) : \(section.titre). \(phase.libelleAnnonce), \(minutes)."
            titre = "Section \(section.ordre)/\(nombreSections) · \(phase.libelleAnnonce)"
        case .pause:
            var message = "Pause, \(minutes)."
            if let suivante = sectionSuivante {
                message += " Prochaine section : \(suivante.titre)."
            }
            texte = message
            titre = "Pause"
        }
        notifier(titre: titre, corps: texte)
    }

    /// Notifie la fin de la roadmap (si les notifications sont activées).
    func annoncerFinRoadmap(matiere: String) {
        let texte = "Roadmap terminée : \(matiere). Bravo pour votre travail !"
        notifier(titre: "Roadmap terminée", corps: texte)
    }

    /// Arrête le lecteur de bips en cours.
    func arreterTout() {
        guard moteurPret else { return }
        lecteurBips.stop()
    }

    // MARK: - Alerte de déconcentration

    /// Joue un petit son quand l'utilisateur se déconcentre.
    func alerteDeconcentration() {
        guard sonDeconcentrationActif else { return }
        NSSound(named: NSSound.Name("Tink"))?.play()
    }

    // MARK: - Bips

    /// Bip court (une fois par seconde pendant les 10 dernières secondes).
    func bipSeconde() {
        jouer(tamponCourt)
    }

    /// Bip long (à zéro).
    func bipFinal() {
        jouer(tamponLong)
    }

    /// Joue un tampon, en démarrant le moteur si nécessaire.
    private func jouer(_ tampon: AVAudioPCMBuffer?) {
        guard bipsActifs, let tampon, preparerMoteur() else { return }
        // .interrupts remplace un bip encore en cours.
        lecteurBips.scheduleBuffer(tampon, at: nil, options: .interrupts, completionHandler: nil)
        if !lecteurBips.isPlaying {
            lecteurBips.play()
        }
    }

    /// Prépare et démarre le moteur audio (une fois, ou après une interruption).
    private func preparerMoteur() -> Bool {
        if moteurPret && moteurAudio.isRunning { return true }
        guard let format = formatBips else { return false }

        // Le graphe n'est connecté qu'une seule fois.
        if moteurAudio.attachedNodes.contains(lecteurBips) == false {
            moteurAudio.attach(lecteurBips)
            moteurAudio.connect(lecteurBips, to: moteurAudio.mainMixerNode, format: format)
        }
        if !moteurAudio.isRunning {
            do {
                try moteurAudio.start()
            } catch {
                print("[GestionnaireAlertes] Démarrage du moteur audio impossible : \(error.localizedDescription)")
                return false
            }
        }
        moteurPret = true
        return true
    }

    /// Génère une sinusoïde avec fondu d'entrée et de sortie de 5 ms (évite les clics).
    private static func genererBip(duree: TimeInterval, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frequenceEchantillonnage = format.sampleRate
        let nombreImages = AVAudioFrameCount(duree * frequenceEchantillonnage)
        guard nombreImages > 0,
              let tampon = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: nombreImages),
              let canal = tampon.floatChannelData?[0] else { return nil }
        tampon.frameLength = nombreImages

        let imagesFondu = Int(0.005 * frequenceEchantillonnage)
        let total = Int(nombreImages)
        for i in 0..<total {
            let phase = 2.0 * Double.pi * Constantes.frequenceBipHz * Double(i) / frequenceEchantillonnage
            var enveloppe: Float = 1
            if i < imagesFondu {
                enveloppe = Float(i) / Float(imagesFondu)
            } else if i >= total - imagesFondu {
                enveloppe = Float(total - 1 - i) / Float(imagesFondu)
            }
            canal[i] = Float(sin(phase)) * Constantes.volumeBip * enveloppe
        }
        return tampon
    }

    // MARK: - Texte

    /// « 1 minute » ou « 20 minutes », durée arrondie à la minute (au moins 1).
    private static func libelleMinutes(_ duree: TimeInterval) -> String {
        let minutes = max(1, Int((duree / 60).rounded()))
        return minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }
}

// MARK: - Notifications au premier plan

extension GestionnaireAlertes: UNUserNotificationCenterDelegate {

    /// Affiche la bannière même quand l'app est au premier plan.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
