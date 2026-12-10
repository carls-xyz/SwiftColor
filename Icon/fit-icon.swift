// Place une icône source (carré arrondi sur fond transparent) sur la grille d'icône macOS :
// canevas de 1024 px, carré arrondi de 824 px centré. L'ombre de la source est conservée.
// Usage : swift Icon/fit-icon.swift Icon/source.webp Icon/icon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    print("Usage : swift fit-icon.swift <source> <sortie.png>")
    exit(1)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let w = image.width, h = image.height

// 1. Repérer le carré arrondi : pixels opaques et sombres, ou opaques tout court s'il est clair.
var buf = [UInt8](repeating: 0, count: w * h * 4)
let probe = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
probe.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h {
    for x in 0..<w where buf[(y * w + x) * 4 + 3] > 240 {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    }
}
guard maxX > minX, maxY > minY else { print("Aucune forme opaque trouvée"); exit(1) }

// 2. Mettre ce carré à 824 px, centré dans 1024 px (lignes de la mémoire : y = 0 en haut).
let side = Double(max(maxX - minX + 1, maxY - minY + 1))
let scale = 824.0 / side
let cx = Double(minX + maxX + 1) / 2, cyTop = Double(minY + maxY + 1) / 2
let rect = CGRect(x: 512 - cx * scale,
                  y: 512 - (Double(h) - cyTop) * scale,
                  width: Double(w) * scale, height: Double(h) * scale)

let out = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
out.interpolationQuality = .high
out.draw(image, in: rect)

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print(String(format: "Carré trouvé : %d×%d px, échelle %.3f → %@", maxX - minX + 1, maxY - minY + 1, scale, args[2]))
