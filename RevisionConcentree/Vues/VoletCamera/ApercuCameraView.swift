import SwiftUI
import AVFoundation
import AppKit

/// Vue AppKit portant la couche d'aperçu de la caméra.
final class VueApercuCamera: NSView {

    /// Couche qui affiche le flux de la caméra.
    private let couchePreview: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        couchePreview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        // La vue est adossée à une couche Core Animation.
        wantsLayer = true
        couchePreview.videoGravity = .resizeAspectFill
        layer?.addSublayer(couchePreview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) non utilisé")
    }

    override func layout() {
        super.layout()
        // Ajuste la couche à la taille de la vue, sans animation implicite.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        couchePreview.frame = bounds
        CATransaction.commit()
        appliquerMiroir()
    }

    /// Affiche l'image en miroir, comme un vrai miroir (la connexion n'existe qu'une fois la session configurée).
    func appliquerMiroir() {
        guard let connexion = couchePreview.connection, connexion.isVideoMirroringSupported else { return }
        if connexion.automaticallyAdjustsVideoMirroring {
            connexion.automaticallyAdjustsVideoMirroring = false
        }
        if !connexion.isVideoMirrored {
            connexion.isVideoMirrored = true
        }
    }
}

/// Aperçu en direct de la caméra, utilisable dans SwiftUI.
struct ApercuCameraView: NSViewRepresentable {
    /// Session de capture à afficher.
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        VueApercuCamera(session: session)
    }

    func updateNSView(_ vue: NSView, context: Context) {
        // Réapplique le miroir : la connexion peut apparaître après la création de la vue.
        (vue as? VueApercuCamera)?.appliquerMiroir()
    }
}
