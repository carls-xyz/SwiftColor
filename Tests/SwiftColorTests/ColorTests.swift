import AppKit
import XCTest
@testable import SwiftColor

final class ColorMathTests: XCTestCase {
    func testHexParsingAndFormatting() {
        XCTAssertEqual(RGB(hex: "#2F80FA")?.hex, "#2F80FA")
        XCTAssertEqual(RGB(hex: "2f80fa")?.hex, "#2F80FA")
        XCTAssertEqual(RGB(hex: "#fff")?.hex, "#FFFFFF")
        XCTAssertNil(RGB(hex: "#12345"))
        XCTAssertNil(RGB(hex: "zzzzzz"))
    }

    func testOklabRoundTrip() {
        for _ in 0..<500 {
            let c = RGB(Double(Int.random(in: 0...255)), Double(Int.random(in: 0...255)), Double(Int.random(in: 0...255)))
            let o = CM.oklab(c)
            XCTAssertEqual(CM.fromOklab(o.L, o.a, o.b).hex, c.hex)
        }
    }

    func testHSLRoundTrip() {
        for hex in ["#2F80FA", "#000000", "#FFFFFF", "#D9614C", "#808080"] {
            let c = RGB(hex: hex)!, h = CM.hsl(c)
            XCTAssertEqual(CM.rgbFromHSL(h: h.h, s: h.s, l: h.l).hex, hex)
        }
    }

    func testContrast() {
        XCTAssertEqual(CM.contrast(RGB(0, 0, 0), RGB(255, 255, 255)), 21, accuracy: 0.01)
        XCTAssertEqual(CM.contrast(RGB(128, 128, 128), RGB(128, 128, 128)), 1, accuracy: 0.001)
    }

    /// Un fond gris moyen accepte un texte foncé : la variante doit exister et passer le seuil.
    func testAccessibleVariantOnMidGray() {
        for bg in ["#808080", "#9E9E9E", "#FFFFFF", "#000000", "#3366CC"] {
            let b = RGB(hex: bg)!
            let v = CM.accessible(fg: RGB(hex: "#2F80FA")!, bg: b, target: 4.5)
            XCTAssertNotNil(v, bg)
            if let v { XCTAssertGreaterThanOrEqual(CM.contrast(v, b), 4.5, bg) }
        }
    }

    func testGamutMappingKeepsLightnessAndHue() {
        let c = CM.fromOklch(0.7, 0.4, 145)
        let lch = CM.oklch(c)
        XCTAssertEqual(lch.L, 0.7, accuracy: 0.01)
        XCTAssertEqual(lch.h, 145, accuracy: 2)
    }
}

final class GeneratorTests: XCTestCase {
    func testLockedColorsAreKept() {
        let locked: [Int: RGB] = [0: RGB(hex: "#2F80FA")!, 3: RGB(hex: "#F0C020")!]
        for method in GenMethod.allCases {
            for _ in 0..<50 {
                let out = Generator.generate(count: 5, locked: locked, method: method)
                XCTAssertEqual(out.count, 5)
                XCTAssertEqual(out[0].hex, "#2F80FA")
                XCTAssertEqual(out[3].hex, "#F0C020")
            }
        }
    }

    func testAdjustWithNeutralSettingsIsIdentity() {
        for hex in ["#2F80FA", "#000000", "#FFFFFF", "#D9614C"] {
            let c = RGB(hex: hex)!
            XCTAssertEqual(Generator.adjust(c, hue: 0, sat: 1, light: 0, temp: 0).hex, hex)
        }
    }

    func testShadesContainTheColor() {
        let c = RGB(hex: "#2F80FA")!
        let s = Generator.shades(of: c)
        XCTAssertEqual(s.count, 13)
        XCTAssertTrue(s.contains { $0.hex == c.hex })
    }
}

final class TypeScaleTests: XCTestCase {
    func testScaleAndRem() {
        let t = TypoSettings()
        let steps = TypeScale.steps(t)
        XCTAssertEqual(steps.first { $0.id == "body" }?.px, 16)
        XCTAssertEqual(TypeScale.rem(16), "1rem")
        XCTAssertEqual(TypeScale.rem(20), "1.25rem")
        XCTAssertTrue(TypeScale.isLarge(24, weight: 400))
        XCTAssertTrue(TypeScale.isLarge(19, weight: 700))
        XCTAssertFalse(TypeScale.isLarge(19, weight: 400))
    }
}

