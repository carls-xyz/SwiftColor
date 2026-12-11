import AppKit
import SwiftUI

/// Avec l'icône dans la barre de menus, fermer la fenêtre laisse l'app ouverte (pipette, historique) ;
/// sans l'icône, fermer la fenêtre quitte l'app, puisqu'il ne resterait rien pour la rouvrir.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        GlobalHotKey.shared.setEnabled(UserDefaults.standard.bool(forKey: Prefs.globalHotKey))
        // Chargements lourds faits tout de suite en arrière-plan (polices du Mac : environ 0,4 s ; index des noms),
        // pour que la première ouverture de Typo, Aperçu, Site ou Noms ne fige pas la fenêtre.
        DispatchQueue.global(qos: .userInitiated).async {
            ColorNames.warmUp()
            _ = Fonts.families
        }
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

    /// Gestionnaire d'annulation du champ de texte en cours d'édition, s'il y en a un.
    static func textUndoManager() -> UndoManager? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return nil }
        return editor.undoManager
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Importer une palette…") { store.openImportPanel() }
                .keyboardShortcut("o")
        }
        // ⌘Z / ⇧⌘Z annulent les changements de palette (le générateur garde 100 étapes).
        CommandGroup(replacing: .undoRedo) {
            // Dans un champ de texte, ⌘Z annule la frappe ; ailleurs, le dernier changement de palette.
            // (Toujours actifs : l'état du champ de texte n'est pas observable d'ici.)
            Button("Annuler") {
                if let um = Self.textUndoManager() { um.undo() } else { store.undo() }
            }
            .keyboardShortcut("z")
            Button("Rétablir") {
                if let um = Self.textUndoManager() { um.redo() } else { store.redo() }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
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
            // Dans l'ordre de la barre latérale. Chaque page garde son raccourci d'origine (⌘1 à ⌘9) ; Site prend ⌘0.
            ForEach(Tool.paletteTools + Tool.colorTools) { t in
                if let key = t.shortcut {
                    Button(t.rawValue) { store.tool = t }.keyboardShortcut(KeyEquivalent(key))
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
