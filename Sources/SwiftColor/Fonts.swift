import AppKit
import CoreText
import SwiftUI

/// Réglages de la page Typo, sauvegardés avec le reste de l'état.
struct TypoSettings: Codable, Equatable {
    var heading = "Georgia"
    var body = "Helvetica Neue"
    /// Graisse CSS des titres : 400, 500, 600 ou 700.
    var headingWeight = 600
    /// Taille du texte courant, en px.
    var base = 16.0
    var ratio = 1.25
    /// Tailles fluides (clamp) pour les titres.
    var fluid = false
}

enum FontStyle: String, CaseIterable, Identifiable {
    case all = "Toutes"
    case sans = "Sans empattement"
    case serif = "Avec empattement"
    case mono = "Monospace"
    case script = "Manuscrite"
    case other = "Autres"

    var id: String { rawValue }

    /// Pile de secours CSS pour ce style.
    var fallback: String {
        switch self {
        case .serif: return "serif"
        case .mono: return "ui-monospace, monospace"
        case .script: return "cursive"
        default: return "system-ui, sans-serif"
        }
    }
}

struct FontFamily: Identifiable, Hashable {
    let name: String
    let style: FontStyle
    /// Hauteur d'x rapportée à la taille du corps.
    let xHeight: Double
    /// Une famille pensée pour le texte courant a une italique ; les polices d'affichage et
    /// la plupart des polices de scripts non latins n'en ont pas.
    let hasItalic: Bool
    /// Police dessinée d'abord pour l'alphabet latin (elle gère le français et aucune grande écriture
    /// que les polices latines n'incluent presque jamais : indiennes, asiatiques, arménien…).
    let latinFirst: Bool
    var id: String { name }
}

/// Polices installées sur le Mac, lues une fois.
enum Fonts {
    static let families: [FontFamily] = load()

    /// Langues d'écritures qu'une police latine n'inclut presque jamais.
    private static let primaryNonLatin: Set<String> = [
        "hi", "mr", "ne", "gu", "pa", "bn", "ta", "te", "kn", "ml", "si", "th", "lo", "km", "my",
        "ja", "ko", "zh", "hy", "iu", "cr", "chr", "bo", "am", "dv"
    ]

