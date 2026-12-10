import SwiftUI

/// Aperçu : la palette du générateur appliquée à une interface d'exemple, rôle par rôle.
struct PreviewView: View {
    @Environment(Store.self) private var store
    @State private var overrides: [Role: Int] = [:]

    enum Role: String, CaseIterable, Identifiable {
        case background = "Fond"
        case surface = "Surface"
        case text = "Texte"
        case accent = "Accent"
        case accent2 = "Second accent"
        var id: String { rawValue }
    }

    var body: some View {
        let pal = store.paletteRGB
        let roles = resolved(pal)
        let c = { (r: Role) -> RGB in pal.isEmpty ? RGB(0, 0, 0) : pal[min(roles[r] ?? 0, pal.count - 1)] }

        ScrollPage {
            PageHeader(title: "Aperçu", subtitle: "La palette du générateur et la typo de la page Typo sur une interface d'exemple, au texte fictif")

            HStack(spacing: 12) {
                ForEach(Role.allCases) { role in
                    // La pastille est hors du menu : macOS efface les formes dessinées dans le libellé d'un menu.
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4).fill(c(role).color).frame(width: 16, height: 16)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.hairline))
                        Menu(role.rawValue) {
                            ForEach(pal.indices, id: \.self) { i in
                                Button("\(pal[i].hex) · \(ColorNames.nearest(pal[i]))") { overrides[role] = i }
                            }
                        }
                        .fixedSize()
                    }
                    .help("Choisir la couleur du rôle « \(role.rawValue) »")
                }
                Spacer()
                Button("Automatique") { overrides = [:] }
                    .fixedSize()
                    .disabled(overrides.isEmpty)
                    .help("Revenir à la répartition automatique des rôles")
            }

            MockInterface(bg: c(.background), surface: c(.surface), text: c(.text), accent: c(.accent), accent2: c(.accent2), typo: store.typo)

            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle("Lisibilité des rôles").padding(.bottom, 4)
                    check("Texte sur fond", c(.text), c(.background), 4.5)
                    check("Texte sur surface", c(.text), c(.surface), 4.5)
                    check("Texte du bouton sur l'accent", rgbTextOn(c(.accent)), c(.accent), 4.5)
                    check("Accent sur fond (élément graphique)", c(.accent), c(.background), 3)
                }
            }
        }
    }

    private func rgbTextOn(_ c: RGB) -> RGB {
        CM.contrast(c, RGB(0, 0, 0)) >= CM.contrast(c, RGB(255, 255, 255)) ? RGB(0, 0, 0) : RGB(255, 255, 255)
    }

    private func check(_ label: String, _ fg: RGB, _ bg: RGB, _ minimum: Double) -> some View {
        let r = CM.contrast(fg, bg)
        return HStack {
            Text(label)
            Spacer()
            Text("\(r.formatted(.number.precision(.fractionLength(2)))):1").monospacedDigit().foregroundStyle(.secondary)
            Text(r >= minimum ? "Réussi" : "Échec")
                .foregroundStyle(r >= minimum ? Color.green : Color.red)
                .frame(width: 60, alignment: .trailing)
        }
        .font(.callout)
        .frame(height: 26)
    }

    /// Rôles automatiques : le plus clair en fond, le plus sombre en texte, le plus coloré en accent.
    private func resolved(_ pal: [RGB]) -> [Role: Int] {
        guard !pal.isEmpty else { return [:] }
        let byLight = pal.indices.sorted { CM.luminance(pal[$0]) > CM.luminance(pal[$1]) }
        var r: [Role: Int] = [:]
        r[.background] = byLight.first
        r[.text] = byLight.last
        let middle = Array(byLight.dropFirst().dropLast())
        r[.surface] = middle.first ?? byLight.first
        // Accent : la couleur la plus vive parmi celles qui ressortent sur le fond (3:1, seuil des éléments graphiques),
        // sinon la plus vive tout court. Le texte peut servir d'accent si rien d'autre ne ressort.
        let bg = pal[byLight[0]]
        let pool = Array(middle.dropFirst()) + [byLight.last!]
        let byChroma = pool.sorted { CM.oklch(pal[$0]).C > CM.oklch(pal[$1]).C }
        let readable = byChroma.filter { CM.contrast(pal[$0], bg) >= 3 }
        r[.accent] = readable.first ?? byChroma.first ?? byLight.last
        r[.accent2] = (readable + byChroma).first { $0 != r[.accent] } ?? r[.accent]
        for (role, i) in overrides where i < pal.count { r[role] = i }
        return r
    }
}

/// Interface d'exemple : barre de navigation, titre, boutons, graphique, cartes.
private struct MockInterface: View {
    let bg: RGB, surface: RGB, text: RGB, accent: RGB, accent2: RGB
    let typo: TypoSettings

    /// Police de titre (graisse de la page Typo) et police de texte.
    private func h(_ size: CGFloat) -> Font { Fonts.font(typo.heading, size: size, weight: typo.headingWeight) }
    private func b(_ size: CGFloat, _ weight: Int = 400) -> Font { Fonts.font(typo.body, size: size, weight: weight) }

    var body: some View {
        let ink = text.color
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4).fill(accent.color).frame(width: 18, height: 18)
                    Text("Atelier").font(h(15))
                }
                Spacer()
                ForEach(["Projets", "Palettes", "À propos"], id: \.self) { Text($0).font(b(13)).opacity(0.75) }
                Text("Connexion")
                    .font(b(13, 500))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ink.opacity(0.25)))
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 24)
            .frame(height: 56)
            .background(surface.color)

            HStack(alignment: .top, spacing: 32) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Des couleurs qui tiennent ensemble")
                        .font(h(30))
                    Text("Texte d'exemple pour juger la lecture d'un paragraphe courant sur le fond, avec une longueur de ligne habituelle.")
                        .font(b(14))
                        .opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        Text("Action principale")
                            .font(b(13, 500))
                            .foregroundStyle(accent.textOn)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(accent.color, in: RoundedRectangle(cornerRadius: 8))
                        Text("Secondaire")
                            .font(b(13, 500))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ink.opacity(0.3)))
                    }
                    .padding(.top, 6)
                }
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Graphique d'exemple").font(h(13))
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(Array([0.45, 0.7, 0.55, 0.95, 0.6, 0.8].enumerated()), id: \.offset) { i, h in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(i == 3 ? accent.color : accent2.color.opacity(0.55))
                                .frame(width: 22, height: 120 * h)
                        }
                    }
                    .frame(height: 120, alignment: .bottom)
                    Text("Données fictives").font(b(11)).opacity(0.6)
                }
                .foregroundStyle(ink)
                .padding(20)
                .background(surface.color, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(32)

            HStack(spacing: 16) {
                ForEach(["Carte un", "Carte deux", "Carte trois"], id: \.self) { title in
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 3).fill(title == "Carte un" ? accent.color : accent2.color).frame(width: 32, height: 4)
                        Text(title).font(h(14))
                        Text("Une courte description d'exemple.").font(b(12)).opacity(0.75)
                    }
                    .foregroundStyle(ink)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(surface.color, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
        .background(bg.color)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
    }
}
