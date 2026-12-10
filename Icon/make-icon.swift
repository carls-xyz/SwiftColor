// Dessine l'icône de SwiftColor (1024 px) : un éventail de trois nuanciers sur fond papier.
// Usage : swift Icon/make-icon.swift Icon/icon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

// Fond : carré arrondi de la grille d'icônes macOS (824 px centré, rayon ~185).
let bgRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.addPath(bgPath)
ctx.setFillColor(rgb(0xF6F5F2))
ctx.fillPath()
ctx.addPath(bgPath)
ctx.setStrokeColor(rgb(0xE2E1DC))
ctx.setLineWidth(4)
ctx.strokePath()

// Trois nuanciers en éventail autour d'un rivet commun.
let pivot = CGPoint(x: 512, y: 335)
let cards: [(angle: CGFloat, color: UInt32)] = [(24, 0xD9614C), (0, 0xF2C14E), (-24, 0x2A6F6A)]
for card in cards {
    ctx.saveGState()
    ctx.translateBy(x: pivot.x, y: pivot.y)
    ctx.rotate(by: card.angle * .pi / 180)
    let r = CGRect(x: -140, y: -70, width: 280, height: 520)
    let path = CGPath(roundedRect: r, cornerWidth: 44, cornerHeight: 44, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(rgb(card.color))
    ctx.fillPath()
    // Bande claire en bas, comme l'étiquette d'un nuancier.
    ctx.addPath(path)
    ctx.clip()
    ctx.setFillColor(rgb(0xFBFAF7))
    ctx.fill(CGRect(x: -140, y: -70, width: 280, height: 120))
    ctx.resetClip()
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.12))
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()
}

// Rivet.
let rivet = CGRect(x: pivot.x - 24, y: pivot.y - 24, width: 48, height: 48)
ctx.setFillColor(rgb(0x1D1D1F))
ctx.fillEllipse(in: rivet)
ctx.setFillColor(rgb(0xF6F5F2))
ctx.fillEllipse(in: rivet.insetBy(dx: 14, dy: 14))

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("Icône écrite : \(out)")
