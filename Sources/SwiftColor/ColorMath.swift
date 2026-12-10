import AppKit
import SwiftUI

/// Couleur sRGB, composantes de 0 à 255.
struct RGB: Equatable, Codable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255))
    }

    init?(nsColor: NSColor) {
        guard let c = nsColor.usingColorSpace(.sRGB) else { return nil }
        self.init(Double(c.redComponent) * 255, Double(c.greenComponent) * 255, Double(c.blueComponent) * 255)
    }

    var hex: String {
        String(format: "#%02X%02X%02X",
               Int(CM.clamp(r.rounded(), 0, 255)),
               Int(CM.clamp(g.rounded(), 0, 255)),
               Int(CM.clamp(b.rounded(), 0, 255)))
    }

    var color: Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

    /// Noir ou blanc, selon celui qui lit le mieux sur cette couleur.
    var textOn: Color {
        CM.contrast(self, RGB(0, 0, 0)) >= CM.contrast(self, RGB(255, 255, 255)) ? .black : .white
    }
}

/// Binding SwiftUI Color <-> RGB.
func colorBinding(_ rgb: Binding<RGB>) -> Binding<Color> {
    Binding(
        get: { rgb.wrappedValue.color },
        set: { if let c = RGB(nsColor: NSColor($0)) { rgb.wrappedValue = c } }
    )
}

