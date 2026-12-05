import SwiftUI

/// Volet gauche : caméra dans un cercle coloré, minuteur de la phase, contrôles et options.
struct VoletCameraView: View {
    @EnvironmentObject var cameraManager: CameraManager
    @EnvironmentObject var detecteur: DetecteurConcentration
    @EnvironmentObject var minuteur: MinuteurPhase
    @EnvironmentObject var roadmap: GestionnaireRoadmap
    @EnvironmentObject var alertes: GestionnaireAlertes

    /// Sert à faire clignoter la pastille « REC ».
    @State private var clignotement = false

    /// Pendant la pause de la roadmap, la détection est en veille.
    private var detectionEnVeille: Bool {
        roadmap.phase == .pause && !roadmap.estTerminee
    }

    /// Couleur de la bordure : grise en pause de roadmap, rouge en pause automatique,
    /// sinon couleur de l'état de concentration.
    private var couleurBordure: Color {
        if detectionEnVeille { return .gray }
        return minuteur.etat == .pauseAutomatique ? .red : detecteur.etat.couleur
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 18) {
                apercuCamera
                libelleEtat
                sectionTimer
                ControlesSessionView()
                sectionEnregistrement
                sectionOptions
                StatistiquesSessionView()
            }
            .padding()
        }
    }

    // MARK: - Aperçu

    /// Cercle de 220 pt contenant l'aperçu, ou un état de remplacement.
    private var apercuCamera: some View {
        Group {
            switch cameraManager.autorisation {
            case .autorisee:
                ApercuCameraView(session: cameraManager.session)
            case .refusee, .restreinte:
                CameraIndisponibleView()
            case .nonDeterminee:
                ProgressView()
            }
        }
        .frame(width: 220, height: 220)
        .clipShape(Circle())
        // Bordure colorée selon la concentration.
        .overlay(Circle().strokeBorder(couleurBordure, lineWidth: 8))
        .shadow(color: couleurBordure.opacity(0.5), radius: 8)
        .animation(.easeInOut, value: couleurBordure)
    }

    /// Pastille, libellé d'état, raison éventuelle et erreur de caméra.
    private var libelleEtat: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(couleurBordure)
                    .frame(width: 10, height: 10)
                Text(detectionEnVeille ? "Détection en veille (pause)" : detecteur.etat.libelle)
                    .font(.headline)
            }
            if !detectionEnVeille, let raison = detecteur.raison {
                Text(raison.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let erreur = cameraManager.messageErreur {
                Text(erreur)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Timer

    /// Temps restant de la phase, durée de la phase et progression.
    private var sectionTimer: some View {
        VStack(spacing: 10) {
            Text(minuteur.tempsRestantFormate)
                .font(.system(size: 52, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(roadmap.phase.couleur)
            Text("sur \(minuteur.dureePhaseFormatee)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ProgressView(value: minuteur.progressionPhase)
                .progressViewStyle(.linear)
                .tint(roadmap.phase.couleur)
            if minuteur.etat == .termine && roadmap.estTerminee {
                Text("Roadmap terminée, bravo !")
                    .font(.headline)
                    .foregroundStyle(.green)
            }
        }
    }

    // MARK: - Enregistrement

    private var sectionEnregistrement: some View {
        GroupBox("Enregistrement") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enregistrer la session", isOn: $cameraManager.enregistrerSession)
                HStack {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                    Text(cameraManager.dossierEnregistrement?.lastPathComponent ?? "Aucun dossier choisi")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Choisir…") {
                        cameraManager.choisirDossierEnregistrement()
                    }
                }
                if cameraManager.enregistrementEnCours {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(.red)
                            .frame(width: 10, height: 10)
                            .opacity(clignotement ? 0.2 : 1)
                        Text("REC")
                            .font(.caption.bold())
                            .foregroundStyle(.red)
                    }
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                            clignotement = true
                        }
                    }
                    .onDisappear { clignotement = false }
                }
                Text("La vidéo (.mov) est enregistrée pendant que le minuteur tourne.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    // MARK: - Options

    private var sectionOptions: some View {
        GroupBox("Options") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Bips des 10 dernières secondes", isOn: $alertes.bipsActifs)
                Toggle("Notifications", isOn: $alertes.notificationsActives)
                Toggle("Son de déconcentration", isOn: $alertes.sonDeconcentrationActif)
                Toggle("Détecter la tête baissée", isOn: $detecteur.detectionTeteBaisseeActive)
                if !detecteur.telephoneDetectable {
                    Text("Modèle de détection de téléphone absent : voir README.md")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }
}
