import AppKit
import SwiftUI

enum ExportKind: String, CaseIterable, Identifiable {
    case css, scss, tailwind, gradient, json, swift, kotlin, svg, gpl, hexList, ase, clr, png

    var id: String { rawValue }

    var title: String {
        switch self {
        case .css: return "CSS (variables)"
        case .scss: return "SCSS"
        case .tailwind: return "Tailwind v4 (@theme)"
        case .gradient: return "Dégradé CSS"
        case .json: return "JSON"
        case .swift: return "SwiftUI"
        case .kotlin: return "Android (Kotlin)"
        case .svg: return "SVG"
        case .gpl: return "GIMP, Inkscape (.gpl)"
        case .hexList: return "Liste de codes HEX"
        case .ase: return "Adobe (.ase)"
        case .clr: return "Palette macOS (.clr)"
        case .png: return "Image PNG"
        }
    }

    var ext: String {
        switch self {
        case .css, .tailwind, .gradient: return "css"
        case .scss: return "scss"
        case .json: return "json"
        case .swift: return "swift"
        case .kotlin: return "kt"
        case .svg: return "svg"
        case .gpl: return "gpl"
        case .hexList: return "txt"
        case .ase: return "ase"
        case .clr: return "clr"
        case .png: return "png"
        }
    }

    var isText: Bool { self != .ase && self != .png && self != .clr }

    var detail: String {
        switch self {
        case .ase: return "Fichier Adobe Swatch Exchange, à importer dans Illustrator, Photoshop ou InDesign. Chaque couleur y est nommée."
        case .png: return "Image de 1200 × 600 px avec chaque couleur, son code et son nom."
        case .clr: return "Liste de couleurs macOS : elle apparaît dans le sélecteur de couleurs du système (onglet Palettes), dans Pages, Keynote, Xcode et toute app qui l'utilise. « Ajouter au sélecteur » l'installe directement."
        default: return ""
        }
    }
}

enum Export {
    /// Codes d'une couleur pour différents langages.
    static func formats(_ c: RGB) -> [(String, String)] {
        let r = Int(c.r.rounded()), g = Int(c.g.rounded()), b = Int(c.b.rounded())
        let h = CM.hsl(c)
        let f = { (v: Int) in String(format: "%.2f", Double(v) / 255) }
        let hex6 = String(c.hex.dropFirst())
        return [
            ("CSS", "rgb(\(r) \(g) \(b))"),
            ("CSS hsl", String(format: "hsl(%.0f %.0f%% %.0f%%)", h.h, h.s, h.l)),
            ("SwiftUI", "Color(red: \(f(r)), green: \(f(g)), blue: \(f(b)))"),
            ("AppKit", "NSColor(srgbRed: \(f(r)), green: \(f(g)), blue: \(f(b)), alpha: 1)"),
            ("Android", "Color(0xFF\(hex6))"),
            ("Java", "new Color(\(r), \(g), \(b))"),
            ("C#", "Color.FromArgb(255, \(r), \(g), \(b))")
        ]
    }

    /// Valeurs dans les différents espaces de couleur.
    static func values(_ c: RGB) -> [(String, String)] {
        let r = Int(c.r.rounded()), g = Int(c.g.rounded()), b = Int(c.b.rounded())
        let hsl = CM.hsl(c), hsb = CM.hsb(c), k = CM.cmyk(c), lch = CM.oklch(c)
        return [
            ("HEX", c.hex),
            ("RVB", "\(r), \(g), \(b)"),
            ("TSL", String(format: "%.0f°, %.0f %%, %.0f %%", hsl.h, hsl.s, hsl.l)),
            ("TSV", String(format: "%.0f°, %.0f %%, %.0f %%", hsb.h, hsb.s, hsb.b)),
            ("CMJN", String(format: "%.0f, %.0f, %.0f, %.0f", k.c, k.m, k.y, k.k)),
            ("OKLCH", String(format: "oklch(%.3f %.3f %.1f)", lch.L, lch.C, lch.h))
        ]
    }

