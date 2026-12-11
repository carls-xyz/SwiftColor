import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Image

struct ImageView: View {
    @Environment(Store.self) private var store
    @State private var image: NSImage?
    @State private var pixels: Pixels?
    @State private var k = 5.0
    @State private var result: [(color: RGB, count: Int)] = []
    @State private var sampleCount = 0
    @State private var dropTargeted = false

    private let box = CGSize(width: 560, height: 420)

    var body: some View {
        ScrollPage {
            PageHeader(title: "Image", subtitle: "Extraire les couleurs dominantes d'une photo ou d'une référence")

            HStack(spacing: 16) {
                Button("Choisir une image…") { openImage() }
                Stepper("Couleurs : \(Int(k))", value: $k, in: 2...10)
                Button("Extraire") { extract() }
                    .buttonStyle(.borderedProminent)
                    .disabled(pixels == nil)
            }

            Group {
                if let img = image {
                    let size = fitted(img.size)
                    VStack(alignment: .leading, spacing: 8) {
                        Image(nsImage: img)
                            .resizable()
                            .frame(width: size.width, height: size.height)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                            .gesture(SpatialTapGesture().onEnded { pick(at: $0.location, size: size) })
                        Text("Cliquer sur l'image ouvre la couleur du pixel dans Couleur.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo").font(.system(size: 28)).foregroundStyle(.secondary)
                        Text("Dépose une image ici, ou choisis-en une")
                        Text("Rien n'est envoyé : l'analyse se fait sur ton Mac").font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(width: box.width, height: 220)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(dropTargeted ? Theme.accentText : Theme.hairline,
                                          style: StrokeStyle(lineWidth: dropTargeted ? 2 : 1, dash: [6, 4]))
                    )
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first, let img = NSImage(contentsOf: url) else { return false }
                load(img)
                return true
            } isTargeted: { dropTargeted = $0 }

            if !result.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionTitle("Couleurs extraites", note: "part de l'image entre parenthèses")
                        Spacer()
                        Button("Ouvrir dans le générateur") { store.replaceGenerator(with: result.map(\.color)) }
                            .buttonStyle(.borderedProminent)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Array(result.enumerated()), id: \.offset) { _, r in
                            SwatchLabel(rgb: r.color,
                                        caption: "\(ColorNames.nearest(r.color)) (\(Int((Double(r.count) / Double(max(sampleCount, 1)) * 100).rounded())) %)")
                        }
                    }
                }
            }
        }
    }

    private func fitted(_ s: NSSize) -> CGSize {
        guard s.width > 0, s.height > 0 else { return box }
        let scale = min(box.width / s.width, box.height / s.height)
        return CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
    }

    private func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        load(img)
    }

    private func load(_ img: NSImage) {
        // Affichage sur une copie réduite (1600 px au plus) ; l'analyse garde ses propres pixels.
        image = img.displayCopy(maxSide: 1600)
        pixels = Pixels.load(img, maxSide: 400)
        result = []
        extract()
    }

    private func extract() {
        guard let p = pixels else { return }
        let total = p.w * p.h
        let step = max(1, total / 40000)
        var px: [RGB] = []
        var i = 0
        while i < total {
            if p.data[i * 4 + 3] > 200 { px.append(p.color(x: i % p.w, y: i / p.w)) }
            i += step
        }
        sampleCount = px.count
        result = Extract.kmeans(px, k: Int(k))
    }

    private func pick(at loc: CGPoint, size: CGSize) {
        guard let p = pixels else { return }
        let x = min(p.w - 1, max(0, Int(loc.x / size.width * CGFloat(p.w))))
        let y = min(p.h - 1, max(0, Int(loc.y / size.height * CGFloat(p.h))))
        store.base = p.color(x: x, y: y)
        store.tool = .color
    }
}

// MARK: - Contraste

struct ContrastView: View {
    @Environment(Store.self) private var store
    @State private var text = RGB(47, 128, 250)
    @State private var bg = RGB(255, 255, 255)
    @State private var fix: RGB?
    @State private var tried = false

