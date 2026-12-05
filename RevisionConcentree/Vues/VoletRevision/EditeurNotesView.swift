import SwiftUI

/// Zone Notes / Précis de la section courante, sauvegardée automatiquement
/// par `GestionnaireNotes`.
///
/// L'onglet suit la phase : il passe tout seul sur « Précis » au début de la
/// phase PRÉCIS et revient sur « Notes » en RÉVISION. L'utilisateur peut
/// toujours changer d'onglet à la main.
struct EditeurNotesView: View {
    @EnvironmentObject var roadmap: GestionnaireRoadmap
    @EnvironmentObject var notes: GestionnaireNotes

    /// Onglets de la zone de saisie.
    private enum Onglet: Hashable {
        case notes, precis
    }

    @State private var ongletSelectionne: Onglet = .notes

    var body: some View {
        Group {
            if let section = roadmap.sectionCourante {
                contenu(section: section)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Importez une roadmap pour prendre des notes et rédiger vos précis section par section.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // Bascule automatique de l'onglet selon la phase.
        .onAppear {
            if roadmap.phase == .precis { ongletSelectionne = .precis }
        }
        .onChange(of: roadmap.phase) { _, phase in
            switch phase {
            case .precis: ongletSelectionne = .precis
            case .revision: ongletSelectionne = .notes
            case .pause: break
            }
        }
        // Bouton invisible portant le raccourci Cmd+S.
        .background(
            Button("Enregistrer") { notes.sauvegarderMaintenant() }
                .keyboardShortcut("s")
                .opacity(0)
                .accessibilityHidden(true)
        )
    }

    // MARK: - Contenu

    private func contenu(section: SectionRoadmap) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("", selection: $ongletSelectionne) {
                    Text("Notes").tag(Onglet.notes)
                    Text("Précis").tag(Onglet.precis)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()

                Spacer()

                // Compteur de mots de l'onglet affiché.
                let mots = GestionnaireNotes.nombreMots(texteAffiche(section: section))
                Text("\(mots) mot\(mots > 1 ? "s" : "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            switch ongletSelectionne {
            case .notes:
                editeur(texte: notes.liaisonNotes(ordre: section.ordre))
                    .id(section.ordre)
            case .precis:
                ongletPrecis(section: section)
            }
        }
        .padding(10)
    }

    /// Onglet Précis : consigne et objectifs, puis éditeur.
    private func ongletPrecis(section: SectionRoadmap) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // En-tête violet : consigne et objectifs de la section.
            VStack(alignment: .leading, spacing: 4) {
                Label(section.consignePrecis, systemImage: "pencil.and.outline")
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(Array(section.objectifs.enumerated()), id: \.offset) { _, objectif in
                    Text("• \(objectif)")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(Color.purple.opacity(0.12))
            .foregroundStyle(Color.purple)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            if roadmap.phase == .revision {
                Text("Le précis se rédige de mémoire pendant la phase PRÉCIS.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            editeur(texte: notes.liaisonPrecis(ordre: section.ordre))
                .id(section.ordre)
        }
    }

    /// Éditeur de texte commun aux deux onglets.
    private func editeur(texte: Binding<String>) -> some View {
        TextEditor(text: texte)
            .font(.system(.body, design: .default))
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    /// Texte de l'onglet affiché (pour le compteur de mots).
    private func texteAffiche(section: SectionRoadmap) -> String {
        switch ongletSelectionne {
        case .notes: return notes.notes(pour: section.ordre)
        case .precis: return notes.precis(pour: section.ordre)
        }
    }
}