    /// Identifiant de code : minuscules ASCII et tirets (« Blue Coal » → « blue-coal », « À l’Orange » → « a-l-orange »).
    static func slug(_ s: String, fallback: String = "couleur") -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let parts = folded.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map { String($0).lowercased() }
        return parts.isEmpty ? fallback : parts.joined(separator: "-")
    }

    /// Un nom par couleur, tiré du nom le plus proche, sans doublon :
    /// `slug` pour le code (« blue-coal-2 »), `label` lisible pour les fichiers (« Blue Coal 2 »).
    static func named(_ colors: [RGB]) -> [(slug: String, label: String, rgb: RGB)] {
        var used = Set<String>()
        return colors.map { c in
            let name = ColorNames.nearest(c)
            let base = slug(name)
            var s = base, label = name, n = 1
            while used.contains(s) { n += 1; s = "\(base)-\(n)"; label = "\(name) \(n)" }
            used.insert(s)
            return (s, label, c)
        }
    }

    /// « blue-coal » → « BlueCoal » ; préfixe « C » si l'identifiant commencerait par un chiffre.
    private static func pascal(_ s: String) -> String {
        let p = s.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return p.first?.isNumber == true ? "C" + p : p
    }

    static func fileBase(_ title: String) -> String { slug(title, fallback: "palette") }

    static func text(_ kind: ExportKind, _ colors: [RGB]) -> String {
        let items = named(colors)
        let ints = { (c: RGB) in (Int(c.r.rounded()), Int(c.g.rounded()), Int(c.b.rounded())) }
        switch kind {
        case .css:
            return ":root {\n" + items.map { "  --\($0.slug): \($0.rgb.hex);" }.joined(separator: "\n") + "\n}"
        case .scss:
            // Une variable Sass ne peut pas commencer par un chiffre.
            return items.map { "$\($0.slug.first?.isNumber == true ? "c-" : "")\($0.slug): \($0.rgb.hex);" }.joined(separator: "\n")
        case .tailwind:
            return "@theme {\n" + items.map { "  --color-\($0.slug): \($0.rgb.hex);" }.joined(separator: "\n") + "\n}"
        case .gradient:
            let n = colors.count
            let stops = colors.enumerated().map { i, c in
                "\(c.hex) \(n == 1 ? 0 : Int((Double(i) / Double(n - 1) * 100).rounded()))%"
            }
            return "background: linear-gradient(90deg, \(stops.joined(separator: ", ")));"
        case .json:
            let json = { (s: String) in s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
            return "[\n" + items.map {
                "  { \"name\": \"\(json($0.label))\", \"slug\": \"\($0.slug)\", \"hex\": \"\($0.rgb.hex)\" }"
            }.joined(separator: ",\n") + "\n]"
        case .swift:
            let lines = items.map { item -> String in
                let v = [item.rgb.r, item.rgb.g, item.rgb.b].map { String(format: "%.3f", $0 / 255) }
                return "    static let palette\(pascal(item.slug)) = Color(red: \(v[0]), green: \(v[1]), blue: \(v[2]))  // \(item.label)"
            }
            return "import SwiftUI\n\nextension Color {\n" + lines.joined(separator: "\n") + "\n}"
        case .kotlin:
            return "import androidx.compose.ui.graphics.Color\n\n" + items.map {
                "val \(pascal($0.slug)) = Color(0xFF\($0.rgb.hex.dropFirst()))  // \($0.label)"
            }.joined(separator: "\n")
        case .svg:
            let w = 100
            let rects = colors.enumerated().map { i, c in
                "  <rect x=\"\(i * w)\" y=\"0\" width=\"\(w)\" height=\"\(w)\" fill=\"\(c.hex)\"/>"
            }
            return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(colors.count * w)\" height=\"\(w)\" viewBox=\"0 0 \(colors.count * w) \(w)\">\n"
                + rects.joined(separator: "\n") + "\n</svg>"
        case .gpl:
            let pad = { (v: Int) in String(repeating: " ", count: max(0, 3 - String(v).count)) + String(v) }
            let lines = items.map { item -> String in
                let (r, g, b) = ints(item.rgb)
                return "\(pad(r)) \(pad(g)) \(pad(b))\t\(item.label)"
            }
            return "GIMP Palette\nName: SwiftColor\nColumns: \(colors.count)\n#\n" + lines.joined(separator: "\n") + "\n"
        case .hexList:
            return colors.map(\.hex).joined(separator: "\n")
        case .ase, .png, .clr:
            return ""
        }
    }

    /// Adobe Swatch Exchange : en-tête « ASEF » 1.0, puis un bloc par couleur (nom UTF-16, modèle RGB, 3 flottants).
    static func ase(_ colors: [RGB]) -> Data {
        var d = Data()
        func u16(_ v: UInt16) { d.append(contentsOf: [UInt8(v >> 8), UInt8(v & 0xFF)]) }
        func u32(_ v: UInt32) { d.append(contentsOf: [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)]) }
        d.append(contentsOf: Array("ASEF".utf8))
        u16(1); u16(0)
        let items = named(colors)
        u32(UInt32(items.count))
        for item in items {
            let units = Array(item.label.utf16) + [0]
            let length = 2 + units.count * 2 + 4 + 12 + 2
            u16(0x0001)
            u32(UInt32(length))
            u16(UInt16(units.count))
            units.forEach { u16($0) }
            d.append(contentsOf: Array("RGB ".utf8))
            for v in [item.rgb.r, item.rgb.g, item.rgb.b] { u32(Float(CM.clamp(v, 0, 255) / 255).bitPattern) }
            u16(2)   // couleur « normale » (ni globale ni ton direct)
        }
        return d
    }

    /// Liste de couleurs macOS (.clr), nommée comme la palette.
    static func colorList(_ colors: [RGB], name: String) -> NSColorList {
        let list = NSColorList(name: name)
        for item in named(colors) {
            list.setColor(NSColor(srgbRed: item.rgb.r / 255, green: item.rgb.g / 255, blue: item.rgb.b / 255, alpha: 1), forKey: item.label)
        }
        return list
    }

    static func clr(_ colors: [RGB], name: String) -> Data? {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".clr")
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard (try? colorList(colors, name: name).write(to: tmp)) != nil else { return nil }
        return try? Data(contentsOf: tmp)
    }

    /// Installe la palette dans ~/Library/Colors, où le sélecteur de couleurs de macOS la trouve.
    /// Ne remplace jamais une liste existante : « Nom (2) », « Nom (3) »… Renvoie le nom donné à la liste.
    static func installColorList(_ colors: [RGB], name: String) throws -> String {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Colors", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let clean = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        var final = clean.isEmpty ? "SwiftColor" : clean
        var n = 1
        while FileManager.default.fileExists(atPath: dir.appendingPathComponent(final + ".clr").path) {
            n += 1
            final = "\(clean) (\(n))"
        }
        try colorList(colors, name: final).write(to: dir.appendingPathComponent(final + ".clr"))
        return final
    }

    @MainActor
    static func png(_ colors: [RGB]) -> Data? {
        let renderer = ImageRenderer(content: PaletteImage(items: named(colors).map { ($0.label, $0.rgb) }).frame(width: 1200, height: 600))
        renderer.scale = 1
        guard let cg = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
}

/// Rendu de l'export PNG : les colonnes avec leur étiquette (couleurs fixes, indépendantes du thème).
struct PaletteImage: View {
    let items: [(name: String, rgb: RGB)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 0) {
                    Rectangle().fill(item.rgb.color)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.rgb.hex.dropFirst())
                            .font(.system(size: 26, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color(red: 0.11, green: 0.11, blue: 0.12))
                        Text(item.name)
                            .font(.system(size: 16))
                            .foregroundStyle(Color(red: 0.42, green: 0.42, blue: 0.44))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 0.984, green: 0.98, blue: 0.969))
                }
            }
        }
    }
}
