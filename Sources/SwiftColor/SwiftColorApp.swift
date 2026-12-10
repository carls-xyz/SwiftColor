import AppKit
import SwiftUI

/// Avec l'icône dans la barre de menus, fermer la fenêtre laisse l'app ouverte (pipette, historique) ;
/// sans l'icône, fermer la fenêtre quitte l'app, puisqu'il ne resterait rien pour la rouvrir.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        GlobalHotKey.shared.setEnabled(UserDefaults.standard.bool(forKey: Prefs.globalHotKey))
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: Prefs.menuBarVisible)
    }
}

@main
struct SwiftColorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = Store.shared
    @AppStorage(Prefs.menuBarVisible) private var menuBarVisible = true

    init() { Prefs.registerDefaults() }

    var body: some Scene {
        // Fenêtre unique : une fois fermée, le Dock, le menu Fenêtre ou la barre de menus la rouvrent.
        Window("SwiftColor", id: "main") {
            ContentView()
                .environment(store)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowResizability(.contentMinSize)
        .commands { PaletteCommands(store: store, menuBarVisible: $menuBarVisible) }

        MenuBarExtra(isInserted: $menuBarVisible) {
            MenuBarPanel().environment(store)
        } label: {
            MenuBarIcon(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Menu « Palette » et raccourcis du générateur.
struct PaletteCommands: Commands {
    let store: Store
    @Binding var menuBarVisible: Bool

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
        CommandGroup(after: .toolbar) {
            Toggle("Icône dans la barre de menus", isOn: $menuBarVisible)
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

/// Icône de la barre de menus. Toujours affichée, elle donne au Store de quoi rouvrir la fenêtre
/// même si le panneau n'a jamais été ouvert (pipette lancée par le raccourci global).
private struct MenuBarIcon: View {
    let store: Store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: "eyedropper.halffull")
            .accessibilityLabel("SwiftColor")
            .onAppear { store.openMainWindow = { openWindow(id: "main") } }
    }
}
