import Foundation
import Combine
import CoreVideo

/// Chef d'orchestre de l'application : relie caméra, détection, roadmap,
/// minuteur de phase, notes, document et alertes.
///
/// Enchaînement automatique d'une section :
/// RÉVISION -> PRÉCIS -> PAUSE (sauf dernière section / pause nulle) -> section suivante,
/// jusqu'à la fin de la roadmap (écran récapitulatif).
/// À chaque fin de phase : bip final, sauvegarde des notes, transition dans
/// `GestionnaireRoadmap`, puis préparation et démarrage de la phase suivante
/// avec notification.
@MainActor
final class CoordinateurRevision: ObservableObject {

    // MARK: - Objets coordonnés

    let camera: CameraManager
    let detecteur: DetecteurConcentration
    let roadmap: GestionnaireRoadmap
    let minuteur: MinuteurPhase
    let notes: GestionnaireNotes
    let document: GestionnaireDocument
    let alertes: GestionnaireAlertes

    // MARK: - État publié

    /// Affiche l'écran récapitulatif de fin de roadmap.
    @Published var recapitulatifVisible: Bool = false

    // MARK: - État interne

    /// Abonnements Combine (durée de vie liée au coordinateur).
    private var abonnements = Set<AnyCancellable>()

    // MARK: - Propriétés calculées

    var roadmapChargee: Bool { roadmap.roadmap != nil }

    /// Pendant le précis, le document est flouté : on résume de mémoire.
    var flouDocumentActif: Bool { roadmap.phase == .precis && !roadmap.estTerminee }

    /// Le bandeau clignote pendant les dernières secondes de la phase.
    var bandeauClignote: Bool { minuteur.compteAReboursVisible }

    // MARK: - Initialisation

    /// Crée tous les objets de l'application.
    convenience init() {
        self.init(camera: CameraManager(),
                  detecteur: DetecteurConcentration(),
                  roadmap: GestionnaireRoadmap(),
                  minuteur: MinuteurPhase(),
                  notes: GestionnaireNotes(),
                  document: GestionnaireDocument(),
                  alertes: GestionnaireAlertes())
    }

    /// Injection des dépendances (tests, aperçus).
    init(camera: CameraManager,
         detecteur: DetecteurConcentration,
         roadmap: GestionnaireRoadmap,
         minuteur: MinuteurPhase,
         notes: GestionnaireNotes,
         document: GestionnaireDocument,
         alertes: GestionnaireAlertes) {
        self.camera = camera
        self.detecteur = detecteur
        self.roadmap = roadmap
        self.minuteur = minuteur
        self.notes = notes
        self.document = document
        self.alertes = alertes
        cablage()
    }

    // MARK: - Câblage

    /// Relie les objets entre eux. Toutes les captures de `self` sont faibles.
    private func cablage() {
        // 1. L'état de concentration (publié sur le fil principal) pilote le minuteur.
        detecteur.$etat
            .sink { [weak self] etat in
                self?.minuteur.appliquerEtatConcentration(etat)
            }
            .store(in: &abonnements)

        // 2. Déconcentration confirmée : statistique de la section + alerte sonore.
        minuteur.surDeconcentration = { [weak self] in
            guard let self else { return }
            self.roadmap.enregistrerDeconcentration()
            self.alertes.alerteDeconcentration()
        }

        // 3. Temps concentré attribué à la section courante.
        minuteur.surTempsConcentre = { [weak self] delta in
            self?.roadmap.enregistrerTempsConcentre(delta)
        }

        // 4. Compte à rebours des dernières secondes : un bip par seconde.
        minuteur.surSecondeEntiere = { [weak self] _ in
            self?.alertes.bipSeconde()
        }

        // 5. Fin de phase : bip long, sauvegarde, transition, phase suivante.
        minuteur.surFinPhase = { [weak self] in
            self?.gererFinPhase()
        }

        // 6. Enregistrement vidéo : démarre quand le minuteur tourne et que l'option est active.
        minuteur.$etat
            .sink { [weak self] etat in
                guard let self else { return }
                if etat == .enCours,
                   self.camera.enregistrerSession,
                   !self.camera.enregistrementEnCours {
                    self.camera.demarrerEnregistrement()
                }
            }
            .store(in: &abonnements)

        // 7. Option d'enregistrement désactivée pendant un enregistrement : on l'arrête.
        camera.$enregistrerSession
            .sink { [weak self] active in
                guard let self else { return }
                if !active, self.camera.enregistrementEnCours {
                    self.camera.arreterEnregistrement()
                }
            }
            .store(in: &abonnements)
    }

    /// Crée le relais d'images hors de l'acteur principal : il est appelé sur la
    /// file vidéo de la caméra et transmet directement au détecteur (capture faible).
    nonisolated private static func creerRelaisImages(vers detecteur: DetecteurConcentration) -> (CVPixelBuffer) -> Void {
        return { [weak detecteur] tampon in
            detecteur?.analyser(pixelBuffer: tampon)
        }
    }

    // MARK: - Services

    /// Au lancement : autorisation caméra, branchement de l'analyse, démarrage
    /// de la caméra et autorisation des notifications.
    func demarrerServices() async {
        await camera.demanderAutorisation()
        camera.surNouvelleImage = Self.creerRelaisImages(vers: detecteur)
        camera.demarrer()
        await alertes.demanderAutorisationNotifications()
    }

    // MARK: - Import

    /// Import par panneau de sélection.
    func importerRoadmap() {
        if roadmap.importerAvecPanneau() {
            apresImport()
        }
    }

    /// Import d'un fichier donné (glisser-déposer, tests).
    @discardableResult
    func importerRoadmap(url: URL) -> Bool {
        guard roadmap.importer(url: url) else { return false }
        apresImport()
        return true
    }

