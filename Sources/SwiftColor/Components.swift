import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Jetons de l'interface : neutres « papier » légèrement chauds, un seul accent : le bleu de la pipette
/// de l'icône (#2F80FA), décliné pour rester lisible (≥ 4,5:1) selon l'usage.
enum Theme {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }

    /// Remplissage des boutons principaux (texte blanc : 4,75:1).
    static let tint = Color(nsColor: NSColor(hex: 0x1A6EE6))
    /// Accent utilisé comme couleur de texte : 5,66:1 sur le fond clair, 5,18:1 sur le fond sombre.
    static let accentText = dynamic(0x0059D0, 0x3889FF)
    /// Fond d'une ligne sélectionnée : l'accent à 10 % (clair) ou 16 % (sombre),
    /// pour que le texte d'accent y garde 4,6:1.
    static let selection = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(hex: 0x1A6EE6).withAlphaComponent(dark ? 0.16 : 0.10)
    })
    static let canvas = dynamic(0xF4F3EF, 0x19191B)
    static let raised = dynamic(0xFBFAF7, 0x232326)
    static let sidebar = dynamic(0xECEAE4, 0x141416)
    /// Bande « étiquette » sous chaque couleur, la signature de l'app.
    static let band = dynamic(0xFBFAF7, 0x1F1F22)
    static let hairline = Color.primary.opacity(0.09)
}

struct PageHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 22, weight: .medium))
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

struct SectionTitle: View {
    let text: String
    var note: String? = nil

    init(_ text: String, note: String? = nil) {
        self.text = text
        self.note = note
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text).font(.system(size: 15, weight: .medium))
            if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
        }
    }
}

/// Surface surélevée : fond opaque, filet, rayon 14.
struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
    }
}

/// Page défilante commune aux outils.
struct ScrollPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) { content }
                .padding(32)
                .frame(maxWidth: 980, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
    }
}

struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.18)))
    }
}

/// Menu contextuel commun à toutes les couleurs.
struct ColorContextMenu: View {
    @Environment(Store.self) private var store
    let rgb: RGB

    var body: some View {
        Button("Copier \(rgb.hex)") { store.copy(rgb.hex) }
        Button("Ouvrir dans Couleur") { store.base = rgb; store.tool = .color }
        Button("Ajouter au générateur") { store.addToGenerator(rgb) }
            .disabled(store.generator.count >= Store.maxColors)
    }
}

/// Étiquette de nuancier : la couleur, puis une bande papier avec le code et le nom.
/// Par défaut, un clic ouvre la couleur dans la page Couleur.
struct SwatchLabel: View {
    @Environment(Store.self) private var store
    let rgb: RGB
    var caption: String? = nil
    var width: CGFloat = 96
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(rgb.color).frame(height: (width * 0.6).rounded())
            VStack(alignment: .leading, spacing: 2) {
                Text(rgb.hex).font(.system(size: 11, weight: .medium, design: .monospaced))
                // Nom en entier : 2 lignes réservées pour aligner les cartes, plus si le nom l'exige.
                Text(caption ?? ColorNames.nearest(rgb))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(nil)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .topLeading)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Theme.band)
        }
        .frame(width: width)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
        .contentShape(Rectangle())
        .onTapGesture {
            if let action { action() } else { store.base = rgb; store.tool = .color }
        }
        .colorDrag(rgb)
        .contextMenu { ColorContextMenu(rgb: rgb) }
        .help(action == nil ? "Ouvrir \(rgb.hex) dans Couleur" : rgb.hex)
    }
}

/// Bande de couleurs ; chaque segment est cliquable si `onPick` est fourni.
struct Strip: View {
    let colors: [RGB]
    var height: CGFloat = 44
    var marked: RGB? = nil
    var onPick: ((RGB) -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, c in
                Rectangle()
                    .fill(c.color)
                    .overlay {
                        if let marked, marked.hex == c.hex {
                            Circle().fill(c.textOn).frame(width: 6, height: 6)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onPick?(c) }
                    .colorDrag(c)
                    .help(c.hex)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
    }
}

/// Bouton « Copier » qui confirme brièvement la copie.
struct CopyButton: View {
    @Environment(Store.self) private var store
    let text: String
    var label = "Copier"
    @State private var done = false

    var body: some View {
        Button(done ? "Copié" : label) {
            store.copy(text)
            done = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { done = false }
        }
        .frame(minWidth: 64)
    }
}

/// Ligne de choix dans une liste (barre latérale, formats d'export) : état actif teinté de l'accent.
struct ChoiceRow: View {
    let title: String
    var icon: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).frame(width: 20)
                }
                Text(title).lineLimit(1)
            }
            .foregroundStyle(selected ? Theme.accentText : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .padding(.horizontal, 8)
            .background(selected ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Lien d'action discret, dans la couleur d'accent (pas le bleu système).
struct AccentLink: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) { Text(title).foregroundStyle(Theme.accentText) }
            .buttonStyle(.plain)
    }
}

/// Ligne libellé · valeur · copier.
struct ValueRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(.secondary).frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            CopyButton(text: value)
        }
        .frame(height: 28)
    }
}
