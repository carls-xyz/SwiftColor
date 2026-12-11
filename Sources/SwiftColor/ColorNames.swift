import Foundation

/// Noms de couleurs. La liste principale est meodai/color-names (≈ 32 000 noms, licence MIT),
/// copiée dans le bundle (Resources/colornames.csv) ; les couleurs nommées de CSS servent de secours.
enum ColorNames {
    struct Entry {
        let name: String
        let rgb: RGB
        var hex: String { rgb.hex }
    }

    /// Liste utilisée par l'app.
    static let entries: [Entry] = load()
    /// Vrai si la grande liste a été trouvée dans le bundle (sinon `entries` contient les noms CSS).
    static var usesFullList: Bool { entries.count > css.count }

    private static func load() -> [Entry] {
        if let url = Bundle.main.url(forResource: "colornames", withExtension: "csv"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            var out: [Entry] = []
            out.reserveCapacity(32_100)
            // Format : « name,hex,good name » ; les noms ne contiennent pas de virgule (vérifié au téléchargement).
            for line in text.split(whereSeparator: \.isNewline).dropFirst() {
                let parts = line.split(separator: ",", omittingEmptySubsequences: false)
                guard parts.count >= 2, let c = RGB(hex: String(parts[1])) else { continue }
                out.append(Entry(name: String(parts[0]), rgb: c))
            }
            if !out.isEmpty { return out }
        }
        return css.compactMap { e in RGB(hex: e.hex).map { Entry(name: e.name, rgb: $0) } }
    }

    /// Les couleurs nommées de CSS (CSS Color Module Level 4), sans les synonymes.
    static let css: [(name: String, hex: String)] = [
        ("aliceblue", "#F0F8FF"), ("antiquewhite", "#FAEBD7"), ("aqua", "#00FFFF"), ("aquamarine", "#7FFFD4"),
        ("azure", "#F0FFFF"), ("beige", "#F5F5DC"), ("bisque", "#FFE4C4"), ("black", "#000000"),
        ("blanchedalmond", "#FFEBCD"), ("blue", "#0000FF"), ("blueviolet", "#8A2BE2"), ("brown", "#A52A2A"),
        ("burlywood", "#DEB887"), ("cadetblue", "#5F9EA0"), ("chartreuse", "#7FFF00"), ("chocolate", "#D2691E"),
        ("coral", "#FF7F50"), ("cornflowerblue", "#6495ED"), ("cornsilk", "#FFF8DC"), ("crimson", "#DC143C"),
        ("darkblue", "#00008B"), ("darkcyan", "#008B8B"), ("darkgoldenrod", "#B8860B"), ("darkgray", "#A9A9A9"),
        ("darkgreen", "#006400"), ("darkkhaki", "#BDB76B"), ("darkmagenta", "#8B008B"), ("darkolivegreen", "#556B2F"),
        ("darkorange", "#FF8C00"), ("darkorchid", "#9932CC"), ("darkred", "#8B0000"), ("darksalmon", "#E9967A"),
        ("darkseagreen", "#8FBC8F"), ("darkslateblue", "#483D8B"), ("darkslategray", "#2F4F4F"), ("darkturquoise", "#00CED1"),
        ("darkviolet", "#9400D3"), ("deeppink", "#FF1493"), ("deepskyblue", "#00BFFF"), ("dimgray", "#696969"),
        ("dodgerblue", "#1E90FF"), ("firebrick", "#B22222"), ("floralwhite", "#FFFAF0"), ("forestgreen", "#228B22"),
        ("fuchsia", "#FF00FF"), ("gainsboro", "#DCDCDC"), ("ghostwhite", "#F8F8FF"), ("gold", "#FFD700"),
        ("goldenrod", "#DAA520"), ("gray", "#808080"), ("green", "#008000"), ("greenyellow", "#ADFF2F"),
        ("honeydew", "#F0FFF0"), ("hotpink", "#FF69B4"), ("indianred", "#CD5C5C"), ("indigo", "#4B0082"),
        ("ivory", "#FFFFF0"), ("khaki", "#F0E68C"), ("lavender", "#E6E6FA"), ("lavenderblush", "#FFF0F5"),
        ("lawngreen", "#7CFC00"), ("lemonchiffon", "#FFFACD"), ("lightblue", "#ADD8E6"), ("lightcoral", "#F08080"),
        ("lightcyan", "#E0FFFF"), ("lightgoldenrodyellow", "#FAFAD2"), ("lightgray", "#D3D3D3"), ("lightgreen", "#90EE90"),
        ("lightpink", "#FFB6C1"), ("lightsalmon", "#FFA07A"), ("lightseagreen", "#20B2AA"), ("lightskyblue", "#87CEFA"),
        ("lightslategray", "#778899"), ("lightsteelblue", "#B0C4DE"), ("lightyellow", "#FFFFE0"), ("lime", "#00FF00"),
        ("limegreen", "#32CD32"), ("linen", "#FAF0E6"), ("maroon", "#800000"), ("mediumaquamarine", "#66CDAA"),
        ("mediumblue", "#0000CD"), ("mediumorchid", "#BA55D3"), ("mediumpurple", "#9370DB"), ("mediumseagreen", "#3CB371"),
        ("mediumslateblue", "#7B68EE"), ("mediumspringgreen", "#00FA9A"), ("mediumturquoise", "#48D1CC"), ("mediumvioletred", "#C71585"),
        ("midnightblue", "#191970"), ("mintcream", "#F5FFFA"), ("mistyrose", "#FFE4E1"), ("moccasin", "#FFE4B5"),
        ("navajowhite", "#FFDEAD"), ("navy", "#000080"), ("oldlace", "#FDF5E6"), ("olive", "#808000"),
        ("olivedrab", "#6B8E23"), ("orange", "#FFA500"), ("orangered", "#FF4500"), ("orchid", "#DA70D6"),
        ("palegoldenrod", "#EEE8AA"), ("palegreen", "#98FB98"), ("paleturquoise", "#AFEEEE"), ("palevioletred", "#DB7093"),
        ("papayawhip", "#FFEFD5"), ("peachpuff", "#FFDAB9"), ("peru", "#CD853F"), ("pink", "#FFC0CB"),
        ("plum", "#DDA0DD"), ("powderblue", "#B0E0E6"), ("purple", "#800080"), ("rebeccapurple", "#663399"),
        ("red", "#FF0000"), ("rosybrown", "#BC8F8F"), ("royalblue", "#4169E1"), ("saddlebrown", "#8B4513"),
        ("salmon", "#FA8072"), ("sandybrown", "#F4A460"), ("seagreen", "#2E8B57"), ("seashell", "#FFF5EE"),
        ("sienna", "#A0522D"), ("silver", "#C0C0C0"), ("skyblue", "#87CEEB"), ("slateblue", "#6A5ACD"),
        ("slategray", "#708090"), ("snow", "#FFFAFA"), ("springgreen", "#00FF7F"), ("steelblue", "#4682B4"),
        ("tan", "#D2B48C"), ("teal", "#008080"), ("thistle", "#D8BFD8"), ("tomato", "#FF6347"),
        ("turquoise", "#40E0D0"), ("violet", "#EE82EE"), ("wheat", "#F5DEB3"), ("white", "#FFFFFF"),
        ("whitesmoke", "#F5F5F5"), ("yellow", "#FFFF00"), ("yellowgreen", "#9ACD32")
    ]