    /// Prépare la première phase de la nouvelle roadmap, à l'arrêt et sans annonce.
    private func apresImport() {
        minuteur.reinitialiser()
        if let roadmapChargee = roadmap.roadmap {
            notes.chargerRoadmap(roadmapChargee)
        }
        recapitulatifVisible = false
        preparerPhase(demarrer: false, annoncer: false)
    }

    // MARK: - Commandes

    /// Bouton principal : premier démarrage d'une phase (avec annonce), ou pause/reprise.
    func basculerDemarrerPause() {
        guard roadmapChargee else { return }
        if roadmap.estTerminee {
            // Roadmap finie : on remontre simplement le récapitulatif.
            recapitulatifVisible = true
            return
        }
        if minuteur.etat == .arrete {
            roadmap.marquerDebutSessionSiBesoin()
            minuteur.demarrer()
            annoncerPhaseCourante()
        } else {
            minuteur.basculerDemarrerPause()
        }
    }

    /// Bouton « Section suivante ».
    func sectionSuivante() {
        guard roadmapChargee, !roadmap.estTerminee else { return }
        let tournait = minuteurTourne
        notes.sauvegarderMaintenant()
        if roadmap.passerSectionSuivante() == .finRoadmap {
            terminer()
        } else {
            preparerPhase(demarrer: tournait, annoncer: tournait)
        }
    }

    /// Saut direct à une section, en conservant l'état marche/arrêt du minuteur.
    func allerASection(index: Int) {
        guard roadmapChargee else { return }
        let tournait = minuteurTourne
        notes.sauvegarderMaintenant()
        recapitulatifVisible = false
        roadmap.allerASection(index: index)
        preparerPhase(demarrer: tournait, annoncer: tournait)
    }

    /// Repart du début de la roadmap.
    func reinitialiser() {
        alertes.arreterTout()
        minuteur.reinitialiser()
        roadmap.reinitialiser()
        preparerPhase(demarrer: false, annoncer: false)
        camera.arreterEnregistrement()
        recapitulatifVisible = false
    }

    func fermerRecapitulatif() {
        recapitulatifVisible = false
    }

    // MARK: - Enchaînement des phases

    /// Le minuteur est-il en marche (y compris en pause automatique) ?
    private var minuteurTourne: Bool {
        minuteur.etat == .enCours || minuteur.etat == .pauseAutomatique
    }

    /// Fin de la phase courante (appelée par le minuteur, déjà en `.termine`).
    private func gererFinPhase() {
        alertes.bipFinal()
        notes.sauvegarderMaintenant()
        let transition = roadmap.passerPhaseSuivante()
        if transition == .finRoadmap {
            terminer()
        } else {
            preparerPhase(demarrer: true, annoncer: true)
        }
    }

    /// Configure la phase courante : détection, document, minuteur, annonce.
    private func preparerPhase(demarrer: Bool, annoncer: Bool) {
        guard let section = roadmap.sectionCourante, !roadmap.estTerminee else { return }
        let phase = roadmap.phase

        // Détection désactivée pendant la pause (aucun traitement Vision).
        let detection = phase.detectionActive
        minuteur.surveillanceActive = detection
        // Chaque changement remet la machine d'états à zéro : on évite les changements inutiles.
        if detecteur.detectionActive != detection {
            detecteur.detectionActive = detection
        }

        // Document de la section, ouvert AVANT de lancer le minuteur : une
        // éventuelle demande d'accès au dossier (panneau modal) ne doit pas
        // consommer le temps de la phase.
        if phase != .pause && !documentDejaAffiche(pour: section) {
            document.ouvrirDocumentDeSection(nomFichier: section.document,
                                             dossier: roadmap.dossierRoadmap,
                                             pages: section.plagePages)
        }

        minuteur.configurerPhase(duree: roadmap.dureePhaseCourante,
                                 demarrerAutomatiquement: demarrer)

        if annoncer {
            annoncerPhaseCourante()
        }
    }

    /// Vrai si le document de la section est déjà affiché avec la même plage
    /// (par ex. passage de la révision au précis : on ne revient pas en haut).
    private func documentDejaAffiche(pour section: SectionRoadmap) -> Bool {
        guard let affiche = document.documentURL,
              document.plagePages == section.plagePages,
              let attendu = urlDocument(section.document) else { return false }
        return affiche.standardizedFileURL.path == attendu.standardizedFileURL.path
    }

    /// URL attendue du document d'une section (même règle que GestionnaireDocument).
    private func urlDocument(_ nom: String) -> URL? {
        if nom.hasPrefix("/") || nom.hasPrefix("~") {
            return URL(fileURLWithPath: (nom as NSString).expandingTildeInPath)
        }
        return roadmap.dossierRoadmap?.appendingPathComponent(nom)
    }

    /// Notification du début de la phase courante.
    private func annoncerPhaseCourante() {
        guard let section = roadmap.sectionCourante, !roadmap.estTerminee else { return }
        alertes.annoncerDebutPhase(section: section,
                                   nombreSections: roadmap.nombreSections,
                                   phase: roadmap.phase,
                                   duree: roadmap.dureePhaseCourante,
                                   sectionSuivante: roadmap.phase == .pause ? roadmap.sectionSuivante : nil)
    }

    /// Fin de la roadmap : arrêt de la détection et de l'enregistrement,
    /// sauvegarde, annonce et récapitulatif.
    private func terminer() {
        // Le minuteur reste en `.termine` (ou à l'arrêt après un saut de section).
        detecteur.detectionActive = false
        camera.arreterEnregistrement()
        notes.sauvegarderMaintenant()
        if let matiere = roadmap.roadmap?.matiere {
            alertes.annoncerFinRoadmap(matiere: matiere)
        }
        recapitulatifVisible = true
    }
}
