import SwiftUI

/// Superposition plein écran affichée pendant une pause automatique.
struct SuperpositionPauseView: View {
    /// Raison de la déconcentration, si connue.
    let raison: RaisonDeconcentration?

    @EnvironmentObject var minuteur: MinuteurPhase

    var body: some View {
        ZStack {
            // Voile sombre qui bloque volontairement les clics en dessous.
            Color.black.opacity(0.6)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()

            // Carte centrale.
            VStack(spacing: 16) {
                Image(systemName: "eye.trianglebadge.exclamationmark")
                    .font(.system(size: 64))
                    .foregroundStyle(.orange)
                Text("Veuillez vous reconcentrer")
                    .font(.largeTitle.bold())
                if let raison {
                    Text(raison.message)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                Text("Le minuteur reprendra automatiquement après \(Int(Constantes.delaiReprise)) secondes de concentration.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Mettre en pause manuellement") {
                    minuteur.mettreEnPause()
                }
                .buttonStyle(.bordered)
            }
            .padding(40)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .accessibilityElement(children: .combine)
        }
    }
}
