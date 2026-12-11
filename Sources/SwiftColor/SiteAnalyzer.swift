import AppKit
import WebKit

// MARK: Données brutes lues dans la page

/// Un morceau de texte affiché, tel que la page le dessine.
struct SiteText: Codable, Equatable {
    var family: String      // première police de la pile CSS, sans guillemets
    var stack: String       // pile complète
    var size: Double        // px
    var weight: Int
    var color: [Int]        // r, g, b
    var chars: Int
    var tag: String         // balise du parent (h1, p, a…)
    var sample: String      // début du texte, pour comparer les formes
    var rect: [Double]      // x, y, l, h dans la fenêtre (px CSS)
    var loaded: Bool        // la police web est chargée
    var gradient: Bool? = nil   // texte en dégradé (couleur = premier arrêt du dégradé)
}

/// Un bouton ou un lien : son fond et son texte, pour repérer l'accent.
struct SiteControl: Codable, Equatable {
    var bg: [Int]?
    var fg: [Int]?
    var area: Double
    /// Cadre dans la fenêtre (px CSS) : sa couleur réelle est relue sur la capture.
    var rect: [Double]? = nil
    /// Contient une image ou une vidéo (carte, vignette) : sa couleur sur la capture n'est pas celle d'un bouton.
    var media: Bool? = nil
}

struct SiteToken: Codable, Equatable {
    var name: String
    var color: [Int]
}

struct SiteRaw: Codable, Equatable {
    var title: String
    var url: String
    var texts: [SiteText]
    var controls: [SiteControl]
    var tokens: [SiteToken]
    var themeColor: [Int]?
    var hidden: Int         // bandeaux (cookies…) masqués avant la capture
}

// MARK: Résultat

/// Une ligne de texte de la capture, pour comparer les formes avec les polices du Mac.
struct SiteSample: Equatable {
    var text: String
    var rect: [Double]
}

struct SiteFont: Equatable {
    var family: String
    var stack: String
    /// Famille installée sur le Mac qui porte ce nom, s'il y en a une.
    var installed: String?
    /// Première police de secours de la pile CSS installée sur le Mac (celle que le site a prévue à défaut).
    var fallback: String?
    var weights: [Int]
    var sizes: [Double]
    var loaded: Bool
    /// Jusqu'à 4 lignes du premier écran, de la plus grande à la plus petite.
    var samples: [SiteSample]
}

struct SiteColor: Identifiable, Equatable {
    var rgb: RGB
    var role: String
    /// Part de l'écran ou du texte, de 0 à 1 (nil quand elle n'a pas de sens, pour l'accent par exemple).
    var share: Double?
    var id: String { role + rgb.hex }
}

struct SiteReport {
    var title: String
    var url: URL
    var colors: [SiteColor]
    var background: RGB?
    var text: RGB?
    var accent: RGB?
    var heading: SiteFont?
    var body: SiteFont?
    var tokens: [(name: String, rgb: RGB)]
    var snapshot: NSImage?
    /// Capture réduite pour l'affichage (la capture entière sert à l'analyse).
    var thumbnail: NSImage?
    var hiddenBanners: Int
}

// MARK: Analyse

enum SiteError: LocalizedError {
    case badURL, load(String), timeout, empty

    var errorDescription: String? {
        switch self {
        case .badURL: return "Cette adresse n'est pas valide."
        case .load(let m): return "La page n'a pas pu être chargée : \(m)"
        case .timeout: return "La page met trop de temps à se charger (plus de 25 secondes)."
        case .empty: return "La page ne contient aucun texte lisible : elle est peut-être bloquée pour les navigateurs automatisés."
        }
    }
}

