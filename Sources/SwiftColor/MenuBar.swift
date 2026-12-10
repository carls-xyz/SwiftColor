import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Réglages de la barre de menus (UserDefaults).
enum Prefs {
    static let menuBarVisible = "menuBarVisible"
    static let copyAfterPick = "copyAfterPick"
    static let pickFormat = "pickFormat"
    static let globalHotKey = "globalHotKey"
    static let openAfterPick = "openAfterPick"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            menuBarVisible: true, copyAfterPick: true, pickFormat: PickFormat.hex.rawValue, globalHotKey: true,
            openAfterPick: true
        ])
    }
}

/// Format du code copié depuis la barre de menus.
enum PickFormat: String, CaseIterable, Identifiable {
    case hex = "HEX"
    case rgb = "CSS rgb()"
    case hsl = "CSS hsl()"
    case oklch = "CSS oklch()"
    case swiftui = "SwiftUI"

    var id: String { rawValue }

    func text(_ c: RGB) -> String {
        switch self {
        case .hex: return c.hex
        case .rgb: return "rgb(\(Int(c.r.rounded())) \(Int(c.g.rounded())) \(Int(c.b.rounded())))"
        case .hsl:
            let h = CM.hsl(c)
            return String(format: "hsl(%.0f %.0f%% %.0f%%)", h.h, h.s, h.l)
        case .oklch:
            let l = CM.oklch(c)
            return String(format: "oklch(%.3f %.3f %.1f)", l.L, l.C, l.h)
        case .swiftui:
            return Export.formats(c).first { $0.0 == "SwiftUI" }?.1 ?? c.hex
        }
    }
}

/// Raccourci clavier global ⌃⌥⌘P (API Carbon : ne demande aucune autorisation d'accessibilité).
final class GlobalHotKey {
    static let shared = GlobalHotKey()
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    var isRegistered: Bool { ref != nil }

    func setEnabled(_ on: Bool) { on ? register() : unregister() }

    private func register() {
        guard ref == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { Store.shared.pickFromScreen(hideWindows: false) }
            return noErr
        }, 1, &spec, nil, &handler)
        let id = EventHotKeyID(signature: OSType(0x5343_4F4C), id: 1)   // « SCOL »
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(cmdKey | optionKey | controlKey), id, GetApplicationEventTarget(), 0, &ref)
    }

    private func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil
        handler = nil
    }
}

/// Panneau ouvert depuis l'icône de la barre de menus.
struct MenuBarPanel: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow
    @AppStorage(Prefs.copyAfterPick) private var copyAfterPick = true
    @AppStorage(Prefs.pickFormat) private var pickFormat = PickFormat.hex.rawValue
    @AppStorage(Prefs.globalHotKey) private var hotKey = true
    @AppStorage(Prefs.menuBarVisible) private var menuBarVisible = true
    @AppStorage(Prefs.openAfterPick) private var openAfterPick = true
    @State private var copiedID: UUID?

    private var format: PickFormat { PickFormat(rawValue: pickFormat) ?? .hex }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SwiftColor").font(.system(size: 13, weight: .medium))
                Spacer()
                Button { openApp() } label: { Image(systemName: "macwindow") }
                    .buttonStyle(.borderless)
                    .help("Ouvrir la fenêtre de SwiftColor")
                // Réglages dans un menu : le panneau garde sa taille.
                Menu {
                    Toggle("Ouvrir la couleur dans SwiftColor après la pipette", isOn: $openAfterPick)
                    Toggle("Copier le code après la pipette", isOn: $copyAfterPick)
                    Picker("Format copié", selection: $pickFormat) {
                        ForEach(PickFormat.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Toggle("Raccourci global ⌃⌥⌘P", isOn: $hotKey)
                    Toggle("Icône dans la barre de menus", isOn: $menuBarVisible)
                    Divider()
                    Button("Quitter SwiftColor") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "gearshape")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Réglages")
            }

            Button { pick() } label: {
                HStack {
                    Image(systemName: "eyedropper")
                    Text("Prendre une couleur")
                    Spacer()
                    if hotKey { Text("⌃⌥⌘P").font(.system(size: 11)).opacity(0.8) }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .help(pickHelp)

            if store.picks.isEmpty {
                Text("Les couleurs prises à la pipette s'afficheront ici.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                HStack {
                    Text("Historique").font(.system(size: 12, weight: .medium))
                    Text("\(store.picks.count)").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Effacer") { store.clearPicks() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(store.picks) { p in row(p) }
                    }
                }
                // Hauteur explicite : sans elle, le panneau de la barre de menus écrase la liste et rogne les lignes.
                .frame(height: min(CGFloat(store.picks.count) * (Self.rowHeight + 2) - 2, 280))
                Text("Clic : copier en \(format.rawValue)").font(.caption2).foregroundStyle(.secondary)
            }

        }
        .padding(14)
        .frame(width: 300)
        // Fond opaque : le panneau système de la barre de menus est translucide, ce qui nuisait à la lecture.
        .background(Theme.raised)
        .tint(Theme.tint)
        .onChange(of: hotKey) { _, on in GlobalHotKey.shared.setEnabled(on) }
        .onAppear { store.openMainWindow = { openWindow(id: "main") } }
    }

    static let rowHeight: CGFloat = 34

    private var pickHelp: String {
        var parts = ["La loupe s'ouvre"]
        if copyAfterPick { parts.append("le code (\(format.rawValue)) est copié") }
        if openAfterPick { parts.append("la couleur s'ouvre dans la page Couleur") }
        if parts.count == 1 { parts.append("la couleur entre dans l'historique") }
        return parts.joined(separator: " ; ")
    }

    private func row(_ p: PickedColor) -> some View {
        Button {
            store.copy(format.text(p.rgb))
            copiedID = p.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if copiedID == p.id { copiedID = nil } }
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 5).fill(p.rgb.color).frame(width: 26, height: 26)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.hairline))
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.hex).font(.system(size: 12, weight: .medium, design: .monospaced))
                    Text(copiedID == p.id ? "Copié" : ColorNames.nearest(p.rgb))
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(p.date.formatted(.relative(presentation: .named)))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: Self.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .colorDrag(p.rgb)
        .contextMenu {
            Button("Copier \(p.hex)") { store.copy(p.hex) }
            Button("Ouvrir dans SwiftColor") {
                store.base = p.rgb
                store.tool = .color
                openApp()
            }
            Button("Ajouter au générateur") {
                store.addToGenerator(p.rgb)
                openApp()
            }
                .disabled(store.generator.count >= Store.maxColors)
            Divider()
            Button("Retirer de l'historique") { store.removePick(p.id) }
        }
    }

    private func pick() {
        // La loupe s'ouvre sans faire passer l'app au premier plan ; pickFromScreen ferme le panneau.
        store.pickFromScreen(hideWindows: false)
    }

    private func openApp() {
        store.showMainWindow()
    }
}
