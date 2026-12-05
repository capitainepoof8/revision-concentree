import SwiftUI

/// Écran d'accueil affiché tant qu'aucune roadmap n'est chargée.
struct EcranAccueilView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision

    /// Extrait JSON montré dans « Format attendu ».
    private let exempleJSON = """
    {
      "matiere": "Comptabilité générale",
      "duree_totale_min": 146,
      "pause_entre_sections_min": 5,
      "sections": [
        {
          "ordre": 1,
          "titre": "Les principes comptables",
          "document": "cours_compta.pdf",
          "pages": [1, 12],
          "difficulte": "facile",
          "duree_revision_min": 15,
          "duree_precis_min": 5,
          "objectifs": [
            "Définir l'objet de la comptabilité",
            "Citer les principes fondamentaux"
          ],
          "consigne_precis": "Résumez de mémoire les principes comptables."
        }
      ]
    }
    """

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "map")
                    .font(.system(size: 64))
                    .foregroundStyle(.secondary)
                Text("Bienvenue dans Révision Concentrée")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("Importez une roadmap : un plan de révision découpé en sections. Chaque section enchaîne une phase de Révision (lecture des bonnes pages du document), une phase de Précis (résumé de mémoire, document masqué) puis une Pause. La caméra surveille votre concentration et met le minuteur en pause si vous vous déconcentrez ; tout est traité en local sur votre Mac.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)

                Button {
                    coordinateur.importerRoadmap()
                } label: {
                    Label("Importer une roadmap (.json)…", systemImage: "square.and.arrow.down")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                // Zone indicative de glisser-déposer.
                Text("ou glissez votre roadmap.json ici")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 420)
                    .padding(24)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                            .foregroundStyle(.secondary.opacity(0.5))
                    )

                DisclosureGroup("Format attendu") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(exempleJSON)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color(nsColor: .textBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text("Un exemple complet se trouve dans Exemples/roadmap_exemple.json")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 6)
                }
                .frame(maxWidth: 520)
            }
            .padding(32)
            .frame(maxWidth: .infinity)
        }
    }
}
