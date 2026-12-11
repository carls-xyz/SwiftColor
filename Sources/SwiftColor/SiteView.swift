import AppKit
import SwiftUI

/// Page « Site » : couleurs et polices d'une page web, lues sur ce qu'elle affiche vraiment.
struct SiteView: View {
    @Environment(Store.self) private var store
    @State private var applied = false

    var body: some View {
        @Bindable var store = store
        ScrollPage {
            PageHeader(title: "Site", subtitle: "Couleurs et polices d'une page web, lues sur ce qu'elle affiche vraiment")

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Adresse du site, par exemple stripe.com", text: $store.siteAddress)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(analyze)
                    Button("Analyser", action: analyze)
                        .buttonStyle(.borderedProminent)
                        .disabled(store.siteLoading || store.siteAddress.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text("La page s'ouvre depuis ton Mac dans un navigateur invisible, sans garder de cookies. Les bandeaux de cookies sont masqués, pas acceptés.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if store.siteLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Chargement de la page et lecture des styles…").foregroundStyle(.secondary)
                }
            }
            if let error = store.siteError, !store.siteLoading {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }

            if let r = store.siteReport, !store.siteLoading {
                report(r)
            }
        }
    }

    // MARK: Résultat

    @ViewBuilder
    private func report(_ r: SiteReport) -> some View {
        HStack(alignment: .top, spacing: 20) {
            // Le premier écran du site, tel qu'il a été analysé.
            VStack(alignment: .leading, spacing: 8) {
                if let img = r.thumbnail ?? r.snapshot {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(SiteAnalyzer.viewport.width / SiteAnalyzer.viewport.height, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
                }
                Text(r.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                HStack(spacing: 12) {
                    Text(r.url.host ?? r.url.absoluteString).font(.caption).foregroundStyle(.secondary)
                    AccentLink("Ouvrir le site") { NSWorkspace.shared.open(r.url) }
                        .font(.caption)
                }
                Text(r.hiddenBanners > 0
                     ? "Premier écran, 1440 × 900 ; \(r.hiddenBanners) bandeau\(r.hiddenBanners > 1 ? "x" : "") de cookies masqué\(r.hiddenBanners > 1 ? "s" : "")"
                     : "Premier écran, 1440 × 900")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .frame(width: 340)

            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle("Couleurs", note: "fond et surfaces : part de l'écran ; texte et accent : lus sur les textes, boutons et liens")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
                        ForEach(r.colors) { c in
                            SwatchLabel(rgb: c.rgb, caption: caption(c), width: 92)
                        }
                    }
                    if let bg = r.background, let tx = r.text {
                        let ratio = CM.contrast(tx, bg)
                        Text("Texte sur fond : \(String(format: "%.1f", ratio).replacingOccurrences(of: ".", with: ",")):1 · \(level(ratio))")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        Button("Ouvrir dans le générateur") { store.replaceGenerator(with: r.colors.map(\.rgb)); store.tool = .generator }
                        if r.accent == nil {
                            Text("Pas d'accent coloré repéré sur les boutons et les liens").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)

        Panel {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle("Polices", note: "lues sur les textes affichés ; titres = h1 à h3 ou texte 1,5 fois plus grand que le texte courant")
                HStack(alignment: .top, spacing: 24) {
                    fontColumn("Titres", r.heading, key: "titres")
                    fontColumn("Texte", r.body, key: "texte")
                }
                HStack(spacing: 12) {
                    Button(applied ? "Appliqué à la page Typo" : "Appliquer à la page Typo") { applyTypo(r) }
                        .disabled(typoFamily(r.heading, "titres") == nil && typoFamily(r.body, "texte") == nil)
                    if applied {
                        AccentLink("Voir la page Typo") { store.tool = .typo }
                    }
                }
            }
        }

        if !r.tokens.isEmpty {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    let prefix = commonPrefix(r.tokens.map(\.name))
                    SectionTitle("Variables CSS du site", note: prefix.count > 2
                                 ? "couleurs déclarées sur :root ; noms sans le préfixe commun \(prefix)"
                                 : "couleurs déclarées sur :root, telles que le site les nomme")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(Array(r.tokens.prefix(40).enumerated()), id: \.offset) { _, t in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 4).fill(t.rgb.color).frame(width: 18, height: 18)
                                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.hairline))
                                Text(prefix.count > 2 ? String(t.name.dropFirst(prefix.count)) : t.name)
                                    .font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                    .help(t.name)
                                Spacer(minLength: 4)
                                Text(t.rgb.hex).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { store.base = t.rgb; store.tool = .color }
                            .colorDrag(t.rgb)
                            .help("Ouvrir \(t.rgb.hex) dans Couleur")
                        }
                    }
                }
            }
        }
    }

    /// Préfixe commun des noms de variables, coupé après le dernier tiret (« --ds-color- »).
    private func commonPrefix(_ names: [String]) -> String {
        guard var p = names.first, names.count > 1 else { return "" }
        for n in names.dropFirst() { while !n.hasPrefix(p) { p.removeLast() } }
        guard let dash = p.lastIndex(of: "-") else { return "" }
        return String(p[...dash])
    }

    private func caption(_ c: SiteColor) -> String {
        guard let s = c.share else { return c.role }
        return "\(c.role) · \(max(1, Int((s * 100).rounded()))) %"
    }

    private func level(_ ratio: Double) -> String {
        ratio >= 7 ? "AAA" : ratio >= 4.5 ? "AA" : ratio >= 3 ? "AA grand texte" : "insuffisant"
    }

    @ViewBuilder
    private func fontColumn(_ role: String, _ f: SiteFont?, key: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(role).font(.caption).foregroundStyle(.secondary)
            if let f {
                Text(f.family)
                    .font(previewFont(f, key: key))
                    .lineLimit(1)
                Group {
                    if let local = f.installed {
                        Text(local == f.family ? "Installée sur ton Mac" : "Installée sur ton Mac : \(local)")
                    } else if let near = store.siteNearest[key] {
                        Text("Absente de ton Mac · la plus proche : \(near)")
                    } else if store.siteMatching {
                        Text("Absente de ton Mac · recherche de la plus proche…")
                    } else if let fb = f.fallback {
                        Text("Absente de ton Mac · aucune ne lui ressemble assez ; police de secours prévue par le site : \(fb)")
                    } else {
                        Text("Absente de ton Mac · aucune police installée ne lui ressemble assez")
                    }
                }
                .font(.callout).foregroundStyle(.secondary)
                Text("Graisses \(f.weights.map(String.init).joined(separator: ", ")) · tailles \(f.sizes.map(px).joined(separator: ", ")) px")
                    .font(.caption).foregroundStyle(.secondary)
                Text(f.stack).font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(2)
            } else {
                Text("Aucune").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func px(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }

    /// Nom affiché dans la police installée (celle du site ou la plus proche), sinon dans la police système.
    private func previewFont(_ f: SiteFont, key: String) -> Font {
        if let fam = typoFamily(f, key) { return Fonts.font(fam, size: 22, weight: f.weights.first ?? 400) }
        return .system(size: 22)
    }

    private func typoFamily(_ f: SiteFont?, _ key: String) -> String? {
        guard let f else { return nil }
        return f.installed ?? store.siteNearest[key] ?? (store.siteMatching ? nil : f.fallback)
    }

    // MARK: Actions

    private func analyze() {
        guard let url = SiteAnalysis.normalize(store.siteAddress) else {
            store.siteError = SiteError.badURL.errorDescription
            return
        }
        store.siteRun += 1
        let run = store.siteRun
        store.siteLoading = true
        store.siteError = nil
        store.siteNearest = [:]
        store.siteMatching = false
        applied = false
        let store = store
        Task { @MainActor in
            do {
                let r = try await SiteAnalyzer().analyze(url)
                guard run == store.siteRun else { return }
                store.siteReport = r
                store.siteLoading = false
                Self.findNearest(r, run: run, store: store)
            } catch {
                guard run == store.siteRun else { return }
                store.siteError = error.localizedDescription
                store.siteLoading = false
            }
        }
    }

    /// Police installée la plus proche, par comparaison des formes sur la capture (même méthode que la recherche par image).
    private static func findNearest(_ r: SiteReport, run: Int, store: Store) {
        guard let img = r.snapshot, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let jobs: [(String, SiteFont)] = [("titres", r.heading), ("texte", r.body)].compactMap { k, f in
            guard let f, f.installed == nil, !f.samples.isEmpty else { return nil }
            return (k, f)
        }
        guard !jobs.isEmpty else { return }
        store.siteMatching = true
        DispatchQueue.global(qos: .userInitiated).async {
            let cands = SiteAnalysis.fontCandidates
            var found: [String: String] = [:]
            for (k, f) in jobs {
                if let fam = SiteAnalysis.nearestInstalled(f, in: cg, candidates: cands) { found[k] = fam }
            }
            DispatchQueue.main.async {
                guard run == store.siteRun else { return }
                store.siteNearest = found
                store.siteMatching = false
            }
        }
    }

    private func applyTypo(_ r: SiteReport) {
        if let h = typoFamily(r.heading, "titres") { store.typo.heading = h }
        if let b = typoFamily(r.body, "texte") { store.typo.body = b }
        if let w = r.heading?.weights.first {
            store.typo.headingWeight = [400, 500, 600, 700].min { abs($0 - w) < abs($1 - w) } ?? 600
        }
        if let s = r.body?.sizes.first, (12...24).contains(s) { store.typo.base = s }
        store.save()
        applied = true
    }
}
