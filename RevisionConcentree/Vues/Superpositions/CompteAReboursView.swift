import SwiftUI

/// Grand compte à rebours central affiché pendant les dernières secondes d'une phase.
struct CompteAReboursView: View {
    /// Nombre de secondes restantes.
    let secondes: Int

    var body: some View {
        ZStack {
            // Disque orange semi-transparent.
            Circle()
                .fill(Color.orange.opacity(0.35))
                .frame(width: 260, height: 260)
            // Le nombre ; .id force une nouvelle vue (et la transition) à chaque seconde.
            Text("\(secondes)")
                .font(.system(size: 180, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 6, x: 0, y: 2)
                .id(secondes)
                .transition(.scale.combined(with: .opacity))
        }
        .animation(.easeOut(duration: 0.3), value: secondes)
        // Ne bloque aucun clic sur ce qui se trouve dessous.
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Encore \(secondes) secondes")
    }
}
