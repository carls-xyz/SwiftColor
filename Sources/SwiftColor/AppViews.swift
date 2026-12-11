import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            List {
                Section("Palette") {
                    ForEach(Tool.paletteTools) { SidebarRow(tool: $0) }
                }
                Section("Outils") {
                    ForEach(Tool.colorTools) { SidebarRow(tool: $0) }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Theme.sidebar)
            .navigationSplitViewColumnWidth(min: 210, ideal: 220, max: 260)
        } detail: {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.canvas)
                .navigationTitle("SwiftColor")
                .modifier(HiddenWindowTitle())
                .onAppear { store.openMainWindow = { openWindow(id: "main") } }
        }
        .tint(Theme.tint)
        // La teinte ne descend pas d'elle-même dans les feuilles : on la remet sur chacune.
        .sheet(isPresented: $store.showExport) { ExportSheet().tint(Theme.tint) }
        .sheet(isPresented: $store.showAdjust) { AdjustSheet().tint(Theme.tint) }
        .sheet(isPresented: $store.showSave) { SaveSheet().tint(Theme.tint) }
        .sheet(item: $store.pendingImport) { ImportSheet(palette: $0).tint(Theme.tint) }
        .alert("Import impossible", isPresented: Binding(get: { store.importError != nil }, set: { if !$0 { store.importError = nil } })) {
            Button("OK") { store.importError = nil }
        } message: {
            Text(store.importError ?? "")
        }
    }

    @ViewBuilder
    private var page: some View {
        switch store.tool {
        case .generator: GeneratorView()
        case .library: LibraryView()
        case .preview: PreviewView()
        case .color: ColorView()
        case .image: ImageView()
        case .contrast: ContrastView()
        case .typo: TypoView()
        case .gradient: GradientView()
        case .mix: MixView()
        case .names: NamesView()
        case .site: SiteView()
        }
    }
}

/// Ligne de la barre latérale : un bouton, avec l'état actif dessiné explicitement (fond teinté de l'accent).
private struct SidebarRow: View {
    @Environment(Store.self) private var store
    let tool: Tool

    var body: some View {
        ChoiceRow(title: tool.rawValue, icon: tool.icon, selected: store.tool == tool) { store.tool = tool }
            .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
    }
}

// MARK: - Feuilles

struct AdjustSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var hue = 0.0
    @State private var sat = 1.0
    @State private var light = 0.0
    @State private var temp = 0.0

    var body: some View {
        let original = store.paletteRGB
        let adjusted = original.map { Generator.adjust($0, hue: hue, sat: sat, light: light, temp: temp) }

        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: "Ajuster la palette", subtitle: "S'applique à toutes les couleurs du générateur, verrouillées comprises")

            VStack(alignment: .leading, spacing: 6) {
                Text("Avant").font(.caption).foregroundStyle(.secondary)
                Strip(colors: original, height: 32)
                Text("Après").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                Strip(colors: adjusted, height: 56)
            }

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Teinte")
                    Slider(value: $hue, in: -180...180)
                    Text(String(format: "%+.0f°", hue)).monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                }
                GridRow {
                    Text("Saturation")
                    Slider(value: $sat, in: 0...2)
                    Text("\(Int((sat * 100).rounded())) %").monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                }
                GridRow {
                    Text("Luminosité")
                    Slider(value: $light, in: -0.3...0.3)
                    Text(String(format: "%+.0f", light * 100)).monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                }
                GridRow {
                    Text("Température")
                    Slider(value: $temp, in: -1...1)
                    Text(temp < -0.02 ? "Froid" : temp > 0.02 ? "Chaud" : "Neutre").foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                }
            }

            HStack {
                Button("Réinitialiser") { hue = 0; sat = 1; light = 0; temp = 0 }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Appliquer") {
                    store.applyAdjusted(adjusted)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}

struct SaveSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Enregistrer dans la bibliothèque")
            Strip(colors: store.paletteRGB, height: 48)
            TextField("Nom de la palette", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { saveAndClose() }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Enregistrer") { saveAndClose() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 440)
        .onAppear { name = store.defaultPaletteName }
    }

    private func saveAndClose() {
        store.savePalette(name: name)
        dismiss()
    }
}

/// Chaque page affiche son titre ; la barre de titre reste vide pour ne pas le répéter (macOS 15 et plus).
/// Sur macOS 14, la barre affiche « SwiftColor ».
private struct HiddenWindowTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}