enum SiteAnalysis {
    /// Ajoute https:// si besoin.
    static func normalize(_ input: String) -> URL? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") { s = "https://" + s }
        guard let url = URL(string: s), let host = url.host, host.contains(".") else { return nil }
        return url
    }

    static func rgb(_ a: [Int]?) -> RGB? {
        guard let a, a.count >= 3 else { return nil }
        return RGB(Double(a[0]), Double(a[1]), Double(a[2]))
    }

    /// Nom de famille comparable : minuscules, sans espaces ni tirets.
    static func key(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static let systemNames: Set<String> = ["applesystem", "systemui", "blinkmacsystemfont", "sfprotext", "sfprodisplay", "sfpro", "uisansserif"]

    /// Famille installée correspondant à une police du site : même nom, ou police système du Mac.
    static func installedFamily(for family: String, stack: String) -> String? {
        let all = Fonts.families.map(\.name)
        func find(_ name: String) -> String? {
            let k = key(name)
            if systemNames.contains(k) { return all.first { key($0) == "sfpro" } ?? all.first { $0 == "Helvetica Neue" } }
            return all.first { key($0) == k }
        }
        return find(family)
    }

    /// Première police installée de la pile CSS, après la police principale (les familles génériques sont ignorées).
    static func fallbackFamily(_ stack: String) -> String? {
        let names = stack.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }
        let generic: Set<String> = ["serif", "sansserif", "monospace", "cursive", "fantasy", "uiserif", "uimonospace", "uirounded", "emoji", "math", "fangsong"]
        for n in names.dropFirst() where !generic.contains(key(n)) {
            if let f = installedFamily(for: n, stack: stack) { return f }
        }
        return nil
    }

    /// Regroupe les morceaux de texte en une police (titres ou texte courant).
    static func font(from texts: [SiteText], weight: (SiteText) -> Double) -> SiteFont? {
        var byFamily: [String: [SiteText]] = [:]
        for t in texts where !t.family.isEmpty { byFamily[t.family, default: []].append(t) }
        guard let best = byFamily.max(by: { a, b in a.value.map(weight).reduce(0, +) < b.value.map(weight).reduce(0, +) }) else { return nil }
        let items = best.value
        func ranked<T: Hashable>(_ f: (SiteText) -> T) -> [T] {
            var w: [T: Double] = [:]
            for t in items { w[f(t), default: 0] += weight(t) }
            return w.sorted { $0.value > $1.value }.map(\.key)
        }
        // Exemples de texte du premier écran, les plus grands d'abord, pour comparer les formes s'il faut une police proche.
        let samples = items.filter { $0.sample.count >= 4 && $0.rect.count == 4 && $0.rect[1] >= 0 && $0.rect[1] + $0.rect[3] <= SiteAnalyzer.viewport.height }
            .sorted { $0.size * Double(min($0.sample.count, 30)) > $1.size * Double(min($1.sample.count, 30)) }
            .prefix(4)
            .map { SiteSample(text: $0.sample, rect: $0.rect) }
        return SiteFont(
            family: best.key,
            stack: items.first?.stack ?? best.key,
            installed: installedFamily(for: best.key, stack: items.first?.stack ?? ""),
            fallback: fallbackFamily(items.first?.stack ?? ""),
            weights: Array(ranked { $0.weight }.prefix(3)),
            sizes: Array(ranked { ($0.size * 2).rounded() / 2 }.prefix(4)),
            loaded: items.contains { $0.loaded },
            samples: Array(samples)
        )
    }

    /// Titres et texte courant. Un titre : h1–h3, ou un texte au moins 1,5 fois plus grand que le texte courant.
    static func fonts(_ texts: [SiteText]) -> (heading: SiteFont?, body: SiteFont?) {
        let byChars = texts.sorted { $0.size < $1.size }
        // Taille du texte courant : la taille qui porte le plus de caractères.
        var sizeWeight: [Double: Int] = [:]
        for t in byChars { sizeWeight[t.size.rounded(), default: 0] += t.chars }
        let bodySize = sizeWeight.max { $0.value < $1.value }?.key ?? 16
        let isHeading: (SiteText) -> Bool = { ["h1", "h2", "h3"].contains($0.tag) || $0.size >= bodySize * 1.5 }
        let headings = texts.filter(isHeading)
        let bodies = texts.filter { !isHeading($0) }
        let body = font(from: bodies) { Double($0.chars) }
        let heading = font(from: headings) { Double(min($0.chars, 80)) * $0.size } ?? body
        return (heading, body)
    }

    /// Couleur du texte courant : celle qui porte le plus de caractères (pondérés par la taille).
    static func textColor(_ texts: [SiteText]) -> RGB? {
        var w: [String: (RGB, Double)] = [:]
        for t in texts { if let c = rgb(t.color) { w[c.hex, default: (c, 0)].1 += Double(t.chars) * t.size } }
        return w.values.max { $0.1 < $1.1 }?.0
    }

    /// Accent : la couleur colorée la plus présente sur les boutons et les liens,
    /// différente du fond et du texte. À défaut, la couleur de thème déclarée par la page.
    static func accent(_ controls: [SiteControl], headings texts: [SiteText] = [], background: RGB?, text: RGB?, theme: RGB?) -> RGB? {
        var w: [String: (RGB, Double)] = [:]
        for c in controls {
            if let bg = rgb(c.bg) { w[bg.hex, default: (bg, 0)].1 += c.area }
            if let fg = rgb(c.fg) { w[fg.hex, default: (fg, 0)].1 += c.area * 0.25 }
        }
        // Mot mis en couleur dans un titre (souvent la couleur de marque) : ne sert que si aucun bouton ni lien n'est coloré.
        var titled: [String: (RGB, Double)] = [:]
        for t in texts where ["h1", "h2", "h3"].contains(t.tag) || t.gradient == true {
            if let c = rgb(t.color) { titled[c.hex, default: (c, 0)].1 += Double(t.chars) * t.size }
        }
        let distinct: (RGB) -> Bool = { c in
            [background, text].compactMap { $0 }.allSatisfy { Generator.distance($0, c) > 0.1 }
        }
        let colored = w.values.filter { CM.oklch($0.0).C >= 0.06 && distinct($0.0) }
        if let best = colored.max(by: { $0.1 < $1.1 }) { return best.0 }
        if let best = titled.values.filter({ CM.oklch($0.0).C >= 0.06 && distinct($0.0) }).max(by: { $0.1 < $1.1 }) { return best.0 }
        if let theme, CM.oklch(theme).C >= 0.06, distinct(theme) { return theme }
        return nil
    }

    /// Couleur qui remplit vraiment un bouton sur la capture (fond, pseudo-élément, image… peu importe comment il est dessiné) :
    /// la teinte la plus fréquente à l'intérieur de son cadre. Seulement pour un bouton entièrement dans le premier écran.
    static func observedFill(_ c: SiteControl, in p: Pixels) -> RGB? {
        // Un bouton : sans image, et pas plus grand qu'un bouton (une carte cliquable n'en est pas un).
        guard c.media != true, let r = c.rect, r.count == 4, r[2] >= 24, r[3] >= 16, r[2] <= 480, r[3] <= 120, r[0] >= 0, r[1] >= 0,
              r[0] + r[2] <= SiteAnalyzer.viewport.width, r[1] + r[3] <= SiteAnalyzer.viewport.height else { return nil }
        let k = Double(p.w) / SiteAnalyzer.viewport.width
        // Intérieur du cadre, en retrait des bords arrondis.
        let x0 = Int((r[0] + r[2] * 0.15) * k), x1 = Int((r[0] + r[2] * 0.85) * k)
        let y0 = Int((r[1] + r[3] * 0.2) * k), y1 = Int((r[1] + r[3] * 0.8) * k)
        guard x1 > x0, y1 > y0, x1 <= p.w, y1 <= p.h else { return nil }
        // Pixels de l'intérieur, regroupés en 3 couleurs : un fond en dégradé reste un seul groupe,
        // le texte et l'icône forment les autres.
        var px: [RGB] = []
        let step = max(1, Int(sqrt(Double((x1 - x0) * (y1 - y0)) / 40)))
        for y in stride(from: y0, to: y1, by: step) {
            for x in stride(from: x0, to: x1, by: step) { px.append(p.color(x: x, y: y)) }
        }
        // Les groupes proches (deux moitiés d'un même dégradé) sont fusionnés, couleur moyenne pondérée.
        var groups: [(color: RGB, count: Int)] = []
        for g in Extract.kmeans(px, k: 3, iters: 8) {
            if let i = groups.firstIndex(where: { Generator.distance($0.color, g.color) < 0.2 }) {
                let a = groups[i], n = Double(a.count + g.count)
                let mix = RGB((a.color.r * Double(a.count) + g.color.r * Double(g.count)) / n,
                              (a.color.g * Double(a.count) + g.color.g * Double(g.count)) / n,
                              (a.color.b * Double(a.count) + g.color.b * Double(g.count)) / n)
                groups[i] = (mix, a.count + g.count)
            } else {
                groups.append(g)
            }
        }
        // Il faut une couleur franche : au moins 35 % de l'intérieur.
        guard let top = groups.max(by: { $0.count < $1.count }), !px.isEmpty, Double(top.count) / Double(px.count) >= 0.35 else { return nil }
        let fill = top.color

        // Un vrai bouton s'arrête à ses bords : si la même couleur continue tout autour, c'est le fond ou
        // une illustration derrière un lien transparent, pas la couleur du bouton.
        let m = max(2, Int(6 * k))
        var same = 0, ring = 0
        func probe(_ x: Int, _ y: Int) {
            guard x >= 0, y >= 0, x < p.w, y < p.h else { return }
            ring += 1
            if Extract.d2(p.color(x: x, y: y), fill) < 28 * 28 { same += 1 }
        }
        let ox0 = Int(r[0] * k) - m, ox1 = Int((r[0] + r[2]) * k) + m
        let oy0 = Int(r[1] * k) - m, oy1 = Int((r[1] + r[3]) * k) + m
        for x in stride(from: ox0, through: ox1, by: 2) { probe(x, oy0); probe(x, oy1) }
        for y in stride(from: oy0, through: oy1, by: 2) { probe(ox0, y); probe(ox1, y) }
        guard ring > 0, Double(same) / Double(ring) < 0.4 else { return nil }
        return fill
    }

    /// Couleurs dominantes de la capture (part de surface), par k-means.
    static func screenColors(_ image: NSImage) -> [(RGB, Double)] {
        guard let p = Pixels.load(image, maxSide: 360) else { return [] }
        let total = p.w * p.h
        let step = max(1, total / 30000)
        var px: [RGB] = []
        var i = 0
        while i < total { px.append(p.color(x: i % p.w, y: i / p.w)); i += step }
        let clusters = Extract.kmeans(px, k: 8)
        let n = Double(px.count)
        return clusters.map { ($0.color, Double($0.count) / n) }
    }

    /// Polices à comparer, construites une seule fois (plusieurs centaines de polices à charger).
    static let fontCandidates: [FontCandidate] = FontMatch.candidates()

    /// Police installée la plus proche d'une police absente, par comparaison des formes sur la capture.
    /// Plusieurs lignes : une ligne encore en cours d'apparition sur la capture ne donne rien.
    /// Les scores de chaque famille sont moyennés ; seule une ressemblance nette (0,6) est retenue. Hors du fil principal.
    static func nearestInstalled(_ f: SiteFont, in cg: CGImage, candidates: [FontCandidate], minimum: Double = 0.6) -> String? {
        let scale = Double(cg.width) / SiteAnalyzer.viewport.width
        // Un site latin : polices latines de texte seulement (ni écritures indiennes ou asiatiques, ni manuscrites).
        // Ni variante arrondie, étroite ou d'affichage, sauf si la police du site en est une elle-même.
        let variants = ["rounded", "narrow", "condensed", "compressed", "black", "smallcaps", "inline", "poster", "stencil"]
        let wanted = key(f.family)
        let allowed = Set(Fonts.families.filter { fam in
            guard fam.latinFirst, fam.style != .script else { return false }
            let k = key(fam.name)
            return !variants.contains { k.contains($0) && !wanted.contains($0) }
        }.map(\.name))
        let candidates = candidates.filter { allowed.contains($0.family) }
        var total: [String: (sum: Double, n: Int)] = [:]
        for s in f.samples where s.rect.count == 4 {
            let pad = 3.0
            let rect = CGRect(x: (s.rect[0] - pad) * scale, y: (s.rect[1] - pad) * scale,
                              width: (s.rect[2] + pad * 2) * scale, height: (s.rect[3] + pad * 2) * scale)
                .intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            guard !rect.isEmpty, let crop = cg.cropping(to: rect.integral) else { continue }
            for m in FontMatch.match(crop: crop, text: s.text, candidates: candidates, top: 8) {
                total[m.family, default: (0, 0)].sum += m.score
                total[m.family, default: (0, 0)].n += 1
            }
        }
        let best = total.map { (family: $0.key, score: $0.value.sum / Double(max($0.value.n, 1)), n: $0.value.n) }
            .max { a, b in a.n != b.n ? a.n < b.n : a.score < b.score }
        guard let best, best.score >= minimum else { return nil }
        return best.family
    }

    /// Assemble le rapport à partir des données brutes et de la capture.
    static func report(raw: SiteRaw, snapshot: NSImage?, url: URL) -> SiteReport {
        let screen = snapshot.map(screenColors) ?? []
        let background = screen.first?.0
        let text = textColor(raw.texts)
        let pixels = snapshot.flatMap { Pixels.load($0, maxSide: Int(SiteAnalyzer.viewport.width)) }
        let controls = raw.controls.map { c -> SiteControl in
            var c = c
            if let pixels, let seen = observedFill(c, in: pixels), let bg = background, Generator.distance(seen, bg) > 0.1 {
                c.bg = [Int(seen.r), Int(seen.g), Int(seen.b)]
            }
            return c
        }
        let accent = accent(controls, headings: raw.texts, background: background, text: text, theme: rgb(raw.themeColor))
        let f = fonts(raw.texts)

        // Palette : fond, autres surfaces de la capture (au moins 3 % de l'écran), texte, accent.
        var colors: [SiteColor] = []
        func add(_ c: RGB, _ role: String, _ share: Double?) {
            guard !colors.contains(where: { Generator.distance($0.rgb, c) < 0.07 }) else { return }
            colors.append(SiteColor(rgb: c, role: role, share: share))
        }
        if let background { add(background, "Fond", screen.first?.1) }
        if let text { add(text, "Texte", nil) }
        if let accent { add(accent, "Accent", nil) }
        for (c, share) in screen.dropFirst() where share >= 0.03 { add(c, "Surface", share) }
        colors = Array(colors.prefix(8))

        return SiteReport(
            title: raw.title.isEmpty ? (url.host ?? url.absoluteString) : raw.title,
            url: URL(string: raw.url) ?? url,
            colors: colors,
            background: background,
            text: text,
            accent: accent,
            heading: f.heading,
            body: f.body,
            tokens: raw.tokens.compactMap { t in rgb(t.color).map { (t.name, $0) } },
            snapshot: snapshot,
            thumbnail: snapshot?.displayCopy(maxSide: 900),
            hiddenBanners: raw.hidden
        )
    }
}

