import SwiftUI

/// Boutons de contrôle de la session : démarrer/pause, section suivante et réinitialiser.
struct ControlesSessionView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var minuteur: MinuteurPhase
    @EnvironmentObject var roadmap: GestionnaireRoadmap

    /// Affiche la confirmation avant de réinitialiser toute la roadmap.
    @State private var confirmationVisible = false

    /// Vrai quand le minuteur tourne (le bouton principal sert alors à mettre en pause).
    private var enMarche: Bool {
        minuteur.etat == .enCours || minuteur.etat == .pauseAutomatique
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Bouton principal, activé aussi par la barre d'espace.
                Button {
                    coordinateur.basculerDemarrerPause()
                } label: {
                    Label(minuteur.libelleBoutonPrincipal,
                          systemImage: enMarche ? "pause.fill" : "play.fill")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!coordinateur.roadmapChargee || roadmap.estTerminee)

                // Saute à la section suivante.
                Button {
                    coordinateur.sectionSuivante()
                } label: {
                    Label("Section suivante", systemImage: "forward.end.fill")
                }
                .buttonStyle(.bordered)
                .disabled(!coordinateur.roadmapChargee || roadmap.estTerminee)
            }

            // Remise à zéro de toute la roadmap, raccourci Cmd+R.
            Button {
                confirmationVisible = true
            } label: {
                Label("Réinitialiser", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(.bordered)
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!coordinateur.roadmapChargee)
            .confirmationDialog("Réinitialiser toute la roadmap ?",
                                isPresented: $confirmationVisible,
                                titleVisibility: .visible) {
                Button("Réinitialiser", role: .destructive) {
                    coordinateur.reinitialiser()
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("La progression et les statistiques seront remises à zéro.")
            }
        }
        .controlSize(.large)
    }
}
