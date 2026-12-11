import AppKit

/// Pixels RGBA d'une image, réduite pour l'analyse.
struct Pixels {
    let w: Int
    let h: Int
    let data: [UInt8]

    static func load(_ image: NSImage, maxSide: Int) -> Pixels? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, Double(maxSide) / Double(max(cg.width, cg.height)))
        let w = max(1, Int(Double(cg.width) * scale))
        let h = max(1, Int(Double(cg.height) * scale))
        // sRGB explicite : les photos sont souvent en Display P3, et les hex de l'app sont en sRGB.
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ok = buf.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: srgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Pixels(w: w, h: h, data: buf) : nil
    }

    /// Couleur du pixel (x, y), origine en haut à gauche.
    func color(x: Int, y: Int) -> RGB {
        let i = (y * w + x) * 4
        return RGB(Double(data[i]), Double(data[i + 1]), Double(data[i + 2]))
    }
}

extension NSImage {
    /// Copie réduite pour l'affichage : dessiner une photo de plusieurs millions de pixels à chaque image
    /// du défilement ou du redimensionnement fait saccader la fenêtre. `maxSide` en pixels.
    func displayCopy(maxSide: CGFloat) -> NSImage {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return self }
        let longest = CGFloat(max(cg.width, cg.height))
        guard longest > maxSide else { return self }
        let k = maxSide / longest
        let w = Int(CGFloat(cg.width) * k), h = Int(CGFloat(cg.height) * k)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return self }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = ctx.makeImage() else { return self }
        // Taille en points inchangée : la mise en page ne bouge pas.
        return NSImage(cgImage: out, size: size)
    }
}

/// Extraction de couleurs dominantes par k-means (initialisation k-means++).
enum Extract {
    static func d2(_ a: RGB, _ b: RGB) -> Double {
        (a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b)
    }

    static func kmeans(_ px: [RGB], k: Int, iters: Int = 12) -> [(color: RGB, count: Int)] {
        guard let first = px.randomElement() else { return [] }
        var centers: [RGB] = [first]
        while centers.count < k {
            let d = px.map { p in centers.map { d2(p, $0) }.min() ?? 0 }
            let sum = d.reduce(0, +)
            if sum <= 0 { break }
            var r = Double.random(in: 0..<sum)
            var i = 0
            while i < d.count - 1 && r >= d[i] { r -= d[i]; i += 1 }
            centers.append(px[i])
        }
        var counts = [Int](repeating: 0, count: centers.count)
        for _ in 0..<iters {
            var acc = [(r: Double, g: Double, b: Double, n: Int)](repeating: (0, 0, 0, 0), count: centers.count)
            for p in px {
                var bi = 0
                var bd = Double.infinity
                for (i, c) in centers.enumerated() {
                    let d = d2(p, c)
                    if d < bd { bd = d; bi = i }
                }
                acc[bi].r += p.r; acc[bi].g += p.g; acc[bi].b += p.b; acc[bi].n += 1
            }
            for i in centers.indices where acc[i].n > 0 {
                let n = Double(acc[i].n)
                centers[i] = RGB(acc[i].r / n, acc[i].g / n, acc[i].b / n)
            }
            counts = acc.map { $0.n }
        }
        return zip(centers, counts)
            .filter { $0.1 > 0 }
            .map { (color: $0.0, count: $0.1) }
            .sorted { $0.count > $1.count }
    }
}