final class PickFormatTests: XCTestCase {
    func testCopiedFormats() {
        let c = RGB(hex: "#2F80FA")!
        XCTAssertEqual(PickFormat.hex.text(c), "#2F80FA")
        XCTAssertEqual(PickFormat.rgb.text(c), "rgb(47 128 250)")
        XCTAssertTrue(PickFormat.hsl.text(c).hasPrefix("hsl(216 "))
        XCTAssertTrue(PickFormat.oklch.text(c).hasPrefix("oklch(0.6"))
        XCTAssertTrue(PickFormat.swiftui.text(c).hasPrefix("Color(red: 0.18"))
        // Chaque format copié doit pouvoir être relu par l'import de texte (sauf SwiftUI, en fractions).
        for f in [PickFormat.hex, .rgb, .oklch] {
            XCTAssertEqual(PaletteImport.textColors(f.text(c)).first?.rgb.hex, c.hex, f.rawValue)
        }
        // hsl() est arrondi à l'entier, comme dans la plupart des outils : une unité d'écart au plus par composante.
        let back = try! XCTUnwrap(PaletteImport.textColors(PickFormat.hsl.text(c)).first?.rgb)
        XCTAssertLessThanOrEqual(max(abs(back.r - c.r), abs(back.g - c.g), abs(back.b - c.b)), 1.5)
    }
}

final class ColorDragTests: XCTestCase {
    func testProviderCarriesSystemColorAndText() throws {
        let c = RGB(hex: "#2F80FA")!
        let p = ColorDrag.provider(c)
        XCTAssertEqual(p.registeredTypeIdentifiers, [NSPasteboard.PasteboardType.color.rawValue, "public.utf8-plain-text"])

        // La couleur système se relit à l'identique par macOS.
        let data = try XCTUnwrap(ColorDrag.colorPasteboardData(c))
        let pb = NSPasteboard(name: NSPasteboard.Name("SwiftColorTests.drag"))
        defer { pb.releaseGlobally() }
        pb.clearContents()
        pb.setData(data, forType: .color)
        let back = try XCTUnwrap(NSColor(from: pb).flatMap { RGB(nsColor: $0) })
        XCTAssertEqual(back.hex, c.hex)

        // Le texte est le code de la couleur.
        let done = expectation(description: "texte")
        _ = p.loadDataRepresentation(forTypeIdentifier: "public.utf8-plain-text") { d, _ in
            XCTAssertEqual(d.flatMap { String(data: $0, encoding: .utf8) }, ColorDrag.text(c))
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
    }

    func testDroppedTextBecomesAColor() {
        XCTAssertEqual(ColorDrag.color(fromDropped: "#2f80fa")?.hex, "#2F80FA")
        XCTAssertEqual(ColorDrag.color(fromDropped: "rgb(47 128 250)")?.hex, "#2F80FA")
        XCTAssertNil(ColorDrag.color(fromDropped: "pas une couleur"))
    }
}

final class GeneratorQualityTests: XCTestCase {
    private func maxContrast(_ p: [RGB]) -> Double {
        p.flatMap { a in p.map { CM.contrast(a, $0) } }.max() ?? 0
    }

    func testFreshPalettesHaveAReadablePairAndNoDuplicates() {
        for _ in 0..<500 {
            let p = Generator.generate(count: 5, locked: [:], method: .auto)
            XCTAssertGreaterThanOrEqual(maxContrast(p), 7, p.map(\.hex).joined(separator: " "))
            for i in p.indices { for j in p.indices where j > i {
                XCTAssertGreaterThanOrEqual(Generator.distance(p[i], p[j]), 0.06)
            } }
        }
    }

    func testLockedWhiteIsNotTheHueAnchor() {
        // Un blanc verrouillé en premier ne doit pas éteindre la palette : l'ancre est le bleu.
        let white = RGB(hex: "#FFFFFF")!, blue = RGB(hex: "#2F80FA")!
        var vivid = 0
        for _ in 0..<200 {
            let p = Generator.generate(count: 5, locked: [0: white, 1: blue], method: .analogue)
            vivid += p[2...].filter { CM.oklch($0).C >= 0.05 }.isEmpty ? 0 : 1
        }
        XCTAssertGreaterThan(vivid, 190)
    }

    func testAutoPicksASchemeThatFitsEveryLockedColor() {
        // Rouge et son opposé verrouillés : le mode Auto doit garder un schéma où les deux tombent juste.
        let red = RGB(hex: "#E63B2E")!
        let h = CM.oklch(red).h
        let opposite = CM.fromOklch(0.45, 0.12, h + 180)
        let p = Generator.generate(count: 5, locked: [0: red, 1: opposite], method: .auto)
        let lockedFlaws = Generator.flaws(p, locked: [0: red, 1: opposite], scheme: .complementaire)
        XCTAssertLessThan(lockedFlaws, 1)
    }

