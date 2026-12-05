import SwiftUI

/// Écran récapitulatif affiché en fin de roadmap (présenté en sheet).
struct RecapitulatifView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var gestionnaireRoadmap: GestionnaireRoadmap
    @EnvironmentObject var minuteur: MinuteurPhase
    @EnvironmentObject var notes: GestionnaireNotes

    /// Sections de la roadmap, triées par ordre.
    private var sections: [SectionRoadmap] {
        (gestionnaireRoadmap.roadmap?.sections ?? []).sorted { $0.ordre < $1.ordre }
    }

    /// Nombre de précis rédigés.
    private var nombrePrecisRediges: Int {
        sections.filter { notes.precisRedige(ordre: $0.ordre) }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    entete
                    tuiles
                    tableauSections
                    precisRediges
                }
                .padding(24)
            }
            Divider()
            boutons
                .padding(16)
        }
        .frame(minWidth: 640, minHeight: 520)
    }

    // MARK: - Parties

    /// Titre et matière.
    private var entete: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Roadmap terminée 🎉")
                .font(.largeTitle.bold())
            Text(gestionnaireRoadmap.roadmap?.matiere ?? "")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    /// Quatre tuiles de statistiques.
    private var tuiles: some View {
        HStack(spacing: 12) {
            tuile("Temps total", MinuteurPhase.formater(gestionnaireRoadmap.tempsTotalSession), "clock")
            tuile("Temps concentré", MinuteurPhase.formater(minuteur.tempsConcentre), "brain.head.profile")
            tuile("Déconcentrations", "\(minuteur.nombreDeconcentrations)", "exclamationmark.triangle")
            tuile("Précis rédigés", "\(nombrePrecisRediges)/\(sections.count)", "pencil.and.outline")
        }
    }

    private func tuile(_ titre: String, _ valeur: String, _ icone: String) -> some View {
        GroupBox {
            VStack(spacing: 6) {
                Image(systemName: icone)
                    .foregroundStyle(.secondary)
                Text(valeur)
                    .font(.title2.bold())
                    .monospacedDigit()
                Text(titre)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    /// Détail par section.
    private var tableauSections: some View {
        GroupBox("Détail par section") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("N°")
                    Text("Titre")
                    Text("Concentré")
                    Text("Décon.")
                    Text("Précis")
                    Text("Mots")
                }
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                Divider()
                ForEach(sections) { section in
                    let stats = gestionnaireRoadmap.statistiques[section.ordre] ?? StatistiquesSection()
                    let redige = notes.precisRedige(ordre: section.ordre)
                    GridRow {
                        Text("\(section.ordre)").monospacedDigit()
                        Text(section.titre).lineLimit(1)
                        Text(MinuteurPhase.formater(stats.tempsConcentre)).monospacedDigit()
                        Text("\(stats.deconcentrations)").monospacedDigit()
                        if redige {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Text("–").foregroundStyle(.secondary)
                        }
                        Text("\(GestionnaireNotes.nombreMots(notes.precis(pour: section.ordre)))")
                            .monospacedDigit()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    /// Liste dépliable des précis rédigés.
    private var precisRediges: some View {
        GroupBox("Précis rédigés") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(sections) { section in
                    DisclosureGroup("\(section.ordre). \(section.titre)") {
                        let texte = notes.precis(pour: section.ordre)
                        Text(notes.precisRedige(ordre: section.ordre) ? texte : "Précis non rédigé.")
                            .textSelection(.enabled)
                            .foregroundStyle(notes.precisRedige(ordre: section.ordre) ? .primary : .secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    /// Boutons d'export et de fermeture.
    private var boutons: some View {
        HStack {
            Button("Exporter la fiche (.md)") {
                notes.exporterFiche(format: .markdown)
            }
            Button("Exporter la fiche (PDF)") {
                notes.exporterFiche(format: .pdf)
            }
            Spacer()
            Button("Recommencer") {
                coordinateur.reinitialiser()
            }
            Button("Fermer") {
                coordinateur.fermerRecapitulatif()
            }
            .keyboardShortcut(.defaultAction)
        }
    }
}