    /// Coordonnées OKLab de chaque entrée, en tableaux plats pour une recherche rapide.
    private static let labs: (L: [Float], a: [Float], b: [Float]) = {
        var L = [Float](), A = [Float](), B = [Float]()
        L.reserveCapacity(entries.count); A.reserveCapacity(entries.count); B.reserveCapacity(entries.count)
        for e in entries {
            let o = CM.oklab(e.rgb)
            L.append(Float(o.L)); A.append(Float(o.a)); B.append(Float(o.b))
        }
        return (L, A, B)
    }()

    /// Noms en minuscules sans accents et codes HEX, calculés une fois pour la recherche.
    private static let folded: [String] = entries.map { $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
    private static let hexes: [String] = entries.map(\.hex)

    /// Prépare la liste, les coordonnées et l'index de recherche (à appeler hors du fil principal au lancement).
    static func warmUp() {
        _ = labs
        _ = folded
        _ = hexes
    }

    /// Résultats déjà calculés (code HEX → nom) ; utilisé depuis le fil principal.
    private static var cache: [String: String] = [:]

    /// Nom le plus proche, mesuré dans OKLab.
    static func nearest(_ c: RGB) -> String {
        let key = c.hex
        if let hit = cache[key] { return hit }
        let o = CM.oklab(c)
        let l = Float(o.L), a = Float(o.a), b = Float(o.b)
        var best = 0
        var bd = Float.infinity
        labs.L.withUnsafeBufferPointer { pl in
            labs.a.withUnsafeBufferPointer { pa in
                labs.b.withUnsafeBufferPointer { pb in
                    for i in 0..<pl.count {
                        let dl = pl[i] - l, da = pa[i] - a, db = pb[i] - b
                        let d = dl * dl + da * da + db * db
                        if d < bd { bd = d; best = i }
                    }
                }
            }
        }
        let name = entries.isEmpty ? "?" : entries[best].name
        if cache.count > 5_000 { cache.removeAll() }
        cache[key] = name
        return name
    }

    /// Recherche par nom ou par code, au plus `limit` résultats.
    static func search(_ query: String, limit: Int) -> (results: [Entry], total: Int) {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return (Array(entries.prefix(limit)), entries.count) }
        let needle = q.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        // Un code : seulement si la saisie ressemble à de l'hexadécimal.
        let hexNeedle = q.uppercased()
        let looksHex = hexNeedle.allSatisfy { $0.isHexDigit || $0 == "#" }
        var results: [Entry] = []
        var total = 0
        for i in entries.indices where folded[i].contains(needle) || (looksHex && hexes[i].contains(hexNeedle)) {
            total += 1
            if results.count < limit { results.append(entries[i]) }
        }
        return (results, total)
    }
}