enum CM {
    static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }

    static func toLin(_ c: Double) -> Double {
        let x = c / 255
        return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
    }

    static func fromLin(_ c: Double) -> Double {
        let x = clamp(c, 0, 1)
        return 255 * (x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055)
    }

    // MARK: HSL, HSB, CMJN

    static func hsl(_ c: RGB) -> (h: Double, s: Double, l: Double) {
        let r = c.r / 255, g = c.g / 255, b = c.b / 255
        let mx = max(r, g, b), mn = min(r, g, b)
        let l = (mx + mn) / 2, d = mx - mn
        var h = 0.0, s = 0.0
        if d > 0 {
            s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
            if mx == r { h = (g - b) / d + (g < b ? 6 : 0) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h *= 60
        }
        return (h, s * 100, l * 100)
    }

    static func rgbFromHSL(h: Double, s: Double, l: Double) -> RGB {
        let hh = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let ss = s / 100, ll = l / 100
        let a = ss * min(ll, 1 - ll)
        func f(_ n: Double) -> Double {
            let k = (n + hh / 30).truncatingRemainder(dividingBy: 12)
            return (ll - a * max(-1, min(k - 3, min(9 - k, 1)))) * 255
        }
        return RGB(f(0), f(8), f(4))
    }

    static func hsb(_ c: RGB) -> (h: Double, s: Double, b: Double) {
        let mx = max(c.r, c.g, c.b) / 255, mn = min(c.r, c.g, c.b) / 255
        return (hsl(c).h, mx == 0 ? 0 : (mx - mn) / mx * 100, mx * 100)
    }

    /// CMJN naïf (sans profil d'impression), en pourcentages.
    static func cmyk(_ c: RGB) -> (c: Double, m: Double, y: Double, k: Double) {
        let r = c.r / 255, g = c.g / 255, b = c.b / 255
        let k = 1 - max(r, g, b)
        if k >= 1 { return (0, 0, 0, 100) }
        return ((1 - r - k) / (1 - k) * 100, (1 - g - k) / (1 - k) * 100, (1 - b - k) / (1 - k) * 100, k * 100)
    }

    // MARK: OKLab / OKLCH

    static func oklab(_ c: RGB) -> (L: Double, a: Double, b: Double) {
        let R = toLin(c.r), G = toLin(c.g), B = toLin(c.b)
        let l = cbrt(0.4122214708 * R + 0.5363325363 * G + 0.0514459929 * B)
        let m = cbrt(0.2119034982 * R + 0.6806995451 * G + 0.1073969566 * B)
        let s = cbrt(0.0883024619 * R + 0.2817188376 * G + 0.6299787005 * B)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// RGB linéaire non borné (pour savoir si une couleur OKLab sort du gamut sRGB).
    static func linear(_ L: Double, _ a: Double, _ b: Double) -> (Double, Double, Double) {
        let l_ = L + 0.3963377774 * a + 0.2158037573 * b
        let m_ = L - 0.1055613458 * a - 0.0638541728 * b
        let s_ = L - 0.0894841775 * a - 1.2914855480 * b
        let l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_
        return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }

    static func fromOklab(_ L: Double, _ a: Double, _ b: Double) -> RGB {
        let v = linear(L, a, b)
        return RGB(fromLin(v.0), fromLin(v.1), fromLin(v.2))
    }

    static func inGamut(_ L: Double, _ a: Double, _ b: Double) -> Bool {
        let v = linear(L, a, b), e = 0.0005
        return [v.0, v.1, v.2].allSatisfy { $0 >= -e && $0 <= 1 + e }
    }

    static func oklch(_ c: RGB) -> (L: Double, C: Double, h: Double) {
        let o = oklab(c)
        var h = atan2(o.b, o.a) * 180 / Double.pi
        if h < 0 { h += 360 }
        return (o.L, hypot(o.a, o.b), h)
    }

    /// OKLCH vers sRGB ; si la couleur sort du gamut, on réduit la chroma en gardant teinte et luminosité.
    static func fromOklch(_ L: Double, _ C: Double, _ h: Double) -> RGB {
        let L = clamp(L, 0, 1)
        let rad = h * Double.pi / 180
        let ca = cos(rad), sa = sin(rad)
        if inGamut(L, C * ca, C * sa) { return fromOklab(L, C * ca, C * sa) }
        var lo = 0.0, hi = max(C, 0)
        for _ in 0..<24 {
            let mid = (lo + hi) / 2
            if inGamut(L, mid * ca, mid * sa) { lo = mid } else { hi = mid }
        }
        return fromOklab(L, lo * ca, lo * sa)
    }

    // MARK: Contraste WCAG

    static func luminance(_ c: RGB) -> Double {
        0.2126 * toLin(c.r) + 0.7152 * toLin(c.g) + 0.0722 * toLin(c.b)
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Variante de `fg` qui atteint `target` sur `bg`, en gardant la teinte (OKLab).
    /// Cherche en éclaircissant et en assombrissant, et garde la variante la plus proche de `fg`.
    static func accessible(fg: RGB, bg: RGB, target: Double) -> RGB? {
        let start = oklab(fg)
        func search(_ dir: Double) -> (RGB, Double)? {
            var L = start.L
            while L >= 0 && L <= 1 {
                let c = fromOklab(L, start.a, start.b)
                let rc = RGB(c.r.rounded(), c.g.rounded(), c.b.rounded())
                if contrast(rc, bg) >= target { return (rc, abs(L - start.L)) }
                L += dir * 0.004
            }
            return nil
        }
        let found = [search(-1), search(1)].compactMap { $0 }
        return found.min { $0.1 < $1.1 }?.0
    }

    // MARK: Mélange façon peinture (approximation perceptive OKLCh)

    static func paintMix(_ A: RGB, _ B: RGB, _ t: Double) -> RGB {
        let p = oklab(A)
        let q = oklab(B)
        let c1 = hypot(p.a, p.b), c2 = hypot(q.a, q.b)
        let h1 = atan2(p.b, p.a) * 180 / Double.pi
        let h2 = atan2(q.b, q.a) * 180 / Double.pi
        let d = (h2 - h1 + 540).truncatingRemainder(dividingBy: 360) - 180   // chemin le plus court
        let h = c1 < 1e-4 ? h2 : (c2 < 1e-4 ? h1 : h1 + d * t)
        let L = p.L + (q.L - p.L) * t
        let C = (c1 + (c2 - c1) * t) * (1 - 0.8 * t * (1 - t))            // léger ternissement au milieu
        let rad = h * Double.pi / 180
        return fromOklab(L, C * cos(rad), C * sin(rad))
    }

    // MARK: Dégradé

    static func ramp(_ A: RGB, _ B: RGB, n: Int, oklab useOklab: Bool) -> [RGB] {
        (0..<n).map { i -> RGB in
            let t = n == 1 ? 0 : Double(i) / Double(n - 1)
            if useOklab {
                let a = oklab(A), b = oklab(B)
                return fromOklab(a.L + (b.L - a.L) * t, a.a + (b.a - a.a) * t, a.b + (b.b - a.b) * t)
            }
            return RGB(A.r + (B.r - A.r) * t, A.g + (B.g - A.g) * t, A.b + (B.b - A.b) * t)
        }
    }

    // MARK: Daltonisme (Machado et al. 2009, sévérité maximale, en linéaire)

    enum CVDType: String, CaseIterable, Identifiable {
        case normal = "Vision normale"
        case protan = "Protanopie (rouge)"
        case deutan = "Deutéranopie (vert)"
        case tritan = "Tritanopie (bleu)"
        case achroma = "Achromatopsie (aucune couleur)"

        var id: String { rawValue }

        var matrix: [[Double]]? {
            switch self {
            case .normal, .achroma: return nil
            case .protan: return [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
            case .deutan: return [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
            case .tritan: return [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
            }
        }
    }

    static func simulate(_ c: RGB, _ type: CVDType) -> RGB {
        if type == .achroma {
            let y = fromLin(luminance(c))
            return RGB(y, y, y)
        }
        guard let M = type.matrix else { return c }
        let L = [toLin(c.r), toLin(c.g), toLin(c.b)]
        let o = M.map { fromLin($0[0] * L[0] + $0[1] * L[1] + $0[2] * L[2]) }
        return RGB(o[0], o[1], o[2])
    }
}