    func testFullyLockedPaletteIsReturnedAsIs() {
        let c = ["#111111", "#2F80FA", "#F0F1F2"].map { RGB(hex: $0)! }
        let out = Generator.generate(count: 3, locked: [0: c[0], 1: c[1], 2: c[2]], method: .auto)
        XCTAssertEqual(out.map(\.hex), c.map(\.hex))
    }
}

final class InspirationTests: XCTestCase {
    func testSearchURLs() {
        let c = RGB(hex: "#2F80FA")!
        XCTAssertEqual(Inspiration.dribbble(c, category: Inspiration.categories[0]).absoluteString,
                       "https://dribbble.com/shots/popular?color=2F80FA")
        XCTAssertEqual(Inspiration.dribbble(c, category: Inspiration.categories[1]).absoluteString,
                       "https://dribbble.com/shots/popular/web-design?color=2F80FA")
        XCTAssertEqual(Inspiration.pinterest(c).absoluteString,
                       "https://www.pinterest.com/search/pins/?q=palette%20%232F80FA")
        XCTAssertEqual(Inspiration.fontsInUse("Helvetica Neue").absoluteString,
                       "https://fontsinuse.com/search?terms=Helvetica%20Neue")
    }
}

final class SiteAnalysisTests: XCTestCase {
    private func t(_ fam: String, _ size: Double, _ chars: Int, tag: String = "p", weight: Int = 400, color: [Int] = [20, 20, 20]) -> SiteText {
        SiteText(family: fam, stack: "\(fam), sans-serif", size: size, weight: weight, color: color, chars: chars,
                 tag: tag, sample: "", rect: [0, 0, 10, 10], loaded: true)
    }

    func testNormalize() {
        XCTAssertEqual(SiteAnalysis.normalize("stripe.com")?.absoluteString, "https://stripe.com")
        XCTAssertEqual(SiteAnalysis.normalize(" http://exemple.fr/page ")?.absoluteString, "http://exemple.fr/page")
        XCTAssertNil(SiteAnalysis.normalize("pas une adresse"))
        XCTAssertNil(SiteAnalysis.normalize("localhost"))
    }

    func testHeadingAndBodyFonts() {
        let texts = [t("Inter", 16, 900), t("Inter", 14, 200), t("Fraunces", 48, 30, tag: "h1", weight: 600),
                     t("Fraunces", 28, 40, tag: "h2", weight: 600), t("Inter", 30, 10)]
        let f = SiteAnalysis.fonts(texts)
        XCTAssertEqual(f.body?.family, "Inter")
        XCTAssertEqual(f.body?.sizes.first, 16)
        XCTAssertEqual(f.heading?.family, "Fraunces")
        XCTAssertEqual(f.heading?.weights.first, 600)
    }

    func testSameFontForBothWhenNoHeading() {
        let f = SiteAnalysis.fonts([t("Inter", 16, 500)])
        XCTAssertEqual(f.heading?.family, "Inter")
    }

    func testAccentSkipsGreysAndTheBackground() {
        let white = RGB(255, 255, 255), ink = RGB(20, 20, 20)
        let controls = [SiteControl(bg: [255, 255, 255], fg: [20, 20, 20], area: 50_000),
                        SiteControl(bg: [83, 58, 253], fg: [255, 255, 255], area: 8_000),
                        SiteControl(bg: [120, 120, 120], fg: nil, area: 20_000)]
        XCTAssertEqual(SiteAnalysis.accent(controls, background: white, text: ink, theme: nil)?.hex, "#533AFD")
        XCTAssertEqual(SiteAnalysis.accent([], background: white, text: ink, theme: RGB(hex: "#E63B2E"))?.hex, "#E63B2E")
        XCTAssertNil(SiteAnalysis.accent([], background: white, text: ink, theme: nil))
    }

    func testTextColorIsTheMostWrittenOne() {
        let texts = [t("A", 16, 1000, color: [30, 30, 30]), t("A", 16, 100, color: [200, 0, 0])]
        XCTAssertEqual(SiteAnalysis.textColor(texts)?.hex, "#1E1E1E")
    }

