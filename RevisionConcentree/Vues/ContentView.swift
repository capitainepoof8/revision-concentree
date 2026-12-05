import SwiftUI
import AppKit

/// Fenêtre principale : bandeau en haut, caméra à gauche, révision (ou accueil) à droite.
struct ContentView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var camera: CameraManager
    @EnvironmentObject var detecteur: DetecteurConcentration
    @EnvironmentObject var roadmap: GestionnaireRoadmap
    @EnvironmentObject var minuteur: MinuteurPhase
    @EnvironmentObject var notes: GestionnaireNotes
    @EnvironmentObject var document: GestionnaireDocument
    @EnvironmentObject var alertes: GestionnaireAlertes

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                BandeauSectionView()
                HSplitView {
                    VoletCameraView()
                        .frame(minWidth: 300, idealWidth: 340, maxWidth: 440)
                    zoneDroite
                        .frame(minWidth: 500)
                }
            }

            // Pause de concentration : demande de se reconcentrer.
            if minuteur.superpositionVisible {
                SuperpositionPauseView(raison: detecteur.raison)
                    .transition(.opacity)
                    .zIndex(1)
            }

            // Dernières secondes de la phase : grand compte à rebours.
            if minuteur.compteAReboursVisible {
                CompteAReboursView(secondes: minuteur.secondesRestantesEntieres)
                    .transition(.opacity)
                    .zIndex(2)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: minuteur.superpositionVisible)
        .animation(.easeInOut(duration: 0.3), value: minuteur.compteAReboursVisible)
        // Récapitulatif de fin, en feuille.
        .sheet(isPresented: Binding(
            get: { coordinateur.recapitulatifVisible },
            set: { if !$0 { coordinateur.fermerRecapitulatif() } }
        )) {
            RecapitulatifView()
                .environmentObject(coordinateur)
                .environmentObject(camera)
                .environmentObject(detecteur)
                .environmentObject(roadmap)
                .environmentObject(minuteur)
                .environmentObject(notes)
                .environmentObject(document)
                .environmentObject(alertes)
        }
        // Au lancement : caméra, détection, notifications.
        .task {
            await coordinateur.demarrerServices()
        }
        // Glisser-déposer sur toute la fenêtre : roadmap (.json) ou document.
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            if url.pathExtension.lowercased() == "json" {
                return coordinateur.importerRoadmap(url: url)
            }
            return document.ouvrir(url: url)
        }
        // Erreur d'import du roadmap, avec le message complet.
        .alert("Roadmap invalide", isPresented: Binding(
            get: { roadmap.erreurImport != nil },
            set: { if !$0 { roadmap.erreurImport = nil } }
        )) {
            Button("OK", role: .cancel) { roadmap.erreurImport = nil }
        } message: {
            Text(roadmap.erreurImport ?? "")
                .textSelection(.enabled)
        }
        // À la fermeture : sauvegarde et arrêt propre.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            notes.sauvegarderMaintenant()
            camera.arreterEnregistrement()
            camera.arreter()
            alertes.arreterTout()
        }
    }

    /// Accueil tant qu'aucune roadmap n'est chargée, sinon volet de révision.
    @ViewBuilder
    private var zoneDroite: some View {
        if roadmap.roadmap == nil {
            EcranAccueilView()
        } else {
            VoletRevisionView()
        }
    }
}
