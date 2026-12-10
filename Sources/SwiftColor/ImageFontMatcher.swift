import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Section de la page Typo : retrouver, parmi les polices du Mac, celle d'un texte dans une image.
struct ImageFontMatcher: View {
    @Environment(Store.self) private var store

    @State private var lines: [TextLine] = []
    @State private var selected: UUID?
    @State private var text = ""
    @State private var userEdited = false
    @State private var results: [FontMatchResult] = []
    @State private var matching = false
    @State private var reading: String?
    @State private var message: String?
    @State private var dropTargeted = false
    @State private var candidates: [FontCandidate] = []
    /// Change à chaque nouvelle image : les réponses d'une image précédente sont ignorées.
    @State private var token = UUID()

    private var current: TextLine? { lines.first { $0.id == selected } }

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle("Trouver une police depuis une image", note: "la plus proche parmi les polices de ton Mac, sans rien envoyer")

                HStack(spacing: 10) {
                    Button("Choisir une image…") { openImage() }
                    Button("Coller une capture") { paste() }
                        .help("Après ⌃⇧⌘4, la capture est dans le presse-papiers")
                    if !lines.isEmpty {
                        Button("Effacer") { reset() }
                    }
                    if let reading {
                        ProgressView().controlSize(.small)
                        Text(reading).font(.callout).foregroundStyle(.secondary)
                    }
                }

                if lines.isEmpty {
                    Text(message ?? "…ou dépose une image ici : capture de site, logo, affiche")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(dropTargeted ? Theme.accentText : Theme.hairline,
                                              style: StrokeStyle(lineWidth: dropTargeted ? 2 : 1, dash: [6, 4]))
                        )
                } else {
                    if lines.count > 1 {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Lignes trouvées, de la plus grande à la plus petite").font(.caption).foregroundStyle(.secondary)
                            ScrollView(.horizontal) {
                                HStack(spacing: 6) {
                                    ForEach(lines) { l in
                                        Button { select(l) } label: {
                                            Text(l.text).lineLimit(1).frame(maxWidth: 220)
                                                .padding(.horizontal, 10).padding(.vertical, 6)
                                                .foregroundStyle(l.id == selected ? Theme.accentText : Color.primary)
                                                .background(l.id == selected ? Theme.selection : Theme.canvas, in: RoundedRectangle(cornerRadius: 8))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if let l = current {
                        Image(decorative: l.crop, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 520, maxHeight: 72, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.hairline))
                    }

                    HStack(spacing: 10) {
                        TextField("Texte lu dans l'image", text: Binding(get: { text }, set: { text = $0; userEdited = true }))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 300)
                            .onSubmit { run() }
                        Button("Comparer") { run() }
                            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || matching)
                        Text("Corrige le texte si la lecture s'est trompée : la comparaison dessine ce texte dans chaque police.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if matching {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Comparaison avec \(candidates.count) styles de police…").font(.callout).foregroundStyle(.secondary)
                        }
                    } else if !results.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { i, r in
                                ResultRow(result: r, sample: text, rank: i + 1)
                                if i < results.count - 1 { Divider() }
                            }
                        }
                        Text("Une police absente de ton Mac ne peut pas être reconnue : le premier résultat est alors la plus ressemblante, pas la police d'origine.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, let img = NSImage(contentsOf: url) else { return false }
            load(img)
            return true
        } isTargeted: { dropTargeted = $0 }
    }

    // MARK: Entrées

    private func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        load(img)
    }

    private func paste() {
        guard let img = (NSPasteboard.general.readObjects(forClasses: [NSImage.self]) as? [NSImage])?.first else {
            message = "Le presse-papiers ne contient pas d'image."
            return
        }
        load(img)
    }

    private func reset() {
        token = UUID()
        lines = []; results = []; selected = nil; text = ""; reading = nil; message = nil; matching = false
    }

    // MARK: Lecture puis comparaison

    /// Lecture rapide pour un premier résultat, puis lecture précise qui remplace le texte s'il n'a pas été corrigé.
    private func load(_ image: NSImage) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            message = "Impossible de lire cette image."
            return
        }
        reset()
        let t = token
        if candidates.isEmpty { candidates = FontMatch.candidates() }
        reading = "Lecture du texte…"
        DispatchQueue.global(qos: .userInitiated).async {
            let fast = FontMatch.lines(in: cg, accurate: false)
            DispatchQueue.main.async {
                guard t == token else { return }
                if !fast.isEmpty { apply(fast) }
                reading = "Lecture précise… la première fois, macOS prépare son moteur de lecture (jusqu'à une minute)"
            }
            let precise = FontMatch.lines(in: cg, accurate: true)
            DispatchQueue.main.async {
                guard t == token else { return }
                reading = nil
                if !precise.isEmpty {
                    if !userEdited, precise.map(\.text) != lines.map(\.text) { apply(precise) }
                } else if fast.isEmpty {
                    message = "Aucun texte trouvé dans l'image."
                }
            }
        }
    }

    private func apply(_ found: [TextLine]) {
        lines = found
        if let first = found.first { select(first) }
    }

    private func select(_ l: TextLine) {
        selected = l.id
        text = l.text
        userEdited = false
        run()
    }

    private func run() {
        guard let l = current else { return }
        let sample = text.trimmingCharacters(in: .whitespaces)
        guard !sample.isEmpty else { return }
        let t = token, crop = l.crop, cands = candidates
        matching = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = FontMatch.match(crop: crop, text: sample, candidates: cands)
            DispatchQueue.main.async {
                guard t == token else { return }
                results = found
                matching = false
            }
        }
    }
}

private struct ResultRow: View {
    @Environment(Store.self) private var store
    let result: FontMatchResult
    let sample: String
    let rank: Int

    var body: some View {
        HStack(spacing: 14) {
            Text("\(rank)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 16)
            Text(sample)
                .font(Fonts.font(result.family, size: 22, weight: result.bold ? 700 : 400))
                .lineLimit(1)
                .frame(width: 320, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.family)
                Text(result.bold ? "Gras" : "Normal").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int((result.score * 100).rounded())) %")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .help("Ressemblance des formes de lettres et des proportions du mot")
            Button("Titres") {
                store.typo.heading = result.family
                if result.bold { store.typo.headingWeight = 700 }
            }
            .help("Utiliser \(result.family) pour les titres")
            Button("Texte") { store.typo.body = result.family }
                .help("Utiliser \(result.family) pour le texte")
        }
        .frame(minHeight: 48)
    }
}