    private static func regularFont(_ family: String) -> NSFont? {
        NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 100)
    }

    private static func load() -> [FontFamily] {
        NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") && !$0.localizedCaseInsensitiveContains("emoji") }
            .compactMap { name -> FontFamily? in
                guard let font = regularFont(name) else { return nil }
                let traits = CTFontGetSymbolicTraits(font as CTFont)
                // Classe typographique : les 4 bits hauts des traits Core Text.
                let cls = (traits.rawValue & 0xF000_0000) >> 28
                let style: FontStyle
                if traits.contains(.traitMonoSpace) {
                    style = .mono
                } else {
                    switch cls {
                    case 1, 2, 3, 4, 5, 7: style = .serif
                    case 8: style = .sans
                    case 10: style = .script
                    case 12: return nil   // polices de symboles
                    default: style = .other
                    }
                }
                let members = NSFontManager.shared.availableMembers(ofFontFamily: name) ?? []
                let italic = members.contains { m in
                    guard m.count > 3, let t = m[3] as? NSNumber else { return false }
                    return t.uintValue & NSFontTraitMask.italicFontMask.rawValue != 0
                }
                let langs = Set((CTFontCopySupportedLanguages(font as CTFont) as? [String]) ?? [])
                let otherScripts: Set<String> = ["ar", "fa", "ur", "he", "yi", "ka", "hy", "el", "ru", "uk", "bg", "sr", "mk", "be"]
                // Une police arabe ou hébraïque qui couvre peu de langues latines est faite d'abord pour son alphabet.
                let fewLatin = langs.subtracting(otherScripts).count < 40
                let latinFirst = langs.contains("fr") && langs.isDisjoint(with: primaryNonLatin)
                    && !(fewLatin && !langs.isDisjoint(with: ["he", "ar", "fa", "ur"]))
                return FontFamily(name: name, style: style, xHeight: Double(font.xHeight / font.pointSize),
                                  hasItalic: italic, latinFirst: latinFirst)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static let byName: [String: FontFamily] = Dictionary(families.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

    static func family(_ name: String) -> FontFamily? { byName[name] }

    /// Polices déjà cherchées (famille + graisse) : la recherche auprès du système coûte cher et se répète à chaque affichage.
    private static var found: [String: NSFont] = [:]
    private static var missing: Set<String> = []
    private static let lock = NSLock()

    /// Police SwiftUI pour une famille, une taille et une graisse CSS (400 à 700).
    static func font(_ family: String, size: CGFloat, weight: Int = 400) -> Font {
        let w = [400: 5, 500: 6, 600: 8, 700: 9][weight] ?? 5
        let key = "\(family)|\(w)"
        lock.lock()
        defer { lock.unlock() }
        if missing.contains(key) { return .system(size: size) }
        if found[key] == nil {
            guard let f = NSFontManager.shared.font(withFamily: family, traits: [], weight: w, size: 16) else {
                missing.insert(key)
                return .system(size: size)
            }
            found[key] = f
        }
        return Font(CTFontCreateCopyWithAttributes(found[key]! as CTFont, size, nil, nil))
    }

    /// Polices de texte qui vont avec un titre, par règles simples :
    /// hauteurs d'x proches, et un style contrasté (titre à empattement → texte sans, et inversement).
    static func suggestions(forHeading heading: String, count: Int = 5) -> [FontFamily] {
        guard let h = family(heading) else { return [] }
        let candidates = families.filter {
            ($0.style == .sans || $0.style == .serif) && $0.hasItalic && $0.latinFirst && $0.name != h.name
                && !$0.name.localizedCaseInsensitiveContains("math")
        }
        func score(_ f: FontFamily) -> Double {
            var s = abs(f.xHeight - h.xHeight) * 10
            if f.style == h.style { s += h.style == .sans ? 0.3 : 0.6 }
            return s
        }
        return Array(candidates.sorted { score($0) < score($1) }.prefix(count))
    }

    /// Déclaration CSS de la famille, avec sa pile de secours.
    static func stack(_ name: String) -> String {
        let quoted = name.contains(" ") ? "\"\(name)\"" : name
        return "\(quoted), \(family(name)?.style.fallback ?? "sans-serif")"
    }
}

struct TypeStep: Identifiable {
    let id: String
    let label: String
    let px: Double
    let exponent: Int
}

enum TypeScale {
    static let ratios: [(value: Double, name: String)] = [
        (1.125, "Seconde majeure"), (1.2, "Tierce mineure"), (1.25, "Tierce majeure"),
        (1.333, "Quarte juste"), (1.414, "Quarte augmentée"), (1.5, "Quinte juste"), (1.618, "Nombre d'or")
    ]

    static func steps(_ t: TypoSettings) -> [TypeStep] {
        [("h1", "H1", 5), ("h2", "H2", 4), ("h3", "H3", 3), ("h4", "H4", 2), ("lead", "Chapô", 1), ("body", "Texte", 0), ("small", "Petit", -1)]
            .map { TypeStep(id: $0.0, label: $0.1, px: t.base * pow(t.ratio, Double($0.2)), exponent: $0.2) }
    }

    /// « Grand texte » au sens WCAG : 24 px (18 pt) et plus, ou 18,66 px (14 pt) en gras.
    static func isLarge(_ px: Double, weight: Int) -> Bool { px >= 24 || (px >= 18.66 && weight >= 700) }

    static func rem(_ px: Double) -> String {
        var s = String(format: "%.3f", px / 16)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return "\(s)rem"
    }

    /// Valeur CSS d'un pas : fixe, ou fluide entre un écran de 360 px et un de 1280 px pour les titres.
    static func value(_ step: TypeStep, _ t: TypoSettings) -> String {
        guard t.fluid, step.exponent > 0 else { return rem(step.px) }
        let maxPx = step.px, minPx = max(t.base, step.px * 0.8)
        let slope = (maxPx - minPx) / (1280 - 360)            // px par px d'écran
        let interceptPx = minPx - slope * 360
        return String(format: "clamp(%@, %@ + %.2fvw, %@)", rem(minPx), rem(interceptPx), slope * 100, rem(maxPx))
    }

    static func export(_ t: TypoSettings, tailwind: Bool) -> String {
        var lines = [
            "  --font-heading: \(Fonts.stack(t.heading));",
            "  --font-body: \(Fonts.stack(t.body));",
            "  --font-weight-heading: \(t.headingWeight);"
        ]
        lines += steps(t).map { "  --text-\($0.id): \(value($0, t));" }
        return (tailwind ? "@theme {\n" : ":root {\n") + lines.joined(separator: "\n") + "\n}"
    }
}
