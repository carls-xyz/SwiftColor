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
    ///
    /// Plusieurs palettes sont tirées ; on garde la première sans défaut (voir `flaws`),
    /// sinon celle qui en a le moins. Le hasard reste entier parmi les palettes correctes.
    static func generate(count: Int, locked: [Int: RGB], method: GenMethod) -> [RGB] {
        guard (0..<count).contains(where: { locked[$0] == nil }) else {
            return (0..<count).compactMap { locked[$0] }
        }
        var best: [RGB] = []
        var bestFlaws = Double.infinity
        for _ in 0..<attempts {
            let (palette, scheme) = candidate(count: count, locked: locked, method: method)
            let f = flaws(palette, locked: locked, scheme: scheme)
            if f < bestFlaws { best = palette; bestFlaws = f }
            if f == 0 { break }
        }
        return best
    }

    static let attempts = 40

    /// Couleurs assez saturées pour porter une teinte (un blanc ou un gris verrouillé n'en a pas).
    static func isChromatic(_ c: RGB) -> Bool { CM.oklch(c).C >= 0.04 }

    static func candidate(count: Int, locked: [Int: RGB], method: GenMethod) -> ([RGB], GenMethod) {
        let m: GenMethod = method == .auto
            ? ([.mono, .analogue, .analogue, .complementaire, .scindee, .triade, .carre] as [GenMethod]).randomElement() ?? .analogue
            : method

        // Ancre : la première couleur verrouillée qui a une teinte ; saturation : moyenne des couleurs verrouillées colorées.
        let lockedSorted = locked.sorted { $0.key < $1.key }.map(\.value)
        let chromatic = lockedSorted.filter(isChromatic)
        let anchorHue: Double
        let baseC: Double
        if let first = chromatic.first {
            anchorHue = CM.oklch(first).h
            baseC = chromatic.map { CM.oklch($0).C }.reduce(0, +) / Double(chromatic.count)
        } else {
            anchorHue = Double.random(in: 0..<360)
            baseC = Double.random(in: 0.06...0.16)
        }

        let offsets = m.hueOffsets.shuffled()

        // Luminosités réparties sur toute l'échelle ; chaque couleur verrouillée occupe le niveau
        // le plus proche de la sienne, les nouvelles prennent les niveaux restants.
        let lo = Double.random(in: 0.24...0.38), hi = Double.random(in: 0.86...0.97)
        var levels = (0..<count).map { i -> Double in
            count == 1 ? Double.random(in: lo...hi) : lo + (hi - lo) * Double(i) / Double(count - 1)
        }
        for c in lockedSorted {
            let L = CM.oklch(c).L
            if let k = levels.indices.min(by: { abs(levels[$0] - L) < abs(levels[$1] - L) }) { levels.remove(at: k) }
        }
        levels = levels.map { $0 + Double.random(in: -0.03...0.03) }
        if Double.random(in: 0..<1) < 0.6 { levels.shuffle() }

        var out: [RGB] = []
        var fi = 0
        for i in 0..<count {
            if let l = locked[i] { out.append(l); continue }
            let hue = anchorHue + offsets[fi % offsets.count] + Double.random(in: -6...6)
            let L = levels[fi]
            // Moins de chroma vers le très clair et le très sombre, comme dans les vraies palettes.
            let edge = max(1 - pow(abs(L - 0.62) / 0.45, 2) * 0.6, 0.25)
            let C = baseC * Double.random(in: 0.55...1.25) * edge
            out.append(CM.fromOklch(L, C, hue))
            fi += 1
        }
        return (out, m)
    }

    /// Défauts d'une palette (0 = aucun). Seules les nouvelles couleurs sont jugées :
    /// ce que l'utilisateur a verrouillé n'est jamais reproché.
    static func flaws(_ p: [RGB], locked: [Int: RGB], scheme: GenMethod) -> Double {
        let free = p.indices.filter { locked[$0] == nil }
        let lch = p.map(CM.oklch)
        var f = 0.0

        // 1. Au moins une paire lisible en texte courant AAA (7:1), si la palette a 2 couleurs ou plus.
        if p.count >= 2 {
            var maxContrast = 0.0
            for i in p.indices { for j in p.indices where j > i { maxContrast = max(maxContrast, CM.contrast(p[i], p[j])) } }
            if maxContrast < 7 { f += 4 }
        }

        // 2. Pas deux couleurs presque identiques.
        for i in p.indices { for j in p.indices where j > i && (locked[i] == nil || locked[j] == nil) {
            if distance(p[i], p[j]) < 0.06 { f += 2 }
        } }

        // 3. Une couleur neutre (fond clair ou sombre) est bienvenue, deux grises par accident non,
        //    quand la palette est censée être colorée.
        let baseC = (lch.filter { $0.C >= 0.04 }.map(\.C).max()) ?? 0
        if baseC >= 0.08 {
            let greys = free.filter { lch[$0].C < 0.02 }.count
            if greys > 1 { f += Double(greys - 1) }
        }

        // 4. Teintes opposées, aussi vives et aussi claires l'une que l'autre : elles « vibrent ».
        for i in p.indices { for j in p.indices where j > i && (locked[i] == nil || locked[j] == nil) {
            let a = lch[i], b = lch[j]
            if a.C >= 0.12, b.C >= 0.12, abs(a.L - b.L) < 0.12, hueGap(a.h, b.h) >= 120 { f += 2 }
        } }

        // 5. Les autres couleurs verrouillées doivent tomber sur le schéma (à 25° près) :
        //    en mode Auto, on garde ainsi un schéma qui s'accorde avec toutes.
        let chromaticLocked = locked.sorted { $0.key < $1.key }.map(\.value).filter(isChromatic).map(CM.oklch)
        if let anchor = chromaticLocked.first {
            for c in chromaticLocked.dropFirst() {
                let gap = scheme.hueOffsets.map { hueGap(c.h, anchor.h + $0) }.min() ?? 0
                let tolerance: Double = scheme == .mono ? 20 : 25
                if gap > tolerance { f += 1 + gap / 90 }
            }
        }
        return f
    }

    /// Écart perceptuel (OKLab).
    static func distance(_ a: RGB, _ b: RGB) -> Double {
        let x = CM.oklab(a), y = CM.oklab(b)
        return sqrt(pow(x.L - y.L, 2) + pow(x.a - y.a, 2) + pow(x.b - y.b, 2))
    }

    /// Écart de teinte en degrés, de 0 à 180.
    static func hueGap(_ a: Double, _ b: Double) -> Double {
        let d = abs((a - b).truncatingRemainder(dividingBy: 360))
        return d > 180 ? 360 - d : d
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