    var body: some View {
        let r = CM.contrast(text, bg)
        let checks: [(String, Double)] = [
            ("Texte courant · AA", 4.5),
            ("Texte courant · AAA", 7),
            ("Grand texte · AA", 3),
            ("Grand texte · AAA", 4.5),
            ("Élément graphique · 1.4.11", 3)
        ]

        ScrollPage {
            PageHeader(title: "Contraste", subtitle: "Ratio WCAG 2.2 entre un texte et son fond")

            HStack(spacing: 16) {
                ColorPicker("Texte", selection: colorBinding($text), supportsOpacity: false)
                Button { swap(&text, &bg) } label: { Image(systemName: "arrow.left.arrow.right") }
                    .help("Inverser texte et fond")
                ColorPicker("Fond", selection: colorBinding($bg), supportsOpacity: false)
                Spacer()
                Button("Prendre la couleur de la page Couleur") { text = store.base }
            }

            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Grand texte d'exemple").font(.system(size: 24, weight: .medium))
                    Text("Texte courant d'exemple, à la taille de lecture habituelle d'une interface.")
                        .font(.system(size: 14))
                }
                .foregroundStyle(text.color)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .leading)
                .background(bg.color, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))

                Panel {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(r.formatted(.number.precision(.fractionLength(2)))):1")
                            .font(.system(size: 28, weight: .medium).monospacedDigit())
                            .padding(.bottom, 8)
                        ForEach(checks, id: \.0) { name, minimum in
                            HStack {
                                Text(name)
                                Spacer()
                                Text(r >= minimum ? "Réussi" : "Échec")
                                    .foregroundStyle(r >= minimum ? Color.green : Color.red)
                            }
                            .font(.callout)
                            .frame(height: 28)
                        }
                    }
                }
                .frame(width: 300)
            }
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Proposer un texte qui passe AA") {
                    fix = CM.accessible(fg: text, bg: bg, target: 4.5)
                    tried = true
                }
                if let f = fix {
                    SwatchLabel(rgb: f, caption: "\(CM.contrast(f, bg).formatted(.number.precision(.fractionLength(2)))):1", width: 88) {
                        text = f
                    }
                    Text("Cliquer pour l'utiliser").font(.callout).foregroundStyle(.secondary)
                } else if tried {
                    Text("Impossible d'atteindre 4,5:1 sur ce fond.").foregroundStyle(.secondary)
                }
            }
            .onChange(of: text) { _, _ in fix = nil; tried = false }
            .onChange(of: bg) { _, _ in fix = nil; tried = false }

            PaletteContrastGrid()
        }
    }
}

/// Grille des contrastes entre toutes les couleurs du générateur.
private struct PaletteContrastGrid: View {
    @Environment(Store.self) private var store

    var body: some View {
        let colors = store.paletteRGB
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Contraste de la palette", note: "texte de la colonne sur le fond de la ligne")
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                GridRow {
                    Color.clear.frame(width: 40, height: 20)
                    ForEach(Array(colors.enumerated()), id: \.offset) { _, c in
                        RoundedRectangle(cornerRadius: 4).fill(c.color).frame(height: 20)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.hairline))
                            .help(c.hex)
                    }
                }
                ForEach(Array(colors.enumerated()), id: \.offset) { i, row in
                    GridRow {
                        RoundedRectangle(cornerRadius: 4).fill(row.color).frame(width: 40, height: 52)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.hairline))
                            .help(row.hex)
                        ForEach(Array(colors.enumerated()), id: \.offset) { j, col in
                            cell(text: col, bg: row, same: i == j)
                        }
                    }
                }
            }
            Text("AA : texte courant lisible (4,5:1). AA+ : grand texte seulement (3:1).")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func cell(text: RGB, bg: RGB, same: Bool) -> some View {
        let r = CM.contrast(text, bg)
        return VStack(spacing: 2) {
            if same {
                Text("—").foregroundStyle(bg.textOn.opacity(0.5))
            } else {
                Text("Aa").font(.system(size: 15, weight: .medium)).foregroundStyle(text.color)
                Text("\(r.formatted(.number.precision(.fractionLength(1)))) \(r >= 4.5 ? "AA" : r >= 3 ? "AA+" : "")")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(bg.textOn.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(bg.color, in: RoundedRectangle(cornerRadius: 4))
    }
}

// MARK: - Dégradé

struct GradientView: View {
    @Environment(Store.self) private var store
    @State private var end = RGB(242, 193, 78)
    @State private var steps = 5.0
    @State private var useOklab = true
    @State private var angle = 90.0

    var body: some View {
        let start = store.base
        let preview = CM.ramp(start, end, n: 24, oklab: useOklab)
        let colors = CM.ramp(start, end, n: Int(steps), oklab: useOklab)
        let rad = angle * Double.pi / 180
        let code = "background: linear-gradient(\(Int(angle))deg\(useOklab ? " in oklab" : ""), \(start.hex), \(end.hex));"

        ScrollPage {
            PageHeader(title: "Dégradé", subtitle: "De la couleur de la page Couleur vers une couleur de fin")

            HStack(spacing: 16) {
                ColorPicker("Début", selection: colorBinding(Binding(get: { store.base }, set: { store.base = $0 })), supportsOpacity: false)
                Button { let s = store.base; store.base = end; end = s } label: { Image(systemName: "arrow.left.arrow.right") }
                    .help("Inverser début et fin")
                ColorPicker("Fin", selection: colorBinding($end), supportsOpacity: false)
                Picker("Interpolation", selection: $useOklab) {
                    Text("sRGB").tag(false)
                    Text("OKLab").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
                .help("OKLab donne des pas perceptifs réguliers, sans zone grise au milieu")
            }

            LinearGradient(colors: preview.map(\.color),
                           startPoint: UnitPoint(x: 0.5 - sin(rad) / 2, y: 0.5 + cos(rad) / 2),
                           endPoint: UnitPoint(x: 0.5 + sin(rad) / 2, y: 0.5 - cos(rad) / 2))
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))

            HStack(spacing: 12) {
                Text("Angle").foregroundStyle(.secondary)
                Slider(value: $angle, in: 0...360, step: 15).frame(width: 220)
                Text("\(Int(angle))°").monospacedDigit().frame(width: 40, alignment: .leading)
            }

            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        SectionTitle("CSS")
                        Spacer()
                        CopyButton(text: code)
                    }
                    Text(code).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle("Palette en dégradé")
                    Stepper("\(Int(steps)) couleurs", value: $steps, in: 2...10)
                    Spacer()
                    Button("Ouvrir dans le générateur") { store.replaceGenerator(with: colors) }
                    Button("Exporter…") { store.openExport(colors, title: "Dégradé") }
                }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(colors.enumerated()), id: \.offset) { _, c in SwatchLabel(rgb: c, width: 88) }
                }
            }
        }
    }
}

