import AppKit
import CoreText
import Vision

/// Une ligne de texte trouvée dans l'image, avec son découpage.
struct TextLine: Identifiable {
    let id = UUID()
    let text: String
    let crop: CGImage
    let height: Double
}

/// Un style de police à comparer (une famille en normal, ou en gras).
struct FontCandidate {
    let family: String
    let bold: Bool
    let font: CTFont
}

struct FontMatchResult: Identifiable {
    let family: String
    let bold: Bool
    /// Ressemblance de 0 à 1.
    let score: Double
    var id: String { family + (bold ? "-gras" : "") }
}

/// Recherche de police par image, entièrement locale : Vision lit le texte, puis le même texte est
/// dessiné dans chaque police installée et comparé, forme contre forme, à celui de l'image.
/// Le résultat est « la plus proche parmi les polices du Mac », pas une identification.
enum FontMatch {
    // MARK: Lecture du texte

    /// Lignes de texte de l'image, de la plus haute à la plus petite. À appeler hors du fil principal.
    /// Lecture rapide d'abord ; la lecture précise, dont le modèle peut demander près d'une minute de
    /// préparation la première fois, ne sert que si la rapide ne trouve rien.
    static func lines(in image: CGImage) -> [TextLine] {
        let fast = lines(in: image, accurate: false)
        return fast.isEmpty ? lines(in: image, accurate: true) : fast
    }

