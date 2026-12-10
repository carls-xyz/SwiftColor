import AppKit
import SwiftUI

/// Une seule fenêtre : la fermer quitte l'app, sinon elle resterait ouverte sans moyen de rouvrir la fenêtre.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct SwiftColorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = Store()

    var body: some Scene {
        WindowGroup("SwiftColor") {
            ContentView()
                .environment(store)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowResizability(.contentMinSize)
        .commands { PaletteCommands(store: store) }
    }
}

/// Menu « Palette » et raccourcis du générateur.
struct PaletteCommands: Commands {
    let store: Store

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Importer une palette…") { store.openImportPanel() }
                .keyboardShortcut("o")
        }
        // ⌘Z / ⇧⌘Z annulent les changements de palette (le générateur garde 100 étapes).
        CommandGroup(replacing: .undoRedo) {
            Button("Annuler") { store.undo() }
                .keyboardShortcut("z")
                .disabled(!store.canUndo)
            Button("Rétablir") { store.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!store.canRedo)
        }
        CommandMenu("Palette") {
            Button("Générer") { store.tool = .generator; store.generate() }
                .keyboardShortcut("g")
            Button("Ajouter une couleur") { store.tool = .generator; store.insert(at: store.generator.count) }
                .keyboardShortcut("n")
                .disabled(store.generator.count >= Store.maxColors)
            Divider()
            Button("Ajuster la palette…") { store.tool = .generator; store.showAdjust = true }
                .keyboardShortcut("j")
            Button("Enregistrer dans la bibliothèque…") { store.showSave = true }
                .keyboardShortcut("s")
            Button("Exporter…") { store.exportGenerator() }
                .keyboardShortcut("e")
        }
        CommandMenu("Outils") {
            // ⌘1 à ⌘9 pour les neuf premières pages ; les suivantes n'ont pas de raccourci.
            ForEach(Array(Tool.allCases.enumerated()), id: \.element) { i, t in
                if i < 9 {
                    Button(t.rawValue) { store.tool = t }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                } else {
                    Button(t.rawValue) { store.tool = t }
                }
            }
        }
    }
}