// MARK: Navigateur invisible

/// Charge la page dans un WKWebView hors écran (1440 × 900), attend les polices, lit les styles affichés et fait une capture.
@MainActor
final class SiteAnalyzer: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var window: NSWindow?
    private var loadContinuation: CheckedContinuation<Void, Error>?

    nonisolated static let viewport = CGSize(width: 1440, height: 900)

    func analyze(_ url: URL) async throws -> SiteReport {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()     // aucun cookie gardé entre deux analyses
        let web = WKWebView(frame: CGRect(origin: .zero, size: Self.viewport), configuration: config)
        web.navigationDelegate = self
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        // Fenêtre sans bord placée hors de l'écran : WebKit ne dessine (et ne capture) qu'une vue dans une fenêtre.
        let win = NSWindow(contentRect: CGRect(x: -30000, y: -30000, width: Self.viewport.width, height: Self.viewport.height),
                           styleMask: .borderless, backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.ignoresMouseEvents = true
        win.contentView = web
        win.orderFrontRegardless()
        webView = web
        window = win
        defer { cleanUp() }

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                try await withCheckedThrowingContinuation { cont in
                    self.loadContinuation = cont
                    web.load(URLRequest(url: url, timeoutInterval: 25))
                }
            }
            group.addTask {
                try await Task.sleep(for: .seconds(25))
                throw SiteError.timeout
            }
            try await group.next()
            group.cancelAll()
        }

        // Laisser le JavaScript de la page s'installer (sites qui se construisent après le chargement) :
        // au moins 0,9 s pour les animations d'entrée, puis jusqu'à ce que le contenu ne bouge plus (1,8 s au plus).
        try await Task.sleep(for: .milliseconds(600))
        var last = -1
        for _ in 0..<4 {
            try await Task.sleep(for: .milliseconds(300))
            let n = (try? await web.evaluateJavaScript("document.body ? document.body.innerText.length + document.images.length : 0")) as? Int ?? 0
            if n == last, n > 0 { break }
            last = n
        }
        let json = try await web.callAsyncJavaScript(Self.script, arguments: [:], in: nil, contentWorld: .page)
        guard let s = json as? String, let data = s.data(using: .utf8) else { throw SiteError.empty }
        let raw = try JSONDecoder().decode(SiteRaw.self, from: data)
        guard !raw.texts.isEmpty else { throw SiteError.empty }

        let snapConfig = WKSnapshotConfiguration()
        snapConfig.rect = CGRect(origin: .zero, size: Self.viewport)
        snapConfig.afterScreenUpdates = true
        let snapshot = try? await web.takeSnapshot(configuration: snapConfig)
        return SiteAnalysis.report(raw: raw, snapshot: snapshot, url: url)
    }

    private func cleanUp() {
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
        webView = nil
    }

    private func finish(_ error: Error?) {
        guard let c = loadContinuation else { return }
        loadContinuation = nil
        if let error { c.resume(throwing: SiteError.load(error.localizedDescription)) } else { c.resume() }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { finish(nil) }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finish(error) }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finish(error) }
    }

    /// Lecture des styles réellement appliqués. Les couleurs passent par un canvas pour obtenir du sRGB
    /// quelle que soit leur écriture CSS (rgb, hsl, oklch, color()…).
    static let script = #"""
    const cv = document.createElement('canvas'); cv.width = cv.height = 1;
    const cx = cv.getContext('2d', { willReadFrequently: true });
    const memo = new Map();
    // Couleurs d'un dégradé CSS, dans l'ordre.
    const stops = (img) => (img && img !== 'none'
      ? (img.match(/(rgba?|hsla?|oklch|oklab|lab|lch|color)\([^()]*\)|#[0-9a-f]{3,8}\b/gi) || []).map(c => rgb(c)).filter(Boolean)
      : []);
    const rgb = (c) => {
      if (!c) return null;
      if (memo.has(c)) return memo.get(c);
      cx.clearRect(0, 0, 1, 1);
      cx.fillStyle = 'rgba(0,0,0,0)';
      cx.fillStyle = c;
      cx.fillRect(0, 0, 1, 1);
      const d = cx.getImageData(0, 0, 1, 1).data;
      const r = d[3] < 160 ? null : [d[0], d[1], d[2]];
      memo.set(c, r);
      return r;
    };

    // Bandeaux fixes de cookies ou de consentement : masqués (pas acceptés) pour ne pas fausser la capture.
    let hidden = 0;
    for (const el of document.querySelectorAll('body *')) {
      const st = getComputedStyle(el);
      if (st.position !== 'fixed' && st.position !== 'sticky') continue;
      const t = (el.innerText || '').slice(0, 2000);
      if (/cookie|consent|consentement|rgpd|gdpr|confidentialit|privacy/i.test(t) && t.length < 2000) {
        el.style.setProperty('display', 'none', 'important'); hidden++;
      }
    }
    if (document.documentElement.style.overflow === 'hidden') document.documentElement.style.overflow = '';
    if (document.body && document.body.style.overflow === 'hidden') document.body.style.overflow = '';

    await document.fonts.ready;
    const limit = innerHeight * 3;
    // Visible pour de vrai : un parent transparent ou masqué (menus déroulants fermés) cache aussi l'élément.
    const visible = (el, st) => {
      if (st.visibility === 'hidden' || st.display === 'none' || parseFloat(st.opacity) <= 0.05) return false;
      if (el.checkVisibility) return el.checkVisibility({ visibilityProperty: true, contentVisibilityAuto: true });
      return true;
    };
    const onScreen = (r) => r.width >= 1 && r.height >= 1 && r.top < limit && r.bottom > 0 && r.left < innerWidth && r.right > 0;
    // Un parent transparent cache l'élément : menu déroulant fermé… ou contenu qui apparaît en fondu.
    // Dans le premier écran, on regarde ce qui est réellement dessiné à cet endroit (un menu fermé ne reçoit pas
    // les clics). Plus bas, impossible de le vérifier : écarté (carrousels aux couches superposées, maquettes…).
    const fadedOut = (el) => {
      for (let a = el, i = 0; a && i < 30; a = a.parentElement, i++) {
        if (parseFloat(getComputedStyle(a).opacity) <= 0.05) return true;
      }
      return false;
    };
    const reallyShown = (el, r) => {
      if (!fadedOut(el)) return true;
      if (r.top < 0 || r.bottom > innerHeight) return false;
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return !!hit && (el.contains(hit) || hit.contains(el));
    };

    const texts = [];
    const walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
    let node, count = 0;
    while ((node = walker.nextNode()) && count < 2500) {
      const s = node.textContent.replace(/\s+/g, ' ').trim();
      if (s.length < 2) continue;
      const el = node.parentElement;
      if (!el || ['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE'].includes(el.tagName)) continue;
      const st = getComputedStyle(el);
      if (!visible(el, st)) continue;
      const box = el.getBoundingClientRect();
      if (box.width <= 2 || box.height <= 2) continue;   // texte réservé aux lecteurs d'écran
      const range = document.createRange(); range.selectNodeContents(node);
      const r = range.getBoundingClientRect();
      if (!onScreen(r) || !reallyShown(el, r)) continue;
      let color = rgb(st.color), gradient = false;
      // Texte en dégradé : couleur transparente, fond découpé sur les lettres.
      if (!color && (st.webkitBackgroundClip === 'text' || st.backgroundClip === 'text')) {
        color = stops(st.backgroundImage)[0] || null;
        gradient = !!color;
      }
      if (!color) continue;
      const fam = st.fontFamily.split(',')[0].trim().replace(/^["']|["']$/g, '');
      const size = parseFloat(st.fontSize);
      let loaded = false;
      try { loaded = document.fonts.check(`${st.fontWeight} ${size}px "${fam}"`); } catch (e) {}
      const heading = el.closest('h1,h2,h3');
      texts.push({ family: fam, stack: st.fontFamily, size, weight: parseInt(st.fontWeight) || 400, color,
                   chars: s.length, tag: heading ? heading.tagName.toLowerCase() : el.tagName.toLowerCase(),
                   // Exemple utilisable pour comparer les formes : une seule ligne, texte entier (le cadre couvre tout le nœud).
                   sample: (s.length <= 40 && r.height < size * 1.7) ? s : '',
                   rect: [r.left, r.top, r.width, r.height], loaded, gradient });
      count++;
    }

    // Fond d'un bouton : le sien, sinon un pseudo-élément ou un enfant qui le dessine, dégradés compris.
    const fill = (st) => rgb(st.backgroundColor) || stops(st.backgroundImage)[0] || null;
    const controlBackground = (el, st) => {
      let c = fill(st) || fill(getComputedStyle(el, '::before')) || fill(getComputedStyle(el, '::after'));
      if (c) return c;
      let i = 0;
      for (const d of el.querySelectorAll('*')) {
        if (++i > 15) break;
        const r = d.getBoundingClientRect();
        if (r.width * r.height < 0.5 * el.getBoundingClientRect().width * el.getBoundingClientRect().height) continue;
        c = fill(getComputedStyle(d));
        if (c) return c;
      }
      return null;
    };

    const controls = [];
    for (const el of document.querySelectorAll('a, button, [role=button], input[type=submit], input[type=button]')) {
      const r = el.getBoundingClientRect();
      if (!onScreen(r) || r.width < 2 || r.height < 2) continue;
      const st = getComputedStyle(el);
      if (!visible(el, st)) continue;
      const media = !!el.querySelector('img, picture, video, canvas, svg image') || /url\(/.test(st.backgroundImage);
      controls.push({ bg: controlBackground(el, st), fg: rgb(st.color), area: r.width * r.height,
                      rect: [r.left, r.top, r.width, r.height], media });
      if (controls.length > 600) break;
    }

    // Variables CSS de couleur déclarées sur :root (les « design tokens » du site), quand la feuille est lisible.
    const tokens = [];
    const rootStyle = getComputedStyle(document.documentElement);
    const names = new Set();
    for (const sheet of document.styleSheets) {
      let rules; try { rules = sheet.cssRules; } catch (e) { continue; }
      for (const rule of rules) {
        if (!rule.style || !/(^|,)\s*(:root|html)\s*(,|$)/.test(rule.selectorText || '')) continue;
        for (const p of rule.style) if (p.startsWith('--')) names.add(p);
      }
    }
    for (const n of names) {
      const v = rootStyle.getPropertyValue(n).trim();
      if (!v || v.length > 60) continue;
      const c = rgb(v);
      if (c) tokens.push({ name: n, color: c });
      if (tokens.length >= 40) break;
    }

    const meta = document.querySelector('meta[name="theme-color"]');
    return JSON.stringify({ title: document.title || '', url: location.href, texts, controls, tokens,
                            themeColor: meta ? rgb(meta.content) : null, hidden });
    """#
}
