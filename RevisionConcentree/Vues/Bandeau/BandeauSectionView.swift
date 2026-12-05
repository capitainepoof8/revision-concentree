import SwiftUI

/// Bandeau supérieur : matière, section, phase en cours, temps et progression globale.
struct BandeauSectionView: View {
    @EnvironmentObject var coordinateur: CoordinateurRevision
    @EnvironmentObject var gestionnaireRoadmap: GestionnaireRoadmap
    @EnvironmentObject var minuteur: MinuteurPhase

    var body: some View {
        // Pendant les dernières secondes, le fond alterne toutes les demi-secondes.
        Group {
            if coordinateur.bandeauClignote || minuteur.compteAReboursVisible {
                TimelineView(.periodic(from: .now, by: 0.5)) { contexte in
                    let alterne = Int(contexte.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                    contenu.background(alterne ? AnyShapeStyle(Color.orange.opacity(0.45))
                                               : AnyShapeStyle(.bar))
                }
            } else {
                contenu.background(.bar)
            }
        }
        .frame(height: 72)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Contenu du bandeau (sans le fond).
    private var contenu: some View {
        VStack(spacing: 4) {
            if let roadmap = gestionnaireRoadmap.roadmap {
                HStack(alignment: .center) {
                    // À gauche : matière et section.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(roadmap.matiere)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(titreSection)
                            .font(.headline)
                            .lineLimit(1)
                    }
                    Spacer()
                    // Au centre : badges de phase.
                    badgesPhase
                    Spacer()
                    // À droite : temps accordé et restant.
                    HStack(spacing: 16) {
                        blocTemps(titre: "Temps accordé", valeur: minuteur.dureePhaseFormatee)
                        blocTemps(titre: "Restant", valeur: minuteur.tempsRestantFormate)
                    }
                }
                // Progression globale.
                HStack(spacing: 8) {
                    ProgressView(value: progression)
                        .progressViewStyle(.linear)
                    Text("Progression : \(Int((progression * 100).rounded())) %")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } else {
                HStack {
                    Text("Aucune roadmap chargée")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Importer une roadmap…") {
                        coordinateur.importerRoadmap()
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// « Section 2/6 : Les principes comptables ».
    private var titreSection: String {
        let titre = gestionnaireRoadmap.sectionCourante?.titre ?? ""
        let numero = min(gestionnaireRoadmap.numeroSection, max(1, gestionnaireRoadmap.nombreSections))
        return "Section \(numero)/\(gestionnaireRoadmap.nombreSections) : \(titre)"
    }

    /// Progression globale de 0 à 1.
    private var progression: Double {
        gestionnaireRoadmap.progressionGlobale(tempsEcoulePhase: minuteur.dureePhase - minuteur.tempsRestant)
    }

    /// Badge de la phase courante, et badge « TERMINÉE » en fin de roadmap.
    private var badgesPhase: some View {
        HStack(spacing: 8) {
            if !gestionnaireRoadmap.estTerminee {
                let phase = gestionnaireRoadmap.phase
                Label(phase.libelle, systemImage: phase.icone)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(phase.couleur))
            } else {
                Text("TERMINÉE")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.gray))
            }
        }
    }

    /// Petit bloc « titre au-dessus, valeur en gras ».
    private func blocTemps(titre: String, valeur: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(titre)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(valeur)
                .font(.title3.bold())
                .monospacedDigit()
        }
    }
}