// MARK: - Mélange

struct MixView: View {
    @Environment(Store.self) private var store
    @State private var other = RGB(240, 192, 32)
    @State private var t = 0.5

    var body: some View {
        let a = store.base
        let result = CM.paintMix(a, other, t)

        ScrollPage {
            PageHeader(title: "Mélange", subtitle: "Mélanger deux couleurs comme de la peinture (approximation perceptive, pas une simulation spectrale)")

            HStack(spacing: 16) {
                ColorPicker("Couleur A", selection: colorBinding(Binding(get: { store.base }, set: { store.base = $0 })), supportsOpacity: false)
                ColorPicker("Couleur B", selection: colorBinding($other), supportsOpacity: false)
                Slider(value: $t, in: 0...1).frame(width: 220)
                Text("\(Int((t * 100).rounded())) % de B").monospacedDigit().foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 0) {
                    Rectangle().fill(result.color).frame(height: 160)
                        .colorDrag(result)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.hex).font(.system(size: 18, weight: .medium, design: .monospaced))
                        Text(ColorNames.nearest(result)).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.band)
                }
                .frame(width: 280)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Mélange façon peinture").font(.callout).foregroundStyle(.secondary)
                    Strip(colors: (0...8).map { CM.paintMix(a, other, Double($0) / 8) }, height: 44) { store.base = $0 }
                    Text("Simple interpolation RVB, pour comparer").font(.callout).foregroundStyle(.secondary).padding(.top, 8)
                    Strip(colors: CM.ramp(a, other, n: 9, oklab: false), height: 28)
                    HStack {
                        Button(store.generator.count >= Store.maxColors ? "Générateur plein" : "Ajouter au générateur") { store.addToGenerator(result) }
                            .disabled(store.generator.count >= Store.maxColors)
                        CopyButton(text: result.hex, label: "Copier \(result.hex)")
                    }
                    .padding(.top, 8)
                }
            }
        }
    }
}

// MARK: - Noms

struct NamesView: View {
    @Environment(Store.self) private var store
    @State private var query = ""

    private let limit = 300

    var body: some View {
        let found = ColorNames.search(query, limit: limit)
        let count = ColorNames.entries.count.formatted(.number.locale(Locale(identifier: "fr_FR")))

        ScrollPage {
            PageHeader(
                title: "Noms de couleurs",
                subtitle: ColorNames.usesFullList
                    ? "\(count) noms de la liste color-names de David Aerne (licence MIT) ; l'app donne à chaque couleur le nom le plus proche"
                    : "Liste complète introuvable dans l'app : \(count) noms CSS utilisés à la place"
            )
            HStack(spacing: 12) {
                TextField("Rechercher un nom ou un code", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 320)
                if !query.isEmpty {
                    Text(found.total == 0 ? "Aucun résultat"
                         : found.total > limit ? "\(found.total.formatted()) résultats, \(limit) premiers affichés"
                         : "\(found.total) résultat\(found.total > 1 ? "s" : "")")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("\(limit) premiers noms par ordre alphabétique ; cherche pour en voir d'autres")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12, alignment: .top)], spacing: 12) {
                ForEach(found.results, id: \.name) { e in
                    SwatchLabel(rgb: e.rgb, caption: e.name, width: 112)
                }
            }
        }
    }
}