    static func lines(in image: CGImage, accurate: Bool) -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = accurate ? .accurate : .fast
        request.usesLanguageCorrection = accurate
        request.recognitionLanguages = ["fr-FR", "en-US"]
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let W = Double(image.width), H = Double(image.height)
        let full = CGRect(x: 0, y: 0, width: W, height: H)
        return (request.results ?? []).compactMap { obs -> TextLine? in
            guard let s = obs.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces), s.count >= 2 else { return nil }
            let b = obs.boundingBox                     // normalisé, origine en bas à gauche
            let pad = b.height * H * 0.2
            let rect = CGRect(x: b.minX * W - pad, y: (1 - b.maxY) * H - pad,
                              width: b.width * W + 2 * pad, height: b.height * H + 2 * pad).integral.intersection(full)
            guard let crop = image.cropping(to: rect) else { return nil }
            return TextLine(text: s, crop: crop, height: b.height * H)
        }
        .sorted { $0.height > $1.height }
    }

    // MARK: Polices à comparer

    /// Chaque famille installée en normal et en gras (sans doublon quand il n'y a pas de gras). Fil principal.
    static func candidates() -> [FontCandidate] {
        var seen = Set<String>()
        var out: [FontCandidate] = []
        // Seulement les polices dessinées d'abord pour l'alphabet latin : une police arabe ou indienne
        // a parfois des lettres latines proches, mais ce n'est jamais la réponse attendue.
        for f in Fonts.families where f.latinFirst {
            for w in [5, 9] {
                guard let nf = NSFontManager.shared.font(withFamily: f.name, traits: [], weight: w, size: 64),
                      seen.insert(nf.fontName).inserted else { continue }
                out.append(FontCandidate(family: f.name, bold: NSFontManager.shared.weight(of: nf) >= 8, font: nf as CTFont))
            }
        }
        return out
    }

    // MARK: Comparaison

    /// Les `top` styles les plus proches du texte `text` tel qu'il apparaît dans `crop`.
    static func match(crop: CGImage, text: String, candidates: [FontCandidate], top: Int = 5) -> [FontMatchResult] {
        guard let target = inkFromPhoto(crop) else { return [] }
        let H = 48
        let aT = Double(target.width) / Double(target.height)
        let W = max(8, min(800, Int((Double(H) * aT).rounded())))
        let tv = blur(vector(target, W, H), W, H)

        var results: [FontMatchResult] = []
        for c in candidates {
            guard let m = inkFromRender(text, c.font) else { continue }
            let aC = Double(m.width) / Double(m.height)
            let cv = blur(vector(m, W, H), W, H)
            // Forme des lettres (corrélation), pénalisée si les proportions du mot diffèrent.
            let s = max(0, ncc(tv, cv)) * exp(-abs(log(aT / aC)) * 1.5)
            results.append(FontMatchResult(family: c.family, bold: c.bold, score: s))
        }
        // Une seule entrée par famille : son meilleur style.
        var best: [String: FontMatchResult] = [:]
        for r in results where r.score > (best[r.family]?.score ?? -1) { best[r.family] = r }
        return Array(best.values.sorted { $0.score > $1.score }.prefix(top))
    }

    // MARK: Images d'encre (texte en blanc sur noir, recadrées au plus près)

    private static func gray(_ img: CGImage, _ w: Int, _ h: Int) -> [UInt8] {
        var buf = [UInt8](repeating: 255, count: w * h)
        buf.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.setFillColor(gray: 1, alpha: 1)                       // fond blanc sous les zones transparentes
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.interpolationQuality = .high
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return buf
    }

    private static func image(_ buf: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(buf) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Recadre sur les pixels d'encre (valeur > 127).
    private static func trimmed(_ buf: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where buf[y * w + x] > 127 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY, let img = image(buf, w, h) else { return nil }
        return img.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }

    /// Texte d'une photo ou d'une capture : seuil d'Otsu, l'encre est la classe la moins nombreuse.
    static func inkFromPhoto(_ img: CGImage) -> CGImage? {
        let w = img.width, h = img.height
        guard w > 2, h > 2 else { return nil }
        let g = gray(img, w, h)
        var hist = [Int](repeating: 0, count: 256)
        for v in g { hist[Int(v)] += 1 }
        let total = g.count
        let sum = (0..<256).reduce(0.0) { $0 + Double($1 * hist[$1]) }
        var sumB = 0.0, wB = 0, best = 0.0, thr = 127
        for t in 0..<256 {
            wB += hist[t]
            let wF = total - wB
            if wB == 0 { continue }
            if wF == 0 { break }
            sumB += Double(t * hist[t])
            let mB = sumB / Double(wB), mF = (sum - sumB) / Double(wF)
            let between = Double(wB) * Double(wF) * (mB - mF) * (mB - mF)
            if between > best { best = between; thr = t }
        }
        let dark = hist[0...thr].reduce(0, +)
        let inkIsDark = dark <= total - dark
        let ink = g.map { v -> UInt8 in (inkIsDark ? Int(v) <= thr : Int(v) > thr) ? 255 : 0 }
        return trimmed(ink, w, h)
    }

    /// Le même texte dessiné dans une police, en blanc sur noir.
    static func inkFromRender(_ text: String, _ font: CTFont) -> CGImage? {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard b.width > 1, b.height > 1 else { return nil }
        let w = Int(ceil(b.width)) + 8, h = Int(ceil(b.height)) + 8
        var buf = [UInt8](repeating: 0, count: w * h)
        buf.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.textPosition = CGPoint(x: 4 - b.minX, y: 4 - b.minY)
            CTLineDraw(line, ctx)
        }
        return trimmed(buf.map { $0 > 127 ? 255 : 0 }, w, h)
    }

    // MARK: Mesure

    private static func vector(_ img: CGImage, _ w: Int, _ h: Int) -> [Float] {
        var buf = [UInt8](repeating: 0, count: w * h)
        buf.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return buf.map { Float($0) / 255 }
    }

    /// Flou 3×3 appliqué deux fois : tolère un décalage d'un pixel ou deux entre les formes.
    private static func blur(_ v: [Float], _ w: Int, _ h: Int) -> [Float] {
        var a = v
        for _ in 0..<2 {
            var b = a
            for y in 0..<h {
                for x in 0..<w {
                    var s: Float = 0, n: Float = 0
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let xx = x + dx, yy = y + dy
                            if xx >= 0, xx < w, yy >= 0, yy < h { s += a[yy * w + xx]; n += 1 }
                        }
                    }
                    b[y * w + x] = s / n
                }
            }
            a = b
        }
        return a
    }

    /// Corrélation croisée normalisée, de -1 à 1.
    private static func ncc(_ a: [Float], _ b: [Float]) -> Double {
        let n = Float(a.count)
        let ma = a.reduce(0, +) / n, mb = b.reduce(0, +) / n
        var num: Float = 0, da: Float = 0, db: Float = 0
        for i in 0..<a.count {
            let x = a[i] - ma, y = b[i] - mb
            num += x * y; da += x * x; db += y * y
        }
        return da > 0 && db > 0 ? Double(num / (da * db).squareRoot()) : 0
    }
}
