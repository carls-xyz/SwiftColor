import SwiftUI

struct ColorView: View {
    @Environment(Store.self) private var store
    @State private var hexText = ""

    var body: some View {
        let c = store.base
        let name = ColorNames.nearest(c)

        ScrollPage {
            PageHeader(title: "Couleur", subtitle: "Valeurs, variations et harmonies d'une couleur ; le nom est celui de la liste le plus proche")

            HStack(spacing: 12) {
                ColorPicker("Couleur", selection: colorBinding(Binding(get: { store.base }, set: { store.base = $0 })),
                            supportsOpacity: false)
                    .labelsHidden()
                TextField("Code HEX", text: $hexText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(width: 120)
                    .onSubmit {
                        if let v = RGB(hex: hexText) { store.base = v } else { hexText = store.base.hex }
                    }
                Button { store.pickFromScreen() } label: { Label("Pipette écran", systemImage: "eyedropper") }
                    .help("Prendre une couleur n'importe où à l'écran")
                Spacer()
                Menu {
                    ColorInspirationItems(rgb: c)
                } label: {
                    Label("Voir des créations", systemImage: "magnifyingglass")
                }
                .fixedSize()
                .help("Chercher sur le web des créations où domine cette couleur")
                Button(store.generator.count >= Store.maxColors ? "Générateur plein" : "Ajouter au générateur") { store.addToGenerator(c) }
                    .disabled(store.generator.count >= Store.maxColors)
                    .help(store.generator.count >= Store.maxColors ? "Le générateur a déjà 10 couleurs" : "Ajouter cette couleur au générateur")
            }

            // Grande étiquette et panneau des valeurs à la même hauteur.
            HStack(alignment: .top, spacing: 20) {
                // Grande étiquette de nuancier.
                VStack(spacing: 0) {
                    Rectangle().fill(c.color).frame(minHeight: 188)
                        .colorDrag(c)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.hex).font(.system(size: 20, weight: .medium, design: .monospaced))
                        Text(name).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.band)
                }
                .frame(width: 280)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))

                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Export.values(c), id: \.0) { ValueRow(label: $0.0, value: $0.1) }
                        Divider().padding(.vertical, 6)
                        HStack(spacing: 16) {
                            contrastSample(text: RGB(255, 255, 255), on: c, label: "Texte blanc")
                            contrastSample(text: RGB(0, 0, 0), on: c, label: "Texte noir")
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Variations", note: "cliquer une case pour la prendre")
                variationRow("Teintes", Generator.tints(c), note: "vers le blanc")
                variationRow("Ombres", Generator.darker(c), note: "vers le noir")
                variationRow("Tons", Generator.tones(c), note: "vers le gris")
                variationRow("Teintes voisines", Generator.hues(c), note: "tour du cercle, même luminosité")
            }

            VStack(alignment: .leading, spacing: 16) {
                SectionTitle("Harmonies", note: "calculées en OKLCH, à luminosité égale")
                ForEach(Generator.harmonies(c), id: \.name) { h in
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(h.name).foregroundStyle(.secondary)
                            AccentLink("Ouvrir dans le générateur") { store.replaceGenerator(with: h.colors) }
                                .font(.callout)
                        }
                        .frame(width: 180, alignment: .leading)
                        .padding(.top, 4)
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(Array(h.colors.enumerated()), id: \.offset) { _, v in
                                SwatchLabel(rgb: v, width: 88) { store.base = v }
                            }
                        }
                        Spacer()
                    }
                }
            }

            ScaleSection(color: c, name: name)

            Panel {
                VStack(alignment: .leading, spacing: 4) {
                    SectionTitle("Code").padding(.bottom, 6)
                    ForEach(Export.formats(c), id: \.0) { ValueRow(label: $0.0, value: $0.1) }
                }
            }
        }
        .onAppear { hexText = c.hex }
        .onChange(of: store.base) { _, v in hexText = v.hex }
    }

    private func variationRow(_ title: String, _ colors: [RGB], note: String) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 180, alignment: .leading)
            Strip(colors: colors, height: 40, marked: store.base) { store.base = $0 }
        }
    }

    private func contrastSample(text: RGB, on bg: RGB, label: String) -> some View {
        let r = CM.contrast(text, bg)
        return HStack(spacing: 8) {
            Text("Aa")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(text.color)
                .frame(width: 40, height: 32)
                .background(bg.color, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.hairline))
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text("\(r.formatted(.number.precision(.fractionLength(2)))):1 · \(r >= 4.5 ? "AA" : r >= 3 ? "AA grand texte" : "insuffisant")")
                    .font(.system(size: 12).monospacedDigit())
            }
        }
    }
}

/// Échelle 50–950 dans l'esprit de Tailwind, avec le code @theme à copier.
private struct ScaleSection: View {
    @Environment(Store.self) private var store
    let color: RGB
    let name: String

    var body: some View {
        let scale = Generator.scale(color)
        let id = Export.slug(name)
        let code = "@theme {\n" + scale.map { "  --color-\(id)-\($0.step): \($0.color.hex);" }.joined(separator: "\n") + "\n}"

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle("Échelle 50–950", note: "même teinte, luminosités de type Tailwind")
                Spacer()
                CopyButton(text: code, label: "Copier le code Tailwind")
                Button("Ouvrir dans le générateur") {
                    store.replaceGenerator(with: [100, 300, 500, 700, 900].compactMap { s in scale.first { $0.step == s }?.color })
                }
                .help("Ouvre 5 pas de l'échelle (100, 300, 500, 700, 900)")
            }
            HStack(spacing: 4) {
                ForEach(scale, id: \.step) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 6).fill(s.color.color).frame(height: 52)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.hairline))
                        Text("\(s.step)").font(.system(size: 11, weight: .medium)).monospacedDigit()
                        Text(s.color.hex.dropFirst()).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { store.base = s.color }
                    .colorDrag(s.color)
                    .contextMenu { ColorContextMenu(rgb: s.color) }
                    .help(s.color.hex)
                }
            }
        }
    }
}
