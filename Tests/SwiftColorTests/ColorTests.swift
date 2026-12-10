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
