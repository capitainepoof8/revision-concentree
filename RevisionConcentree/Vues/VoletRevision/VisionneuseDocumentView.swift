import SwiftUI

/// Affiche le document de la section courante (PDF, image, texte), avec flou
/// pendant le précis, barre de pages et états d'erreur / vide.
struct VisionneuseDocumentView: View {
    @EnvironmentObject var document: GestionnaireDocument
    @EnvironmentObject var roadmap: GestionnaireRoadmap
    @EnvironmentObject var coordinateur: CoordinateurRevision

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                contenu
                    // Pendant le précis : document flouté et non interactif.
                    .blur(radius: coordinateur.flouDocumentActif ? Constantes.rayonFlouPrecis : 0)
                    .allowsHitTesting(!coordinateur.flouDocumentActif)
                if coordinateur.flouDocumentActif {
                    superpositionPrecis
                        .transition(.opacity)
                }
            }
            .clipped()
            .animation(.easeInOut(duration: 0.4), value: coordinateur.flouDocumentActif)

            if document.typeDocument == .pdf, let libelle = document.libellePagesAffichees {
                barrePages(libelle)
            }
        }
    }

    // MARK: - Contenu

    @ViewBuilder
    private var contenu: some View {
        if let nom = document.documentIntrouvable {
            documentIntrouvable(nom)
        } else {
            switch document.typeDocument {
            case .pdf where document.documentPDF != nil:
                if let pdf = document.documentPDF {
                    VisionneusePDFView(document: pdf, demandeNavigation: document.demandeNavigation)
                }
            case .image where document.image != nil:
                if let image = document.image {
                    // Image défilante dans les deux directions.
                    ScrollView([.horizontal, .vertical]) {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding()
                    }
                }
            case .texte:
                ScrollView {
                    Text(document.contenuTexte ?? "")
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
            default:
                etatVide
            }
        }
    }

    // MARK: - États

    /// Rien d'affiché : pas de roadmap, ou section sans document.
    private var etatVide: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(roadmap.roadmap == nil
                 ? "Importez une roadmap pour commencer"
                 : "Aucun document pour cette section")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Le fichier de la section est introuvable ou illisible.
    private func documentIntrouvable(_ nom: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.questionmark")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text("Document introuvable : \(nom)")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("Placez ce fichier dans le dossier du roadmap.json ou autorisez l'accès à ce dossier.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                if let dossier = roadmap.dossierRoadmap {
                    Button("Autoriser le dossier…") {
                        document.demanderAccesDossier(dossier)
                        // Réessaie d'ouvrir le document de la section courante.
                        coordinateur.allerASection(index: roadmap.indexSection)
                    }
                }
                Button("Choisir le fichier…") {
                    document.ouvrirAvecPanneau()
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Message affiché par-dessus le document flouté pendant le précis.
    private var superpositionPrecis: some View {
        VStack(spacing: 8) {
            Image(systemName: "eye.slash")
                .font(.system(size: 32))
            Text("Document masqué pendant le précis")
                .font(.headline)
            Text("Rédigez de mémoire dans l'onglet Précis ci-dessous.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let consigne = roadmap.sectionCourante?.consignePrecis, !consigne.isEmpty {
                Text(consigne)
                    .italic()
                    .multilineTextAlignment(.center)
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: 380)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }

    /// Barre fine : pages affichées et choix « section uniquement ».
    private func barrePages(_ libelle: String) -> some View {
        HStack {
            Text(libelle)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("Pages de la section uniquement", isOn: $document.afficherUniquementPagesSection)
                .toggleStyle(.checkbox)
                .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.bar)
    }
}
