import SwiftUI

/// Affichée à la place de l'aperçu quand l'accès à la caméra est refusé ou restreint.
struct CameraIndisponibleView: View {
    @EnvironmentObject var cameraManager: CameraManager

    var body: some View {
        ZStack {
            // Fond gris qui remplit le cercle.
            Color.gray.opacity(0.25)
            VStack(spacing: 6) {
                Image(systemName: "video.slash")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                Text("Accès à la caméra refusé")
                    .font(.caption.bold())
                    .multilineTextAlignment(.center)
                Text("Autorisez l'accès dans Réglages Système > Confidentialité et sécurité > Caméra. La roadmap fonctionne sans surveillance de la concentration.")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Ouvrir les Réglages") {
                    cameraManager.ouvrirReglagesConfidentialite()
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 28)
        }
    }
}
