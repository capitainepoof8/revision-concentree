import SwiftUI

/// Statistiques de la session en cours.
struct StatistiquesSessionView: View {
    @EnvironmentObject var minuteur: MinuteurPhase
    @EnvironmentObject var roadmap: GestionnaireRoadmap

    var body: some View {
        GroupBox("Statistiques") {
            VStack(spacing: 8) {
                LabeledContent {
                    Text(MinuteurPhase.formater(minuteur.tempsConcentre))
                        .monospacedDigit()
                } label: {
                    Label("Temps concentré", systemImage: "brain.head.profile")
                }
                LabeledContent {
                    // Total de la session, puis part de la section courante.
                    Text("\(minuteur.nombreDeconcentrations) (dont \(roadmap.statistiquesCourantes.deconcentrations) dans cette section)")
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                } label: {
                    Label("Déconcentrations", systemImage: "exclamationmark.triangle")
                }
                LabeledContent {
                    Text("\(roadmap.nombreSectionsTerminees) / \(roadmap.nombreSections)")
                        .monospacedDigit()
                } label: {
                    Label("Sections terminées", systemImage: "checkmark.circle")
                }
            }
            .padding(.vertical, 4)
        }
    }
}
