import SwiftUI

/// Volet droit « Révision » : liste des sections (repliable), document de la
/// section en haut et zone Notes / Précis en bas.
struct VoletRevisionView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var roadmap: GestionnaireRoadmap
    @EnvironmentObject var notes: GestionnaireNotes
    @EnvironmentObject var document: GestionnaireDocument

    /// Affichage de la liste des sections (mémorisé entre les lancements).
    @AppStorage("listeSectionsVisible") private var listeSectionsVisible = true

    /// Le bandeau des avertissements a été masqué par l'utilisateur.
    @State private var avertissementsMasques = false

    /// Vrai quand un fichier est glissé au-dessus du volet.
    @State private var survolDepot = false

    var body: some View {
        VStack(spacing: 0) {
            barre
            Divider()
            if !roadmap.avertissements.isEmpty && !avertissementsMasques {
                bandeauAvertissements
                Divider()
            }
            HStack(spacing: 0) {
                if listeSectionsVisible {
                    ListeSectionsView()
                        .frame(width: 230)
                        .transition(.move(edge: .leading))
                    Divider()
                }
                VSplitView {
                    VisionneuseDocumentView()
                        .frame(minHeight: 220, idealHeight: 420)
                    EditeurNotesView()
                        .frame(minHeight: 180)
                }
            }
        }
        // Un nouvel import réaffiche les éventuels avertissements.
        .onChange(of: roadmap.avertissements) { _, _ in
            avertissementsMasques = false
        }
        // Glisser-déposer : un .json est importé comme roadmap, le reste est ouvert comme document.
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            if url.pathExtension.lowercased() == "json" {
                return coordinateur.importerRoadmap(url: url)
            }
            return document.ouvrir(url: url)
        } isTargeted: { survol in
            survolDepot = survol
        }
        .overlay {
            if survolDepot {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.accentColor.opacity(0.1))
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    Text("Déposez une roadmap (.json) ou un document")
                        .font(.title3.bold())
                        .foregroundStyle(Color.accentColor)
                }
                .padding(8)
                .allowsHitTesting(false)
            }
        }
        // Erreurs des notes (sauvegarde, export).
        .alert("Erreur", isPresented: Binding(
            get: { notes.erreur != nil },
            set: { if !$0 { notes.erreur = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notes.erreur ?? "")
        }
    }

    // MARK: - Barre du haut

    private var barre: some View {
        HStack(spacing: 8) {
            // Afficher / masquer la liste des sections.
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    listeSectionsVisible.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
            }
            .help(listeSectionsVisible ? "Masquer la liste des sections" : "Afficher la liste des sections")

            // Nom du document et pages affichées.
            Image(systemName: iconeDocument)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                Text(document.nomDocument)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let pages = document.libellePagesAffichees {
                    Text(pages)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Heure de la dernière sauvegarde des notes.
            if let date = notes.derniereSauvegarde {
                Text("Enregistré à \(date.formatted(.dateTime.hour().minute().second()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                coordinateur.importerRoadmap()
            } label: {
                Label("Importer une roadmap…", systemImage: "square.and.arrow.down")
            }

            Menu {
                Button("Fiche de révision (.md)") { notes.exporterFiche(format: .markdown) }
                Button("Fiche de révision (PDF)") { notes.exporterFiche(format: .pdf) }
            } label: {
                Label("Exporter la fiche", systemImage: "square.and.arrow.up")
            }
            .fixedSize()
            .disabled(roadmap.roadmap == nil)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.bar)
        // Erreurs du document (accès, format, pages hors limites).
        .alert("Document", isPresented: Binding(
            get: { document.erreur != nil },
            set: { if !$0 { document.erreur = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(document.erreur ?? "")
        }
    }

    // MARK: - Avertissements

    /// Bandeau jaune listant les avertissements non bloquants de l'import.
    private var bandeauAvertissements: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(roadmap.avertissements.enumerated()), id: \.offset) { _, message in
                    Text("• \(message)")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button("Masquer") {
                withAnimation { avertissementsMasques = true }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.yellow.opacity(0.2))
    }

    /// Icône correspondant au type du document ouvert.
    private var iconeDocument: String {
        switch document.typeDocument {
        case .pdf: return "doc.richtext"
        case .image: return "photo"
        case .texte: return "doc.text"
        case nil: return "doc"
        }
    }
}
