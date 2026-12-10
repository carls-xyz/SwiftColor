import XCTest
@testable import SwiftColor

/// Chaque format exporté doit se relire à l'identique : mêmes couleurs, et les noms quand le format en porte.
final class ImportExportTests: XCTestCase {
    let palette = ["#2F80FA", "#F0C020", "#D9614C", "#1D1D1F", "#F4F3EF"].compactMap { RGB(hex: $0) }

    private func roundTrip(_ data: Data, ext: String) throws -> ImportedPalette {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).\(ext)")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try PaletteImport.load(url: url)
    }

    private func hexes(_ p: ImportedPalette) -> [String] { p.colors.map(\.rgb.hex) }

    func testTextFormatsRoundTrip() throws {
        for kind in [ExportKind.css, .scss, .tailwind, .json, .kotlin, .svg, .gpl, .hexList, .gradient] {
            let p = try roundTrip(Data(Export.text(kind, palette).utf8), ext: kind.ext)
            XCTAssertEqual(hexes(p), palette.map(\.hex), "\(kind)")
        }
    }

    func testNamesSurviveRoundTrip() throws {
        let items = Export.named(palette)
        let css = try roundTrip(Data(Export.text(.css, palette).utf8), ext: "css")
        XCTAssertEqual(css.colors.map(\.name), items.map { Optional($0.slug) })
        let json = try roundTrip(Data(Export.text(.json, palette).utf8), ext: "json")
        XCTAssertEqual(json.colors.map(\.name), items.map { Optional($0.label) })
        let gpl = try roundTrip(Data(Export.text(.gpl, palette).utf8), ext: "gpl")
        XCTAssertEqual(gpl.colors.map(\.name), items.map { Optional($0.label) })
    }

    func testASERoundTrip() throws {
        let p = try roundTrip(Export.ase(palette), ext: "ase")
        XCTAssertEqual(hexes(p), palette.map(\.hex))
        XCTAssertEqual(p.colors.map(\.name), Export.named(palette).map { Optional($0.label) })
    }

    func testCLRRoundTrip() throws {
        let data = try XCTUnwrap(Export.clr(palette, name: "Test"))
        let p = try roundTrip(data, ext: "clr")
        XCTAssertEqual(Set(hexes(p)), Set(palette.map(\.hex)))
    }

    func testBrokenASEIsRejected() {
        XCTAssertThrowsError(try PaletteImport.ase(Data("ASEF".utf8)))
        XCTAssertThrowsError(try PaletteImport.ase(Data("pas une palette".utf8)))
    }

    func testTextParsing() {
        let text = """
        :root { --primary: #2f80fa; }
        .a { color: rgb(240 192 32); }
        .b { background: hsl(9, 65%, 57%); }
        .c { color: oklch(0.6 0.15 250); }
        .d { border-color: #fff8; }
        <a href="#add-button">&#123;</a>
        """
        let found = PaletteImport.textColors(text)
        let hexes = found.map(\.rgb.hex)
        XCTAssertEqual(found.first?.name, "primary")
        XCTAssertEqual(hexes.first, "#2F80FA")
        XCTAssertTrue(hexes.contains("#F0C020"))
        XCTAssertTrue(hexes.contains("#FFFFFF"))           // #fff8 : alpha ignoré
        XCTAssertEqual(found.count, 5)                      // ni #add-button ni &#123;
        XCTAssertNil(found[1].name)                         // « color » n'est pas un nom de couleur
    }

    func testLabConversion() {
        XCTAssertEqual(PaletteImport.labToRGB(100, 0, 0).hex, "#FFFFFF")
        XCTAssertEqual(PaletteImport.labToRGB(0, 0, 0).hex, "#000000")
        XCTAssertEqual(PaletteImport.labToRGB(1, 0, 0).hex, "#FFFFFF")   // L sur 0–1, comme dans les .ase
    }

    func testDedupeKeepsFirstAndFillsName() {
        let c = RGB(hex: "#2F80FA")!
        let out = PaletteImport.dedupe([ImportedColor(name: nil, rgb: c), ImportedColor(name: "bleu", rgb: c)])
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out.first?.name, "bleu")
    }
}
