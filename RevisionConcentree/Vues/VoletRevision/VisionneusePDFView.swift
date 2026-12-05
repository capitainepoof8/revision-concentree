import SwiftUI
import PDFKit

/// Affiche un document PDF avec PDFKit et obéit aux demandes de navigation.
struct VisionneusePDFView: NSViewRepresentable {
    /// Document à afficher.
    let document: PDFDocument
    /// Dernière demande de navigation (le jeton distingue deux demandes vers la même page).
    let demandeNavigation: DemandeNavigationPage?

    /// Mémorise le dernier jeton traité pour ne réagir qu'aux nouvelles demandes.
    final class Coordinator {
        var dernierJeton: UUID?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PDFView {
        let vue = PDFView()
        // Réglages d'affichage : défilement continu, mise à l'échelle automatique.
        vue.autoScales = true
        vue.displayMode = .singlePageContinuous
        vue.displaysPageBreaks = true
        vue.backgroundColor = .windowBackgroundColor
        vue.document = document
        appliquerNavigation(sur: vue, coordinateur: context.coordinator)
        return vue
    }

    func updateNSView(_ vue: PDFView, context: Context) {
        // On ne remplace le document que s'il a réellement changé.
        if vue.document !== document {
            vue.document = document
            // Nouveau document : la navigation demandée doit être réappliquée.
            context.coordinator.dernierJeton = nil
        }
        appliquerNavigation(sur: vue, coordinateur: context.coordinator)
    }

    /// Va à la page demandée si la demande est nouvelle.
    private func appliquerNavigation(sur vue: PDFView, coordinateur: Coordinator) {
        guard let demande = demandeNavigation, demande.jeton != coordinateur.dernierJeton else { return }
        coordinateur.dernierJeton = demande.jeton
        let page = demande.page
        // Laisse à PDFView le temps de se mettre en page avant de naviguer.
        DispatchQueue.main.async { [weak vue] in
            guard let vue, let pdf = vue.document, pdf.pageCount > 0 else { return }
            let index = min(max(0, page), pdf.pageCount - 1)
            if let cible = pdf.page(at: index) {
                vue.go(to: cible)
            }
        }
    }
}
