import SwiftUI

/// Liste des sections de la roadmap (barre latérale du volet Révision).
///
/// La section courante est mise en avant (fond et barre de la couleur de la
/// phase). Un clic sur une autre section propose d'y aller directement.
struct ListeSectionsView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var roadmap: GestionnaireRoadmap

    /// Index de la section demandée par un clic, en attente de confirmation.
    @State private var indexDemande: Int?

    var body: some View {
        if let plan = roadmap.roadmap {
            VStack(spacing: 0) {
                entete(matiere: plan.matiere)
                Divider()
                List {
                    ForEach(Array(plan.sections.enumerated()), id: \.element.id) { index, section in
                        ligne(section: section, index: index)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                // Clic sur la section courante : rien à faire.
                                if index != roadmap.indexSection || roadmap.estTerminee {
                                    indexDemande = index
                                }
                            }
                            .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
                            .listRowBackground(fondLigne(index: index))
                    }
                }
                .listStyle(.sidebar)
            }
            .confirmationDialog(titreConfirmation,
                                isPresented: Binding(
                                    get: { indexDemande != nil },
                                    set: { if !$0 { indexDemande = nil } }),
                                presenting: indexDemande) { index in
                Button("Aller à la section") {
                    coordinateur.allerASection(index: index)
                    indexDemande = nil
                }
                Button("Annuler", role: .cancel) {
                    indexDemande = nil
                }
            } message: { _ in
                Text("La phase en cours sera interrompue.")
            }
        } else {
            VStack {
                Spacer()
                Text("Importez une roadmap pour voir les sections")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Éléments

    /// En-tête : matière et nombre de sections terminées.
    private func entete(matiere: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(matiere)
                .font(.headline)
                .lineLimit(2)
            Text("\(roadmap.nombreSectionsTerminees)/\(roadmap.nombreSections) terminées")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    /// Ligne d'une section : icône d'état, titre, durées, difficulté et pages.
    private func ligne(section: SectionRoadmap, index: Int) -> some View {
        let courante = estCourante(index)
        return HStack(alignment: .top, spacing: 8) {
            // Barre verticale colorée à gauche pour la section courante.
            RoundedRectangle(cornerRadius: 1.5)
                .fill(courante ? roadmap.phase.couleur : Color.clear)
                .frame(width: 3)

            iconeEtat(section: section, courante: courante)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(section.ordre). \(section.titre)")
                    .fontWeight(courante ? .bold : .regular)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text("R \(section.dureeRevisionMin) min · P \(section.dureePrecisMin) min")
                    // Pastille de difficulté.
                    Circle()
                        .fill(section.difficulte.couleur)
                        .frame(width: 7, height: 7)
                        .help(section.difficulte.libelle)
                    Text(section.libellePages)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    /// Icône d'état : terminée, en cours (couleur de la phase) ou à venir.
    @ViewBuilder
    private func iconeEtat(section: SectionRoadmap, courante: Bool) -> some View {
        if roadmap.statistiques[section.ordre]?.terminee == true {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if courante {
            Image(systemName: "circle.inset.filled")
                .foregroundStyle(roadmap.phase.couleur)
        } else {
            Image(systemName: "circle")
                .foregroundStyle(.gray)
        }
    }

    /// Fond de la ligne : couleur de la phase à 15 % pour la section courante.
    private func fondLigne(index: Int) -> some View {
        estCourante(index) ? roadmap.phase.couleur.opacity(0.15) : Color.clear
    }

    private func estCourante(_ index: Int) -> Bool {
        index == roadmap.indexSection && !roadmap.estTerminee
    }

    private var titreConfirmation: String {
        guard let index = indexDemande else { return "" }
        return "Aller à la section \(index + 1) ?"
    }
}
