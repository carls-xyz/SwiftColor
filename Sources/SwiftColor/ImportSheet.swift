import SwiftUI

/// Aperçu d'une palette importée, avant de l'enregistrer ou de l'ouvrir dans le générateur.
struct ImportSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let palette: ImportedPalette
    @State private var name = ""

    var body: some View {
        let rgbs = palette.colors.map(\.rgb)
        let named = palette.colors.filter { $0.name != nil }.count

        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "Importer « \(palette.name) »",
                subtitle: "\(palette.format) · \(palette.colors.count) couleur\(palette.colors.count > 1 ? "s" : "")"
                    + (named > 0 ? ", dont \(named) nommée\(named > 1 ? "s" : "") dans le fichier" : "")
            )
            Strip(colors: rgbs, height: 40)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(palette.colors) { c in
                        // Le nom du fichier s'il y en a un, sinon le nom de couleur le plus proche.
                        SwatchLabel(rgb: c.rgb, caption: c.name ?? ColorNames.nearest(c.rgb), width: 96) {}
                    }
                }
                .padding(2)
            }
            .frame(maxHeight: 300)

            TextField("Nom de la palette", text: $name)
                .textFieldStyle(.roundedBorder)

            HStack {
                if palette.colors.count > Store.maxColors {
                    Text("Le générateur prend les \(Store.maxColors) premières ; la bibliothèque garde tout.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Ouvrir dans le générateur") {
                    store.replaceGenerator(with: rgbs)
                    dismiss()
                }
                Button("Enregistrer dans la bibliothèque") {
                    store.saveImported(palette, name: name)
                    store.tool = .library
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 640)
        .onAppear { name = palette.name }
    }
}
