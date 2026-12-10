import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Glisser une couleur hors de l'app. L'élément glissé porte :
/// - une couleur système (NSColor), que les puits de couleur, Pages, Keynote ou Xcode reçoivent comme couleur ;
/// - son code en texte, dans le format choisi dans la barre de menus, pour un éditeur ou un champ texte.
enum ColorDrag {
    /// Texte glissé : le format de copie de la barre de menus (HEX par défaut).
    static func text(_ rgb: RGB) -> String {
        let format = PickFormat(rawValue: UserDefaults.standard.string(forKey: Prefs.pickFormat) ?? "") ?? .hex
        return format.text(rgb)
    }

    static func provider(_ rgb: RGB) -> NSItemProvider {
        let provider = NSItemProvider()
        // Couleur système d'abord : une app qui comprend les couleurs la préfère au texte.
        if let data = colorPasteboardData(rgb) {
            provider.registerDataRepresentation(forTypeIdentifier: NSPasteboard.PasteboardType.color.rawValue, visibility: .all) { done in
                done(data, nil)
                return nil
            }
        }
        let text = text(rgb)
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
            done(Data(text.utf8), nil)
            return nil
        }
        provider.suggestedName = rgb.hex
        return provider
    }

    /// Données de la couleur au format exact que macOS utilise sur un presse-papiers : on les fait produire
    /// par NSColor sur un presse-papiers privé et temporaire (celui de l'utilisateur n'est jamais touché).
    static func colorPasteboardData(_ rgb: RGB) -> Data? {
        let color = NSColor(srgbRed: rgb.r / 255, green: rgb.g / 255, blue: rgb.b / 255, alpha: 1)
        let pb = NSPasteboard(name: NSPasteboard.Name("io.github.carls-xyz.SwiftColor.drag"))
        defer { pb.releaseGlobally() }
        pb.clearContents()
        pb.writeObjects([color])
        return pb.data(forType: .color)
    }

    /// Couleur lue dans un texte déposé (« #2F80FA », « rgb(47 128 250) »…), ou nil.
    static func color(fromDropped text: String) -> RGB? {
        PaletteImport.textColors(text).first?.rgb
    }
}

/// Aperçu affiché sous le pointeur pendant le glisser.
private struct DragChip: View {
    let rgb: RGB

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 6).fill(rgb.color).frame(width: 28, height: 28)
            Text(rgb.hex).font(.system(size: 12, weight: .medium, design: .monospaced))
        }
        .padding(6)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10))
    }
}

extension View {
    /// Rend la vue glissable hors de l'app comme la couleur `rgb`.
    func colorDrag(_ rgb: RGB) -> some View {
        onDrag { ColorDrag.provider(rgb) } preview: { DragChip(rgb: rgb) }
    }
}
