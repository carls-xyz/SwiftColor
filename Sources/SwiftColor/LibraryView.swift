import SwiftUI

struct LibraryView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        ScrollPage {
            HStack(alignment: .top) {
                PageHeader(
                    title: "Bibliothèque",
                    subtitle: store.library.isEmpty ? nil
                        : "\(store.library.count) palette\(store.library.count > 1 ? "s" : "") enregistrée\(store.library.count > 1 ? "s" : "")"
                )
                Spacer()
                Button("Importer…") { store.openImportPanel() }
                    .help("Palette Adobe (.ase), GIMP (.gpl), macOS (.clr) ou fichier CSS, SCSS, JSON… (⌘O) ; tu peux aussi déposer le fichier ici")
            }

            if store.library.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Aucune palette enregistrée")
                        HStack(spacing: 6) {
                            Text("Dans le générateur,").foregroundStyle(.secondary)
                            KeyCap("⌘S")
                            Text("enregistre la palette en cours ici.").foregroundStyle(.secondary)
                        }
                        HStack(spacing: 6) {
                            Text("Pour reprendre une palette existante,").foregroundStyle(.secondary)
                            KeyCap("⌘O")
                            Text("ou dépose un fichier .ase, .gpl, .clr, CSS ou JSON sur cette page.").foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16)], spacing: 16) {
                    ForEach($store.library) { $p in LibraryCard(palette: $p) }
                }
            }

            if !store.history.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionTitle("Historique", note: "les \(store.history.count) dernières palettes du générateur")
                        Spacer()
                        Button("Effacer l'historique") { store.clearHistory() }
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(store.history.enumerated()), id: \.offset) { _, hexes in
                            HistoryRow(hexes: hexes)
                        }
                    }
                }
            }
        }
        .onChange(of: store.library) { _, _ in store.save() }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            store.importFile(url)
            return true
        }
    }
}

private struct LibraryCard: View {
    @Environment(Store.self) private var store
    @Binding var palette: SavedPalette

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(palette.rgbs.enumerated()), id: \.offset) { _, c in Rectangle().fill(c.color) }
            }
            .frame(height: 96)
            .contentShape(Rectangle())
            .onTapGesture { store.open(palette) }
            .help("Ouvrir dans le générateur")

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    TextField("Nom", text: $palette.name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                    Text("\(palette.date.formatted(date: .abbreviated, time: .omitted)) · \(palette.colors.count) couleurs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button("Ouvrir dans le générateur") { store.open(palette) }
                    Button("Exporter…") { store.openExport(palette.rgbs, title: palette.name) }
                    Button("Copier les codes HEX") { store.copy(palette.colors.joined(separator: ", ")) }
                    Divider()
                    Button("Supprimer", role: .destructive) { store.deleteSaved(palette.id) }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Actions sur cette palette")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.band)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
    }
}

private struct HistoryRow: View {
    @Environment(Store.self) private var store
    let hexes: [String]

    var body: some View {
        HStack(spacing: 12) {
            Strip(colors: hexes.compactMap { RGB(hex: $0) }, height: 28)
            Button("Ouvrir") { store.replaceGenerator(with: hexes.compactMap { RGB(hex: $0) }) }
        }
    }
}
