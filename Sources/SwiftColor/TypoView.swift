import SwiftUI

/// Page Typo : une police de titre, une police de texte, une échelle de tailles, et leur code CSS.
struct TypoView: View {
    @Environment(Store.self) private var store
    @State private var tailwind = false

    private let weights: [(Int, String)] = [(400, "Normale"), (500, "Moyenne"), (600, "Semi-grasse"), (700, "Grasse")]

    var body: some View {
        @Bindable var store = store
        let t = store.typo
        let steps = TypeScale.steps(t)
        // Spécimen sur la palette : la couleur la plus claire en fond, la plus sombre en texte.
        let pal = store.paletteRGB.sorted { CM.luminance($0) > CM.luminance($1) }
        let bg = pal.first ?? RGB(255, 255, 255), ink = pal.last ?? RGB(0, 0, 0)
        let code = TypeScale.export(t, tailwind: tailwind)

        ScrollPage {
            PageHeader(title: "Typo", subtitle: "Associer une police de titre et une police de texte parmi celles de ton Mac, puis générer une échelle de tailles")

            HStack(alignment: .bottom, spacing: 16) {
                FontPickerButton(role: "Titres", family: $store.typo.heading)
                Button {
                    let h = store.typo.heading
                    store.typo.heading = store.typo.body
                    store.typo.body = h
                } label: { Image(systemName: "arrow.left.arrow.right") }
                    .help("Inverser titre et texte")
                    .padding(.bottom, 10)
                FontPickerButton(role: "Texte", family: $store.typo.body)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Graisse des titres").font(.caption).foregroundStyle(.secondary)
                    Picker("Graisse des titres", selection: $store.typo.headingWeight) {
                        ForEach(weights, id: \.0) { Text("\($0.1) (\($0.0))").tag($0.0) }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
            }

            // Sur sa propre ligne : à côté des sélecteurs, il sortait de la page à la largeur minimale.
            Menu {
                FontInspirationItems(heading: t.heading, bodyFont: t.body)
            } label: {
                Label("Voir ces polices en situation", systemImage: "magnifyingglass")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .foregroundStyle(Theme.accentText)
            .help("Chercher sur Fonts In Use des créations qui utilisent ces polices")

            Suggestions(heading: t.heading, bodyFont: $store.typo.body)

            ImageFontMatcher()

            // Spécimen : chaque pas de l'échelle, sur les couleurs de la palette du générateur.
            VStack(alignment: .leading, spacing: 14) {
                // Tailles réelles (pas de réduction pour tenir sur une ligne) : un titre trop long revient à la ligne.
                ForEach(steps.filter { $0.exponent > 0 }) { s in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text(s.label)
                            .font(.system(size: 11).monospacedDigit())
                            .opacity(0.5)
                            .frame(width: 44, alignment: .leading)
                        Text(s.id == "lead" ? "Un chapô pour introduire la page" : "Des couleurs bien choisies")
                            .font(Fonts.font(t.heading, size: s.px, weight: s.id == "lead" ? 400 : t.headingWeight))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text("Texte courant d'exemple pour juger la lecture : une ligne de longueur habituelle, avec des accents, des chiffres comme 2026 et une ponctuation « française » ; l'œil doit glisser sans accroc.")
                    .font(Fonts.font(t.body, size: t.base))
                    .lineSpacing(t.base * 0.4)
                    .frame(maxWidth: 640, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Petit texte : légendes, mentions et dates")
                    .font(Fonts.font(t.body, size: steps.last?.px ?? 12))
                    .opacity(0.75)
            }
            .foregroundStyle(ink.color)
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg.color, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
            .overlay(alignment: .topTrailing) {
                Text("Couleurs de la palette · \(CM.contrast(ink, bg).formatted(.number.precision(.fractionLength(1)))):1")
                    .font(.caption2)
                    .foregroundStyle(ink.color.opacity(0.6))
                    .padding(10)
            }

            HStack(alignment: .top, spacing: 20) {
                Panel {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("Échelle")
                        HStack(spacing: 12) {
                            Text("Texte").foregroundStyle(.secondary)
                            Slider(value: $store.typo.base, in: 12...24, step: 1).frame(width: 140)
                            Text("\(Int(t.base)) px").monospacedDigit().frame(width: 44, alignment: .leading)
                        }
                        Picker("Rapport", selection: $store.typo.ratio) {
                            ForEach(TypeScale.ratios, id: \.value) { r in
                                Text("\(r.name) · \(r.value.formatted(.number.precision(.fractionLength(3))))").tag(r.value)
                            }
                        }
                        .frame(width: 300)
                        Toggle("Titres fluides (clamp, de 360 à 1280 px d'écran)", isOn: $store.typo.fluid)
                    }
                }
                .frame(width: 360)

                Panel {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                        GridRow {
                            Text("Pas"); Text("px"); Text("rem"); Text("WCAG")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        ForEach(steps) { s in
                            let weight = s.exponent > 1 ? t.headingWeight : 400
                            GridRow {
                                Text(s.label)
                                Text(s.px.formatted(.number.precision(.fractionLength(1)))).monospacedDigit()
                                Text(TypeScale.rem(s.px)).font(.system(size: 12, design: .monospaced))
                                Text(TypeScale.isLarge(s.px, weight: weight) ? "grand texte (3:1)" : "texte courant (4,5:1)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionTitle("Code")
                        Picker("Format", selection: $tailwind) {
                            Text("CSS").tag(false)
                            Text("Tailwind v4").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 200)
                        Spacer()
                        CopyButton(text: code)
                    }
                    Text(code)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                    Text("Ces polices viennent de ton Mac : pour un site, il faut les servir toi-même ou via un service, et vérifier que leur licence autorise l'usage web.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: store.typo) { _, _ in store.save() }
    }
}

/// Polices de texte proposées pour le titre choisi ; un clic remplace la police de texte.
private struct Suggestions: View {
    let heading: String
    @Binding var bodyFont: String

    var body: some View {
        let list = Fonts.suggestions(forHeading: heading)
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Pour le texte, avec \(heading)", note: "règles : style contrasté, hauteurs d'x proches, famille avec italique")
            if list.isEmpty {
                Text("Aucune suggestion pour cette police.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
                    ForEach(list) { f in
                        Button { bodyFont = f.name } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Aa").font(Fonts.font(f.name, size: 22))
                                Text(f.name).font(.caption).lineLimit(1)
                                Text(f.style.rawValue).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(f.name == bodyFont ? Theme.selection : Theme.raised, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Utiliser \(f.name) pour le texte")
                    }
                }
            }
        }
    }
}

/// Bouton qui montre la police choisie dans son propre dessin ; il ouvre la liste des polices du Mac.
private struct FontPickerButton: View {
    let role: String
    @Binding var family: String
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(role).font(.caption).foregroundStyle(.secondary)
            Button { open = true } label: {
                HStack(spacing: 10) {
                    Text(family).font(Fonts.font(family, size: 17)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 220, minHeight: 40, alignment: .leading)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Choisir la police des \(role.lowercased())")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                FontList(selection: $family, close: { open = false })
            }
        }
    }
}

private struct FontList: View {
    @Binding var selection: String
    let close: () -> Void
    @State private var query = ""
    @State private var style: FontStyle = .all

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = Fonts.families.filter {
            (style == .all || $0.style == style) && (q.isEmpty || $0.name.localizedCaseInsensitiveContains(q))
        }
        VStack(alignment: .leading, spacing: 10) {
            TextField("Rechercher une police", text: $query).textFieldStyle(.roundedBorder)
            Picker("Style", selection: $style) {
                ForEach(FontStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            Text("\(list.count) police\(list.count > 1 ? "s" : "") installée\(list.count > 1 ? "s" : "")")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(list) { f in
                        Button {
                            selection = f.name
                            close()
                        } label: {
                            HStack {
                                Text(f.name).font(Fonts.font(f.name, size: 15)).lineLimit(1)
                                Spacer()
                                Text(f.style.rawValue).font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .frame(minHeight: 32)
                            .background(f.name == selection ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 360)
        }
        .padding(14)
        .frame(width: 340)
    }
}
