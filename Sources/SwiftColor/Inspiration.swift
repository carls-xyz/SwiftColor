import AppKit
import SwiftUI

/// Recherches d'inspiration sur le web à partir des couleurs et des polices.
/// Seuls des sites dont la recherche a été vérifiée (10/12/2026) :
/// - Dribbble filtre vraiment par couleur, aussi dans une catégorie (sites, mobile…) ;
/// - Pinterest cherche des palettes autour d'un code (le site demande de se connecter) ;
/// - Fonts In Use montre des créations qui utilisent une police.
/// Behance ignore le filtre couleur dans l'adresse, et Typewolf n'a de page que pour les polices connues : écartés.
enum Inspiration {
    struct Category: Identifiable {
        let label: String
        let slug: String?
        var id: String { label }
    }

    static let categories: [Category] = [
        Category(label: "Tout", slug: nil),
        Category(label: "Sites web", slug: "web-design"),
        Category(label: "Applis mobiles", slug: "mobile"),
        Category(label: "Identité visuelle", slug: "branding"),
        Category(label: "Illustration", slug: "illustration")
    ]

    /// Créations Dribbble où la couleur domine.
    static func dribbble(_ c: RGB, category: Category) -> URL {
        var path = "https://dribbble.com/shots/popular"
        if let slug = category.slug { path += "/\(slug)" }
        var comps = URLComponents(string: path)!
        comps.queryItems = [URLQueryItem(name: "color", value: String(c.hex.dropFirst()))]
        return comps.url!
    }

    /// Palettes Pinterest autour de la couleur.
    static func pinterest(_ c: RGB) -> URL {
        var comps = URLComponents(string: "https://www.pinterest.com/search/pins/")!
        comps.queryItems = [URLQueryItem(name: "q", value: "palette \(c.hex)")]
        return comps.url!
    }

    /// Créations qui utilisent la police (archive Fonts In Use).
    static func fontsInUse(_ family: String) -> URL {
        var comps = URLComponents(string: "https://fontsinuse.com/search")!
        comps.queryItems = [URLQueryItem(name: "terms", value: family)]
        return comps.url!
    }

    static func open(_ url: URL) { NSWorkspace.shared.open(url) }

    /// Pastille colorée pour les menus (une image non « modèle », sinon macOS la peint en gris).
    static func swatch(_ c: RGB) -> NSImage {
        let img = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1).setFill()
            path.fill()
            NSColor.black.withAlphaComponent(0.15).setStroke()
            path.stroke()
            return true
        }
        img.isTemplate = false
        return img
    }
}

/// Entrées de menu pour une couleur : Dribbble par catégorie, puis Pinterest.
struct ColorInspirationItems: View {
    let rgb: RGB

    var body: some View {
        Section("Dribbble, créations où domine \(rgb.hex)") {
            ForEach(Inspiration.categories) { cat in
                Button(cat.label) { Inspiration.open(Inspiration.dribbble(rgb, category: cat)) }
            }
        }
        Section("Pinterest") {
            Button("Palettes autour de \(rgb.hex) (connexion demandée)") { Inspiration.open(Inspiration.pinterest(rgb)) }
        }
    }
}

/// Entrées de menu pour les polices de la page Typo.
struct FontInspirationItems: View {
    let heading: String
    let bodyFont: String

    var body: some View {
        Section("Fonts In Use, créations qui utilisent la police") {
            Button("\(heading) (titres)") { Inspiration.open(Inspiration.fontsInUse(heading)) }
            if bodyFont != heading {
                Button("\(bodyFont) (texte)") { Inspiration.open(Inspiration.fontsInUse(bodyFont)) }
            }
        }
    }
}

/// Menu « Inspiration » du générateur : chaque couleur de la palette, puis les polices de la page Typo.
struct PaletteInspirationMenu: View {
    @Environment(Store.self) private var store

    var body: some View {
        Menu {
            Section("Couleurs de la palette") {
                ForEach(Array(store.generator.enumerated()), id: \.element.id) { _, g in
                    Menu {
                        ColorInspirationItems(rgb: g.rgb)
                    } label: {
                        Label {
                            Text("\(g.rgb.hex)  \(ColorNames.nearest(g.rgb))")
                        } icon: {
                            Image(nsImage: Inspiration.swatch(g.rgb))
                        }
                    }
                }
            }
            FontInspirationItems(heading: store.typo.heading, bodyFont: store.typo.body)
        } label: {
            Label("Inspiration", systemImage: "magnifyingglass")
        }
        .help("Chercher sur le web des créations avec ces couleurs ou ces polices")
    }
}
