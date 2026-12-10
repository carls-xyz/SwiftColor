import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ExportSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind: ExportKind = .css
    @State private var message: String?

    var body: some View {
        let colors = store.exportColors
        let text = kind.isText ? Export.text(kind, colors) : ""

        HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    group("Code", ExportKind.allCases.filter(\.isText))
                    group("Fichiers", ExportKind.allCases.filter { !$0.isText }).padding(.top, 12)
                }
                .padding(12)
            }
            .frame(width: 220)
            .background(Theme.sidebar)

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Exporter", subtitle: store.exportTitle)
                Strip(colors: colors, height: 36)

                if kind.isText {
                    ScrollView {
                        Text(text)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
                } else {
                    Text(kind.detail).foregroundStyle(.secondary)
                    Spacer()
                }

                if let message {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }

                HStack {
                    Text("Chaque couleur prend le nom le plus proche de la liste de noms.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Fermer") { dismiss() }.keyboardShortcut(.cancelAction)
                    if kind.isText { CopyButton(text: text) }
                    if kind == .clr {
                        Button("Ajouter au sélecteur macOS") {
                            do {
                                let n = try Export.installColorList(colors, name: store.exportTitle)
                                message = "Ajoutée au sélecteur de couleurs de macOS : onglet Palettes, liste « \(n) »."
                            } catch {
                                message = "Échec de l'ajout : \(error.localizedDescription)"
                            }
                        }
                        .help("Installe la palette dans ~/Library/Colors")
                    }
                    Button("Enregistrer…") { saveFile(colors) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
        .frame(width: 780, height: 520)
    }

    private func group(_ title: String, _ kinds: [ExportKind]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.bottom, 4)
            ForEach(kinds) { k in
                ChoiceRow(title: k.title, selected: k == kind) {
                    kind = k
                    message = nil
                }
            }
        }
    }

    private func saveFile(_ colors: [RGB]) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(Export.fileBase(store.exportTitle)).\(kind.ext)"
        if let type = UTType(filenameExtension: kind.ext) { panel.allowedContentTypes = [type] }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let data: Data?
        switch kind {
        case .png: data = Export.png(colors)
        case .ase: data = Export.ase(colors)
        case .clr: data = Export.clr(colors, name: store.exportTitle)
        default: data = Export.text(kind, colors).data(using: .utf8)
        }
        guard let data else {
            message = "Impossible de créer le fichier."
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            message = "Enregistré : \(url.lastPathComponent)"
        } catch {
            message = "Échec de l'enregistrement : \(error.localizedDescription)"
        }
    }
}
