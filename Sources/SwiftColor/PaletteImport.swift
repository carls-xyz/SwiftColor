import AppKit
import Foundation

struct ImportedColor: Identifiable {
    let id = UUID()
    /// Nom trouvé dans le fichier (nom de variable, nom de nuance), s'il y en a un.
    let name: String?
    let rgb: RGB
}

struct ImportedPalette: Identifiable {
    let id = UUID()
    var name: String
    let colors: [ImportedColor]
    /// Format reconnu, pour l'afficher.
    let format: String
}

/// Lecture de palettes : Adobe (.ase), GIMP (.gpl), macOS (.clr) et tout fichier texte
/// (CSS, SCSS, Tailwind, JSON, Kotlin…) dont on extrait les couleurs écrites en clair.
enum PaletteImport {
    enum Failure: LocalizedError {
        case unreadable
        case empty
        case badASE

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Le fichier n'a pas pu être lu."
            case .empty: return "Aucune couleur trouvée dans ce fichier."
            case .badASE: return "Ce fichier .ase est incomplet ou n'est pas un fichier Adobe Swatch Exchange."
            }
        }
    }

    /// Au-delà, un fichier texte est probablement autre chose qu'une palette ; on garde les premières.
    static let maxColors = 500

    static func load(url: URL) throws -> ImportedPalette {
        let ext = url.pathExtension.lowercased()
        let base = url.deletingPathExtension().lastPathComponent
        let colors: [ImportedColor]
        let format: String
        switch ext {
        case "ase":
            guard let data = try? Data(contentsOf: url) else { throw Failure.unreadable }
            colors = try ase(data)
            format = "Adobe Swatch Exchange (.ase)"
        case "clr":
            colors = clr(url: url)
            format = "Palette macOS (.clr)"
        default:
            guard let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) else {
                throw Failure.unreadable
            }
            if text.hasPrefix("GIMP Palette") {
                colors = gpl(text)
                format = "Palette GIMP (.gpl)"
            } else {
                colors = textColors(text)
                format = ext.isEmpty ? "Texte" : "Texte (.\(ext))"
            }
        }
        let unique = dedupe(colors)
        guard !unique.isEmpty else { throw Failure.empty }
        return ImportedPalette(name: base, colors: Array(unique.prefix(maxColors)), format: format)
    }

    /// Une seule fois chaque couleur ; si la première occurrence n'a pas de nom, on prend celui d'une suivante.
    static func dedupe(_ colors: [ImportedColor]) -> [ImportedColor] {
        var order: [String] = []
        var byHex: [String: ImportedColor] = [:]
        for c in colors {
            let hex = c.rgb.hex
            if let existing = byHex[hex] {
                if existing.name == nil, c.name != nil { byHex[hex] = ImportedColor(name: c.name, rgb: existing.rgb) }
            } else {
                order.append(hex)
                byHex[hex] = c
            }
        }
        return order.compactMap { byHex[$0] }
    }

    // MARK: Adobe Swatch Exchange

    /// En-tête « ASEF », version, nombre de blocs ; blocs couleur (0x0001) avec nom UTF-16, modèle et valeurs float32.
    static func ase(_ data: Data) throws -> [ImportedColor] {
        let b = [UInt8](data)
        guard b.count >= 12, Array(b[0..<4]) == Array("ASEF".utf8) else { throw Failure.badASE }
        func u16(_ i: Int) -> Int { Int(b[i]) << 8 | Int(b[i + 1]) }
        func u32(_ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }
        func f32(_ i: Int) -> Double { Double(Float(bitPattern: UInt32(u32(i)))) }

        let count = u32(8)
        var off = 12
        var out: [ImportedColor] = []
        for _ in 0..<count {
            guard off + 6 <= b.count else { break }
            let type = u16(off), length = u32(off + 2)
            let start = off + 6
            off = start + length
            guard off <= b.count else { throw Failure.badASE }
            guard type == 0x0001, length >= 2 else { continue }   // groupes ignorés, leurs couleurs sont lues

            var p = start
            let nameLength = u16(p); p += 2
            guard p + nameLength * 2 + 4 <= off else { throw Failure.badASE }
            let units = (0..<nameLength).map { UInt16(u16(p + 2 * $0)) }
            p += nameLength * 2
            let name = String(decoding: units.prefix { $0 != 0 }, as: UTF16.self)
            let model = String(bytes: b[p..<p + 4], encoding: .ascii) ?? ""
            p += 4

            let rgb: RGB?
            switch model {
            case "RGB " where p + 12 <= off:
                rgb = RGB(f32(p) * 255, f32(p + 4) * 255, f32(p + 8) * 255)
            case "CMYK" where p + 16 <= off:
                let c = f32(p), m = f32(p + 4), y = f32(p + 8), k = f32(p + 12)
                rgb = RGB(255 * (1 - c) * (1 - k), 255 * (1 - m) * (1 - k), 255 * (1 - y) * (1 - k))
            case "LAB " where p + 12 <= off:
                rgb = labToRGB(f32(p), f32(p + 4), f32(p + 8))
            case "Gray" where p + 4 <= off:
                let g = f32(p) * 255
                rgb = RGB(g, g, g)
            default:
                rgb = nil
            }
            if let rgb { out.append(ImportedColor(name: name.isEmpty ? nil : name, rgb: rgb)) }
        }
        return out
    }

    /// CIELab (D50, L sur 0–1 ou 0–100) vers sRGB.
    static func labToRGB(_ L: Double, _ a: Double, _ b: Double) -> RGB {
        let l = L <= 1 ? L * 100 : L
        let fy = (l + 16) / 116, fx = fy + a / 500, fz = fy - b / 200
        func inv(_ t: Double) -> Double { t * t * t > 0.008856 ? t * t * t : (t - 16.0 / 116) / 7.787 }
        let X = 0.96422 * inv(fx), Y = 1.0 * inv(fy), Z = 0.82521 * inv(fz)
        // XYZ (D50) vers sRGB linéaire, adaptation de Bradford comprise.
        let r = 3.1338561 * X - 1.6168667 * Y - 0.4906146 * Z
        let g = -0.9787684 * X + 1.9161415 * Y + 0.0334540 * Z
        let bl = 0.0719453 * X - 0.2289914 * Y + 1.4052427 * Z
        return RGB(CM.fromLin(r), CM.fromLin(g), CM.fromLin(bl))
    }

    // MARK: GIMP

    static func gpl(_ text: String) -> [ImportedColor] {
        text.split(whereSeparator: \.isNewline).compactMap { raw -> ImportedColor? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("GIMP") || lower.hasPrefix("name:") || lower.hasPrefix("columns:") {
                return nil
            }
            let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 3, let r = Int(parts[0]), let g = Int(parts[1]), let b = Int(parts[2]) else { return nil }
            let name = parts.count > 3 ? parts[3].trimmingCharacters(in: .whitespaces) : ""
            return ImportedColor(name: name.isEmpty || name == "Untitled" ? nil : name, rgb: RGB(Double(r), Double(g), Double(b)))
        }
    }

    // MARK: macOS

    static func clr(url: URL) -> [ImportedColor] {
        guard let list = NSColorList(name: url.deletingPathExtension().lastPathComponent, fromFile: url.path) else { return [] }
        return list.allKeys.compactMap { key in
            guard let c = list.color(withKey: key), let rgb = RGB(nsColor: c) else { return nil }
            return ImportedColor(name: key, rgb: rgb)
        }
    }

    // MARK: Texte

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let hexRe = re("#([0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{4}|[0-9a-fA-F]{3})(?![0-9a-zA-Z_-])")
    private static let kotlinRe = re("0x[fF]{2}([0-9a-fA-F]{6})\\b")
    private static let rgbRe = re("rgba?\\(\\s*(\\d{1,3}(?:\\.\\d+)?)\\s*[, ]\\s*(\\d{1,3}(?:\\.\\d+)?)\\s*[, ]\\s*(\\d{1,3}(?:\\.\\d+)?)")
    private static let hslRe = re("hsla?\\(\\s*(-?[\\d.]+)(?:deg)?\\s*[, ]\\s*([\\d.]+)%\\s*[, ]\\s*([\\d.]+)%")
    private static let oklchRe = re("oklch\\(\\s*([\\d.]+)(%?)\\s+([\\d.]+)\\s+([\\d.]+)")
    private static let jsonNameRe = re("\"name\"\\s*:\\s*\"([^\"]+)\"")
    private static let varNameRe = re("(?:--|\\$|@)([A-Za-z_][\\w-]*)\\s*:")
    private static let keyNameRe = re("^\\s*(?:val\\s+|let\\s+|const\\s+|var\\s+)?[\"']?([A-Za-z_][\\w-]*)[\"']?\\s*[:=]")

    /// Couleurs écrites en clair dans un texte, ligne par ligne. Un nom n'est gardé que si la ligne
    /// ne contient qu'une couleur, pour ne pas l'attribuer à la mauvaise.
    static func textColors(_ text: String) -> [ImportedColor] {
        var out: [ImportedColor] = []
        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            let ns = line as NSString
            let all = NSRange(location: 0, length: ns.length)
            var found: [(Int, RGB)] = []
            func each(_ r: NSRegularExpression, _ make: (NSTextCheckingResult) -> RGB?) {
                for m in r.matches(in: line, range: all) { if let c = make(m) { found.append((m.range.location, c)) } }
            }
            func cap(_ m: NSTextCheckingResult, _ i: Int) -> String { ns.substring(with: m.range(at: i)) }

            each(hexRe) { m in
                // « &#123; » est une entité HTML, pas une couleur.
                if m.range.location > 0, ns.substring(with: NSRange(location: m.range.location - 1, length: 1)) == "&" { return nil }
                var h = cap(m, 1)
                if h.count == 8 { h = String(h.prefix(6)) }
                if h.count == 4 { h = String(h.prefix(3)) }
                return RGB(hex: h)
            }
            each(kotlinRe) { m in RGB(hex: cap(m, 1)) }
            each(rgbRe) { m in
                guard let r = Double(cap(m, 1)), let g = Double(cap(m, 2)), let b = Double(cap(m, 3)), max(r, g, b) <= 255 else { return nil }
                return RGB(r, g, b)
            }
            each(hslRe) { m in
                guard let h = Double(cap(m, 1)), let s = Double(cap(m, 2)), let l = Double(cap(m, 3)) else { return nil }
                return CM.rgbFromHSL(h: h, s: s, l: l)
            }
            each(oklchRe) { m in
                guard var L = Double(cap(m, 1)), let C = Double(cap(m, 3)), let h = Double(cap(m, 4)) else { return nil }
                if cap(m, 2) == "%" || L > 1 { L /= 100 }
                return CM.fromOklch(L, C, h)
            }

            let name = found.count == 1 ? lineName(line) : nil
            for (_, c) in found.sorted(by: { $0.0 < $1.0 }) { out.append(ImportedColor(name: name, rgb: c)) }
        }
        return out
    }

    /// Nom de la couleur sur sa ligne : clé JSON « name », variable CSS/SCSS/LESS, ou clé d'objet / constante.
    static func lineName(_ line: String) -> String? {
        let ns = line as NSString
        let all = NSRange(location: 0, length: ns.length)
        for r in [jsonNameRe, varNameRe, keyNameRe] {
            if let m = r.firstMatch(in: line, range: all) {
                var n = ns.substring(with: m.range(at: 1))
                if n.hasPrefix("color-") { n.removeFirst(6) }   // --color-xxx de Tailwind
                if ["background", "color", "fill", "stroke", "border", "hex", "value"].contains(n.lowercased()) { return nil }
                return n
            }
        }
        return nil
    }
}