    func testSystemFontMapsToAnInstalledFamily() {
        XCTAssertNotNil(SiteAnalysis.installedFamily(for: "-apple-system", stack: ""))
        XCTAssertEqual(SiteAnalysis.installedFamily(for: "georgia", stack: ""), "Georgia")
        XCTAssertNil(SiteAnalysis.installedFamily(for: "sohne-var", stack: ""))
    }
}

final class SiteFallbackTests: XCTestCase {
    func testFallbackIsTheFirstInstalledFontAfterTheMainOne() {
        XCTAssertEqual(SiteAnalysis.fallbackFamily("\"The Antiqua B Bold\", \"The Antiqua B Bold Fallback\", Georgia, \"Times Roman\", serif"), "Georgia")
        XCTAssertNil(SiteAnalysis.fallbackFamily("sohne-var, sans-serif"))
    }
}

final class SiteButtonFillTests: XCTestCase {
    /// Image 1440 × 900 : fond sombre, un bouton en dégradé vert, et une bande orange qui déborde d'un lien transparent.
    private func page() -> Pixels {
        let img = NSImage(size: NSSize(width: 1440, height: 900), flipped: true) { _ in
            NSColor(srgbRed: 0.01, green: 0.04, blue: 0.04, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 1440, height: 900).fill()
            let g = NSGradient(starting: NSColor(srgbRed: 0.61, green: 0.99, blue: 0, alpha: 1),
                               ending: NSColor(srgbRed: 0, green: 0.96, blue: 0.22, alpha: 1))!
            g.draw(in: NSBezierPath(roundedRect: NSRect(x: 700, y: 640, width: 190, height: 40), xRadius: 8, yRadius: 8), angle: 0)
            NSColor.white.setFill()
            NSRect(x: 750, y: 657, width: 90, height: 6).fill()     // le texte du bouton (≈ 20 % de l’intérieur)
            NSColor.orange.setFill()
            NSRect(x: 0, y: 100, width: 1440, height: 200).fill()   // illustration
            return true
        }
        return Pixels.load(img, maxSide: 1440)!
    }

    func testGradientButtonIsReadFromTheCapture() {
        let c = SiteControl(bg: nil, fg: [255, 255, 255], area: 7600, rect: [700, 640, 190, 40])
        let fill = SiteAnalysis.observedFill(c, in: page())
        XCTAssertNotNil(fill)
        XCTAssertGreaterThan(CM.oklch(fill!).C, 0.15)   // un vert franc
    }

    func testTransparentLinkOverArtworkIsIgnored() {
        let c = SiteControl(bg: nil, fg: [0, 0, 0], area: 4000, rect: [600, 180, 100, 40])
        XCTAssertNil(SiteAnalysis.observedFill(c, in: page()))
    }

    func testMediaCardIsIgnored() {
        let c = SiteControl(bg: nil, fg: nil, area: 7600, rect: [700, 640, 190, 40], media: true)
        XCTAssertNil(SiteAnalysis.observedFill(c, in: page()))
    }
}

final class ToolShortcutTests: XCTestCase {
    func testShortcutsAreStableAndUnique() {
        XCTAssertEqual(Tool.generator.shortcut, "1")
        XCTAssertEqual(Tool.mix.shortcut, "9")
        XCTAssertEqual(Tool.site.shortcut, "0")
        XCTAssertNil(Tool.names.shortcut)
        let keys = Tool.allCases.compactMap(\.shortcut)
        XCTAssertEqual(Set(keys).count, keys.count)
    }
}

final class PerformanceGuardTests: XCTestCase {
    func testNameSearchFindsByNameAndByCode() {
        XCTAssertTrue(ColorNames.search("ROUGE", limit: 5).results.isEmpty || ColorNames.search("rouge", limit: 5).total == ColorNames.search("ROUGE", limit: 5).total)
        let byName = ColorNames.search("tomato", limit: 5)
        XCTAssertTrue(byName.results.contains { $0.name.lowercased().contains("tomato") })
        let byCode = ColorNames.search("#ff6347", limit: 5)
        XCTAssertTrue(byCode.results.contains { $0.hex == "#FF6347" })
        XCTAssertEqual(ColorNames.search("zzzzqq", limit: 5).total, 0)
    }

    func testDisplayCopyShrinksPixelsNotPoints() {
        let big = NSImage(size: NSSize(width: 3000, height: 2000), flipped: false) { r in NSColor.red.setFill(); r.fill(); return true }
        let small = big.displayCopy(maxSide: 900)
        let cg = small.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        XCTAssertLessThanOrEqual(max(cg.width, cg.height), 900)
        XCTAssertEqual(small.size, big.size)
    }

    func testFontLookupFallsBackForUnknownFamily() {
        _ = Fonts.font("Police Qui N'Existe Pas", size: 14)
        _ = Fonts.font("Police Qui N'Existe Pas", size: 14)   // second appel : passe par le cache des absentes
        _ = Fonts.font("Helvetica Neue", size: 14, weight: 600)
    }
}
