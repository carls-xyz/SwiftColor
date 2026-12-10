import Foundation

enum GenMethod: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto"
    case mono = "Monochrome"
    case analogue = "Analogue"
    case complementaire = "Complémentaire"
    case scindee = "Complémentaire scindée"
    case triade = "Triade"
    case carre = "Carré"

    var id: String { rawValue }

    /// Décalages de teinte autour de la teinte d'ancrage.
    var hueOffsets: [Double] {
        switch self {
        case .auto, .mono: return [0]
        case .analogue: return [-30, -15, 0, 15, 30]
        case .complementaire: return [0, 180]
        case .scindee: return [0, 150, 210]
        case .triade: return [0, 120, 240]
        case .carre: return [0, 90, 180, 270]
        }
    }
}

enum Generator {
    /// Génère `count` couleurs ; celles de `locked` (index → couleur) restent telles quelles
    /// et servent d'ancre pour que les nouvelles s'accordent avec elles.
    static func generate(count: Int, locked: [Int: RGB], method: GenMethod) -> [RGB] {
        let m: GenMethod = method == .auto
            ? ([.mono, .analogue, .analogue, .complementaire, .scindee, .triade, .carre] as [GenMethod]).randomElement() ?? .analogue
            : method

        let anchorHue: Double
        let baseC: Double
        if let first = locked.sorted(by: { $0.key < $1.key }).first?.value {
            let lch = CM.oklch(first)
            anchorHue = lch.h
            baseC = max(lch.C, 0.04)
        } else {
            anchorHue = Double.random(in: 0..<360)
            baseC = Double.random(in: 0.06...0.16)
        }

        let offsets = m.hueOffsets.shuffled()
        let freeCount = (0..<count).filter { locked[$0] == nil }.count

        // Luminosités réparties sur toute l'échelle pour que la palette ait du contraste.
        let lo = Double.random(in: 0.24...0.38), hi = Double.random(in: 0.86...0.97)
        var lightness = (0..<freeCount).map { i -> Double in
            if freeCount == 1 { return Double.random(in: lo...hi) }
            return lo + (hi - lo) * Double(i) / Double(freeCount - 1) + Double.random(in: -0.03...0.03)
        }
        if Double.random(in: 0..<1) < 0.6 { lightness.shuffle() }

        var out: [RGB] = []
        var fi = 0
        for i in 0..<count {
            if let l = locked[i] { out.append(l); continue }
            let hue = anchorHue + offsets[fi % offsets.count] + Double.random(in: -6...6)
            let L = lightness[fi]
            // Moins de chroma vers le très clair et le très sombre, comme dans les vraies palettes.
            let edge = max(1 - pow(abs(L - 0.62) / 0.45, 2) * 0.6, 0.25)
            let C = baseC * Double.random(in: 0.55...1.25) * edge
            out.append(CM.fromOklch(L, C, hue))
            fi += 1
        }
        return out
    }

    /// Nuances d'une couleur, du clair au foncé ; la couleur elle-même remplace le pas le plus proche.
    static func shades(of c: RGB, count: Int = 13) -> [RGB] {
        let lch = CM.oklch(c)
        var levels = (0..<count).map { i in CM.fromOklch(0.97 - 0.86 * Double(i) / Double(count - 1), lch.C, lch.h) }
        let nearest = levels.indices.min { abs(CM.oklch(levels[$0]).L - lch.L) < abs(CM.oklch(levels[$1]).L - lch.L) } ?? 0
        levels[nearest] = c
        return levels
    }

    /// Réglage global : décalage de teinte (degrés), saturation (multiplicateur), luminosité (±), température (-1 froid … 1 chaud).
    static func adjust(_ c: RGB, hue: Double, sat: Double, light: Double, temp: Double) -> RGB {
        let lch = CM.oklch(c)
        let L = CM.clamp(lch.L + light, 0, 1)
        let C = lch.C * sat
        let rad = (lch.h + hue) * Double.pi / 180
        let a = C * cos(rad) + 0.01 * temp
        let b = C * sin(rad) + 0.035 * temp
        var h = atan2(b, a) * 180 / Double.pi
        if h < 0 { h += 360 }
        return CM.fromOklch(L, hypot(a, b), h)
    }

    // MARK: Variations (page Couleur)

    static func tints(_ c: RGB) -> [RGB] { CM.ramp(c, RGB(255, 255, 255), n: 11, oklab: true).dropLast().map { $0 } }
    static func darker(_ c: RGB) -> [RGB] { CM.ramp(c, RGB(0, 0, 0), n: 11, oklab: true).dropLast().map { $0 } }

    static func tones(_ c: RGB) -> [RGB] {
        let lch = CM.oklch(c)
        return CM.ramp(c, CM.fromOklch(lch.L, 0, lch.h), n: 10, oklab: true)
    }

    static func hues(_ c: RGB) -> [RGB] {
        let lch = CM.oklch(c)
        return (0..<12).map { CM.fromOklch(lch.L, lch.C, lch.h + Double($0) * 30) }
    }

    static func harmonies(_ c: RGB) -> [(name: String, colors: [RGB])] {
        let lch = CM.oklch(c)
        func rot(_ d: Double) -> RGB { d == 0 ? c : CM.fromOklch(lch.L, lch.C, lch.h + d) }
        return [
            ("Complémentaire", [rot(0), rot(180)]),
            ("Analogues", [rot(-30), rot(0), rot(30)]),
            ("Triade", [rot(0), rot(120), rot(240)]),
            ("Complémentaire scindée", [rot(0), rot(150), rot(210)]),
            ("Carré", [rot(0), rot(90), rot(180), rot(270)])
        ]
    }

    /// Échelle de 50 à 950 dans l'esprit de Tailwind : luminosités fixes, teinte de la couleur, chroma adaptée.
    static func scale(_ c: RGB) -> [(step: Int, color: RGB)] {
        let lch = CM.oklch(c)
        let steps = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
        let L: [Double] = [0.971, 0.936, 0.885, 0.808, 0.704, 0.637, 0.577, 0.505, 0.444, 0.396, 0.258]
        let k: [Double] = [0.12, 0.25, 0.45, 0.7, 0.9, 1, 1, 0.92, 0.8, 0.68, 0.5]
        return steps.indices.map { (steps[$0], CM.fromOklch(L[$0], lch.C * k[$0], lch.h)) }
    }
}
