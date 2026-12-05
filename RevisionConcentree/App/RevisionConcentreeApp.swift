import SwiftUI

/// Point d'entrée de l'application.
@main
struct RevisionConcentreeApp: App {
    /// Chef d'orchestre : il crée et relie tous les autres objets.
    @StateObject private var coordinateur = CoordinateurRevision()

    var body: some Scene {
        WindowGroup("Révision Concentrée") {
            ContentView()
                .environmentObject(coordinateur)
                .environmentObject(coordinateur.camera)
                .environmentObject(coordinateur.detecteur)
                .environmentObject(coordinateur.roadmap)
                .environmentObject(coordinateur.minuteur)
                .environmentObject(coordinateur.notes)
                .environmentObject(coordinateur.document)
                .environmentObject(coordinateur.alertes)
                .frame(minWidth: 1100, minHeight: 700)
        }
        .defaultSize(width: 1400, height: 880)
        .commands {
            // Remplace « Nouveau » par l'import d'une roadmap.
            CommandGroup(replacing: .newItem) {
                Button("Importer une roadmap…") {
                    coordinateur.importerRoadmap()
                }
                .keyboardShortcut("o")
            }

            // Menu de contrôle de la session.
            CommandMenu("Session") {
                Button("Démarrer / Pause") {
                    coordinateur.basculerDemarrerPause()
                }
                .keyboardShortcut(.return, modifiers: .command)
                Button("Section suivante") {
                    coordinateur.sectionSuivante()
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                Button("Réinitialiser") {
                    coordinateur.reinitialiser()
                }
            }

            // Export de la fiche de révision, après « Enregistrer ».
            CommandGroup(after: .saveItem) {
                Button("Exporter la fiche en Markdown…") {
                    coordinateur.notes.exporterFiche(format: .markdown)
                }
                .keyboardShortcut("e")
                Button("Exporter la fiche en PDF…") {
                    coordinateur.notes.exporterFiche(format: .pdf)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
    }
}
