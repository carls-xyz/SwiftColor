import AppKit
import SwiftUI

/// Hauteur minimale de la bande étiquette en bas de chaque colonne.
private let bandMinHeight: CGFloat = 76

struct GeneratorView: View {
    @Environment(Store.self) private var store
    @State private var spaceMonitor: Any?

    var body: some View {
        GeometryReader { geo in
            let count = max(store.generator.count, 1)
            let colWidth = geo.size.width / CGFloat(count)
            VStack(spacing: 0) {
                // Colonnes de couleur, avec les boutons d'insertion entre elles.
                GeometryReader { area in
                    HStack(spacing: 0) {
                        ForEach(Array(store.generator.enumerated()), id: \.element.id) { index, col in
                            GenColumn(color: col, index: index).frame(width: colWidth)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        ZStack {
                            ForEach(1..<count, id: \.self) { i in
                                InsertZone(index: i, height: area.size.height)
                                    .position(x: colWidth * CGFloat(i), y: area.size.height / 2)
                            }
                        }
                        .frame(width: area.size.width, height: area.size.height)
                    }
                }

                // Bandes étiquettes : une rangée commune, toutes à la hauteur de la plus haute,
                // pour que les noms longs s'affichent en entier sans décaler les colonnes.
                HStack(spacing: 0) {
                    ForEach(Array(store.generator.enumerated()), id: \.element.id) { index, col in
                        GenBand(color: col, index: index)
                            .frame(width: colWidth)
                            .frame(maxHeight: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .overlay(alignment: .top) {
            if store.vision != .normal { VisionBanner() }
        }
        // Espace génère quel que soit l'élément qui a le focus (après un clic dans la barre d'outils ou la barre
        // latérale aussi), sauf pendant la saisie d'un texte, dans une feuille ou dans une fenêtre flottante.
        .onAppear {
            guard spaceMonitor == nil else { return }
            spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 49, event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
                      let window = event.window, window === NSApp.mainWindow, window.attachedSheet == nil,
                      !(window.firstResponder is NSText) else { return event }
                if !event.isARepeat { store.generate() }
                return nil
            }
        }
        .onDisappear {
            if let m = spaceMonitor { NSEvent.removeMonitor(m) }
            spaceMonitor = nil
        }
        .toolbar { GeneratorToolbar() }
    }
}

private struct GeneratorToolbar: ToolbarContent {
    @Environment(Store.self) private var store

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Menu {
                Picker("Méthode", selection: Binding(get: { store.method }, set: { store.method = $0; store.save() })) {
                    ForEach(GenMethod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Text("Méthode : \(store.method.rawValue)")
            }
            .fixedSize()
            .help("Méthode de génération : harmonie utilisée pour les nouvelles couleurs")

            Menu {
                Picker("Vision", selection: Binding(get: { store.vision }, set: { store.vision = $0 })) {
                    ForEach(CM.CVDType.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Vision", systemImage: store.vision == .normal ? "eye" : "eye.trianglebadge.exclamationmark")
            }
            .help("Simuler un daltonisme")

            Button { store.undo() } label: { Label("Annuler", systemImage: "arrow.uturn.backward") }
                .disabled(!store.canUndo)
                .help("Annuler (⌘Z)")
            Button { store.redo() } label: { Label("Rétablir", systemImage: "arrow.uturn.forward") }
                .disabled(!store.canRedo)
                .help("Rétablir (⇧⌘Z)")

            Button { store.insert(at: store.generator.count) } label: { Label("Ajouter une couleur", systemImage: "plus") }
                .disabled(store.generator.count >= Store.maxColors)
                .help("Ajouter une couleur (10 au plus)")
            Button { store.showAdjust = true } label: { Label("Ajuster", systemImage: "slider.horizontal.3") }
                .help("Ajuster teinte, saturation, luminosité, température (⌘J)")
            Button { store.showSave = true } label: { Label("Enregistrer", systemImage: "bookmark") }
                .help("Enregistrer dans la bibliothèque (⌘S)")
            Button { store.exportGenerator() } label: { Label("Exporter", systemImage: "square.and.arrow.up") }
                .help("Exporter (⌘E)")
            PaletteInspirationMenu()
        }
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 8) {
                KeyCap("Espace")
                Button("Générer") { store.generate() }
                    .buttonStyle(.borderedProminent)
                    .help("Générer une palette (Espace ou ⌘G)")
            }
        }
    }
}

private struct VisionBanner: View {
    @Environment(Store.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            Text("Simulation : \(store.vision.rawValue)").font(.callout)
            AccentLink("Revenir à la vision normale") { store.vision = .normal }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
        .padding(.top, 12)
    }
}

/// Zone fine entre deux colonnes : au survol, un bouton pour insérer une couleur.
private struct InsertZone: View {
    @Environment(Store.self) private var store
    let index: Int
    let height: CGFloat
    @State private var hover = false

    var body: some View {
        ZStack {
            if hover && store.generator.count < Store.maxColors {
                Button { store.insert(at: index) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.raised))
                        .overlay(Circle().strokeBorder(Theme.hairline))
                }
                .buttonStyle(.plain)
                .help("Insérer une couleur ici")
            }
        }
        .frame(width: 36, height: max(height * 0.5, 40))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

private struct GenColumn: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let color: GenColor
    let index: Int

    @State private var hover = false
    @State private var showShades = false
    @State private var showEdit = false
    @State private var copied = false

    var body: some View {
        let shown = CM.simulate(color.rgb, store.vision)
        let ink = shown.textOn

        ZStack {
                Rectangle().fill(shown.color)
                VStack(spacing: 4) {
                    Group {
                        if store.generator.count > Store.minColors {
                            tool("xmark", "Retirer cette couleur") { store.remove(color.id) }
                        }
                        tool("square.stack", "Nuances de cette couleur") { showShades = true }
                            .popover(isPresented: $showShades, arrowEdge: .trailing) { ShadesPopover(color: color) }
                        tool("slider.horizontal.3", "Modifier la couleur") { showEdit = true }
                            .popover(isPresented: $showEdit, arrowEdge: .trailing) { EditPopover(color: color) }
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 15))
                            .frame(width: 36, height: 32)
                            .contentShape(Rectangle())
                            .draggable(color.id.uuidString) {
                                RoundedRectangle(cornerRadius: 8).fill(color.rgb.color).frame(width: 56, height: 56)
                            }
                            .help("Glisser sur une autre colonne pour déplacer")
                        tool(copied ? "checkmark" : "doc.on.doc", "Copier \(color.hex)") { copy() }
                    }
                    .opacity(hover ? 1 : 0)
                    .allowsHitTesting(hover)

                    tool(color.locked ? "lock.fill" : "lock.open",
                         color.locked ? "Déverrouiller (la couleur changera à la prochaine génération)" : "Verrouiller (la couleur restera à la prochaine génération)") {
                        store.toggleLock(color.id)
                    }
                    .opacity(hover || color.locked ? 1 : 0)
                    .allowsHitTesting(hover || color.locked)
                }
                .foregroundStyle(ink.opacity(0.78))
        }
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hover)
        .contextMenu {
            ColorContextMenu(rgb: color.rgb)
            Button(color.locked ? "Déverrouiller" : "Verrouiller") { store.toggleLock(color.id) }
            Button("Retirer") { store.remove(color.id) }.disabled(store.generator.count <= Store.minColors)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let s = items.first else { return false }
            if let id = UUID(uuidString: s) {
                store.move(id, to: index)          // une autre colonne : réordonner
                return true
            }
            if let rgb = ColorDrag.color(fromDropped: s) {
                store.setColor(color.id, rgb)      // une couleur (code ou pastille) : remplacer
                return true
            }
            return false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Couleur \(index + 1), \(color.hex), \(ColorNames.nearest(color.rgb))\(color.locked ? ", verrouillée" : "")")
    }

    private func tool(_ icon: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .frame(width: 36, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private func copy() {
        store.copy(color.hex)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

/// Bande étiquette sous une colonne : code (cliquer pour copier) et nom en entier, sur autant de lignes qu'il faut.
private struct GenBand: View {
    @Environment(Store.self) private var store
    let color: GenColor
    let index: Int
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(color.hex.dropFirst())
                .font(.system(size: 19, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(copied ? "Copié" : ColorNames.nearest(color.rgb))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: bandMinHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.band)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .overlay(alignment: .leading) {
            if index > 0 { Rectangle().fill(Theme.hairline).frame(width: 1) }
        }
        .contentShape(Rectangle())
        .colorDrag(color.rgb)
        .onTapGesture {
            store.copy(color.hex)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        }
        .help("Cliquer pour copier \(color.hex)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ShadesPopover: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let color: GenColor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nuances").font(.system(size: 13, weight: .medium)).padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(Array(Generator.shades(of: color.rgb).enumerated()), id: \.offset) { _, s in
                    Button {
                        store.setColor(color.id, s)
                        dismiss()
                    } label: {
                        HStack {
                            Text(s.hex).font(.system(size: 12, design: .monospaced))
                            Spacer()
                            if s.hex == color.hex { Image(systemName: "checkmark").font(.system(size: 11, weight: .medium)) }
                        }
                        .foregroundStyle(s.textOn)
                        .padding(.horizontal, 12)
                        .frame(width: 200, height: 28)
                        .background(s.color)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(12)
    }
}

private struct EditPopover: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let color: GenColor
    @State private var value = RGB(0, 0, 0)
    @State private var hex = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Modifier la couleur").font(.system(size: 13, weight: .medium))
            HStack(spacing: 8) {
                ColorPicker("Couleur", selection: colorBinding($value), supportsOpacity: false).labelsHidden()
                TextField("Code HEX", text: $hex)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(width: 110)
                    .onSubmit {
                        if let c = RGB(hex: hex) { value = c } else { hex = value.hex }
                    }
            }
            RoundedRectangle(cornerRadius: 8).fill(value.color).frame(height: 44)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }
                Button("Appliquer") {
                    // Le code tapé compte même sans appuyer sur Entrée.
                    store.setColor(color.id, RGB(hex: hex) ?? value)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 280)
        .onAppear { value = color.rgb; hex = color.hex }
        .onChange(of: value) { _, v in hex = v.hex }
    }
}
