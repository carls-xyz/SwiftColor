import AppKit
import Observation
import SwiftUI

enum Tool: String, CaseIterable, Identifiable {
    case generator = "Générateur"
    case library = "Bibliothèque"
    case preview = "Aperçu"
    case color = "Couleur"
    case image = "Image"
    case contrast = "Contraste"
    case typo = "Typo"
    case gradient = "Dégradé"
    case mix = "Mélange"
    case names = "Noms de couleurs"
    // En dernier pour ne pas décaler les raccourcis ⌘1–⌘9 existants ; placé après Image dans la barre latérale.
    case site = "Site"

    var id: String { rawValue }

    /// Touche du raccourci ⌘ de la page : 1 à 9 dans l'ordre de déclaration, 0 pour la dixième, rien au-delà.
    var shortcut: Character? {
        guard let i = Tool.allCases.firstIndex(of: self) else { return nil }
        if i < 9 { return Character("\(i + 1)") }
        return self == .site ? "0" : nil
    }

    static let paletteTools: [Tool] = [.generator, .library, .preview]
    static let colorTools: [Tool] = [.color, .image, .site, .contrast, .typo, .gradient, .mix, .names]

    var icon: String {
        switch self {
        case .generator: return "rectangle.split.3x1"
        case .library: return "books.vertical"
        case .preview: return "macwindow"
        case .color: return "eyedropper"
        case .image: return "photo"
        case .contrast: return "textformat"
        case .typo: return "textformat.size"
        case .gradient: return "drop.halffull"
        case .mix: return "paintpalette"
        case .names: return "list.bullet"
        case .site: return "globe"
        }
    }
}

struct GenColor: Identifiable, Codable, Equatable {
    var id = UUID()
    var hex: String
    var locked = false

    var rgb: RGB { RGB(hex: hex) ?? RGB(0, 0, 0) }
}

struct SavedPalette: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var colors: [String]
    var date = Date()

    var rgbs: [RGB] { colors.compactMap { RGB(hex: $0) } }
}

/// Une couleur prise à la pipette, pour l'historique.
struct PickedColor: Identifiable, Codable, Equatable {
    var id = UUID()
    var hex: String
    var date = Date()

    var rgb: RGB { RGB(hex: hex) ?? RGB(0, 0, 0) }
}

private struct SavedState: Codable {
    var generator: [GenColor]
    var method: GenMethod
    var library: [SavedPalette]
    var history: [[String]]
    /// Absent des sauvegardes faites avant la page Typo.
    var typo: TypoSettings?
    /// Absent des sauvegardes faites avant l'historique de la pipette.
    var picks: [PickedColor]?
}

/// État de l'app. Générateur, bibliothèque et historique sont sauvegardés dans
/// ~/Library/Application Support/SwiftColor/state.json.
@Observable
final class Store {
    /// Instance unique de l'app : la fenêtre, la barre de menus et le raccourci global la partagent.
    static let shared = Store()

    static let minColors = 2
    static let maxColors = 10

    var tool: Tool = .generator
    var base: RGB = RGB(47, 128, 250)   // le bleu de la pipette de l’icône

    var generator: [GenColor] = []
    var method: GenMethod = .auto
    var library: [SavedPalette] = []
    var history: [[String]] = []
    var vision: CM.CVDType = .normal
    var typo = TypoSettings()
    /// Couleurs prises à la pipette, la plus récente en premier.
    var picks: [PickedColor] = []
    static let maxPicks = 60

    var undoStack: [[GenColor]] = []
    var redoStack: [[GenColor]] = []

    // Feuilles
    var showExport = false
    var exportColors: [RGB] = []
    var exportTitle = "Palette"
    var showAdjust = false
    var showSave = false
    /// Palette lue dans un fichier, en attente d'être enregistrée ou ouverte.
    var pendingImport: ImportedPalette?
    var importError: String?
    /// Dernière analyse de la page Site (non sauvegardée).
    var siteReport: SiteReport?
    var siteAddress = ""
    /// Police installée la plus proche quand celle du site est absente : « titres » / « texte ».
    var siteNearest: [String: String] = [:]
    var siteMatching = false
    /// Dans le Store et non dans la vue : l'état survit quand on change de page pendant l'analyse.
    var siteLoading = false
    var siteError: String?
    /// Numéro de l'analyse en cours : un résultat d'une analyse précédente est ignoré.
    @ObservationIgnored var siteRun = 0

    @ObservationIgnored private var sampler: NSColorSampler?
    /// Ouvre la fenêtre principale (action `openWindow` de SwiftUI, fournie par les vues qui l'ont).
    @ObservationIgnored var openMainWindow: (() -> Void)?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var paletteRGB: [RGB] { generator.map(\.rgb) }
    var defaultPaletteName: String { "Palette \(library.count + 1)" }

    init() {
        load()
        if generator.isEmpty {
            generator = (0..<5).map { _ in GenColor(hex: "#000000") }
            generate(recordUndo: false)
        }
    }

    // MARK: Sauvegarde

    private var folder: URL {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("SwiftColor", isDirectory: true)
        // L'app s'appelait « Couleurs » : on reprend son dossier de données la première fois.
        let old = support.appendingPathComponent("Couleurs", isDirectory: true)
        if !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: old.path) {
            try? fm.copyItem(at: old, to: dir)
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func load() {
        if let data = try? Data(contentsOf: folder.appendingPathComponent("state.json")),
           let s = try? JSONDecoder().decode(SavedState.self, from: data) {
            generator = s.generator
            method = s.method
            library = s.library
            history = s.history
            if let t = s.typo { typo = t }
            picks = s.picks ?? []
            return
        }
        // Première version de l'app : une seule palette dans palette.json, reprise dans la bibliothèque.
        struct OldSwatch: Codable { var name: String; var hex: String }
        if let data = try? Data(contentsOf: folder.appendingPathComponent("palette.json")),
           let old = try? JSONDecoder().decode([OldSwatch].self, from: data), !old.isEmpty {
            library = [SavedPalette(name: "Palette importée", colors: old.map(\.hex))]
        }
    }

    func save() {
        let s = SavedState(generator: generator, method: method, library: library, history: history, typo: typo, picks: picks)
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: folder.appendingPathComponent("state.json"), options: .atomic)
        }
    }

    // MARK: Générateur

    private func pushUndo() {
        undoStack.append(generator)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(generator)
        generator = previous
        save()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(generator)
        generator = next
        save()
    }

    func generate(recordUndo: Bool = true) {
        guard generator.contains(where: { !$0.locked }) else { return }
        if recordUndo { pushUndo() }
        var locked: [Int: RGB] = [:]
        for (i, c) in generator.enumerated() where c.locked { locked[i] = c.rgb }
        let colors = Generator.generate(count: generator.count, locked: locked, method: method)
        for i in generator.indices where !generator[i].locked { generator[i].hex = colors[i].hex }
        recordHistory()
        save()
    }

    private func recordHistory() {
        let hexes = generator.map(\.hex)
        if history.first != hexes { history.insert(hexes, at: 0) }
        if history.count > 40 { history.removeLast(history.count - 40) }
    }

    func setColor(_ id: UUID, _ c: RGB) {
        guard let i = generator.firstIndex(where: { $0.id == id }), generator[i].hex != c.hex else { return }
        pushUndo()
        generator[i].hex = c.hex
        save()
    }

    func toggleLock(_ id: UUID) {
        guard let i = generator.firstIndex(where: { $0.id == id }) else { return }
        generator[i].locked.toggle()
        save()
    }

    func remove(_ id: UUID) {
        guard generator.count > Store.minColors else { return }
        pushUndo()
        generator.removeAll { $0.id == id }
        save()
    }

    /// Insère une couleur à `index` : le milieu (OKLab) de ses deux voisines, ou une variante de la voisine en bord.
    func insert(at index: Int) {
        guard generator.count < Store.maxColors else { return }
        pushUndo()
        let i = max(0, min(index, generator.count))
        let c: RGB
        if i > 0 && i < generator.count {
            c = CM.ramp(generator[i - 1].rgb, generator[i].rgb, n: 3, oklab: true)[1]
        } else {
            let neighbour = generator[i == 0 ? 0 : generator.count - 1].rgb
            let lch = CM.oklch(neighbour)
            c = CM.fromOklch(lch.L > 0.6 ? lch.L - 0.18 : lch.L + 0.18, lch.C, lch.h)
        }
        generator.insert(GenColor(hex: c.hex), at: i)
        save()
    }

    func move(_ id: UUID, to index: Int) {
        guard let from = generator.firstIndex(where: { $0.id == id }), from != index else { return }
        pushUndo()
        let item = generator.remove(at: from)
        generator.insert(item, at: min(index, generator.count))
        save()
    }

    /// Ajoute une couleur au bout du générateur. Renvoie false s'il est plein.
    @discardableResult
    func append(_ c: RGB) -> Bool {
        guard generator.count < Store.maxColors else { return false }
        pushUndo()
        generator.append(GenColor(hex: c.hex))
        save()
        return true
    }

    /// Bouton « Ajouter au générateur » : ajoute la couleur et affiche le générateur pour la voir en place.
    func addToGenerator(_ c: RGB) {
        guard append(c) else { return }
        tool = .generator
    }

    /// Remplace le générateur par ces couleurs (10 au plus) et l'affiche.
    func replaceGenerator(with colors: [RGB]) {
        guard !colors.isEmpty else { return }
        pushUndo()
        var list = colors.prefix(Store.maxColors).map { GenColor(hex: $0.hex) }
        while list.count < Store.minColors {
            let lch = CM.oklch(list[0].rgb)
            list.append(GenColor(hex: CM.fromOklch(lch.L > 0.6 ? lch.L - 0.3 : lch.L + 0.3, lch.C, lch.h).hex))
        }
        generator = list
        recordHistory()
        save()
        tool = .generator
    }

    func applyAdjusted(_ colors: [RGB]) {
        guard colors.count == generator.count else { return }
        pushUndo()
        for i in generator.indices { generator[i].hex = colors[i].hex }
        save()
    }

    // MARK: Bibliothèque

    func savePalette(name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        library.insert(SavedPalette(name: n.isEmpty ? defaultPaletteName : n, colors: generator.map(\.hex)), at: 0)
        save()
    }

    func open(_ p: SavedPalette) { replaceGenerator(with: p.rgbs) }

    func deleteSaved(_ id: UUID) {
        library.removeAll { $0.id == id }
        save()
    }

    func clearHistory() {
        history.removeAll()
        save()
    }

    // MARK: Import

    func openImportPanel() {
        let panel = NSOpenPanel()
        panel.message = "Palette Adobe (.ase), GIMP (.gpl), macOS (.clr), ou fichier texte : CSS, SCSS, JSON, Tailwind…"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importFile(url)
    }

    func importFile(_ url: URL) {
        do {
            pendingImport = try PaletteImport.load(url: url)
        } catch {
            importError = error.localizedDescription
        }
    }

    func saveImported(_ p: ImportedPalette, name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        library.insert(SavedPalette(name: n.isEmpty ? p.name : n, colors: p.colors.map(\.rgb.hex)), at: 0)
        save()
    }

    func openExport(_ colors: [RGB], title: String) {
        exportColors = colors
        exportTitle = title
        showExport = true
    }

    func exportGenerator() { openExport(paletteRGB, title: "Palette du générateur") }

    // MARK: Divers

    /// Pipette système macOS. Toute l'app s'efface pendant le choix (fenêtre et panneau de la barre de menus),
    /// pour ne masquer aucune partie de l'écran, puis revient comme elle était.
    /// `fromWindow` : lancée depuis la fenêtre (elle revient au premier plan) ; sinon depuis la barre de menus
    /// ou le raccourci global (l'app ne revient au premier plan que si « ouvrir après la pipette » est activé).
    func pickFromScreen(hideWindows fromWindow: Bool = true) {
        // Une seule loupe à la fois : un second appel verrait l'app déjà masquée et ne la ferait jamais revenir.
        guard sampler == nil else { return }
        // Le panneau de la barre de menus se ferme toujours avant la loupe.
        NSApp.windows.filter { $0.isVisible && $0 is NSPanel }.forEach { $0.orderOut(nil) }
        // Masquer l'app entière : macOS garde l'ordre des fenêtres et les rend telles quelles au retour.
        let wasHidden = NSApp.isHidden
        if !wasHidden { NSApp.hide(nil) }

        let s = NSColorSampler()
        sampler = s
        // Petite pause pour laisser les fenêtres disparaître avant la loupe.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            s.show { [weak self] color in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.sampler = nil
                    let rgb = color.flatMap { RGB(nsColor: $0) }
                    let opens = rgb != nil && !fromWindow && UserDefaults.standard.bool(forKey: Prefs.openAfterPick)
                    if fromWindow {
                        NSApp.unhide(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    } else if !opens, !wasHidden {
                        // Retour discret : les fenêtres réapparaissent sans voler le premier plan.
                        NSApp.unhideWithoutActivation()
                    }
                    if let rgb { self.picked(rgb, fromMenuBar: !fromWindow) }
                }
            }
        }
    }

    /// Une couleur vient d'être prise : elle devient la couleur courante et entre dans l'historique.
    /// Depuis la barre de menus, son code est copié si le réglage est activé.
    func picked(_ rgb: RGB, fromMenuBar: Bool) {
        base = rgb
        if picks.first?.hex != rgb.hex { picks.insert(PickedColor(hex: rgb.hex), at: 0) }
        if picks.count > Store.maxPicks { picks.removeLast(picks.count - Store.maxPicks) }
        if fromMenuBar, UserDefaults.standard.bool(forKey: Prefs.copyAfterPick) {
            let format = PickFormat(rawValue: UserDefaults.standard.string(forKey: Prefs.pickFormat) ?? "") ?? .hex
            copy(format.text(rgb))
        }
        save()
        // Depuis la barre de menus ou le raccourci : l'app s'ouvre sur la page Couleur, avec la couleur prise.
        if fromMenuBar, UserDefaults.standard.bool(forKey: Prefs.openAfterPick) {
            tool = .color
            showMainWindow()
        }
    }

    /// Ferme le panneau de la barre de menus et met la fenêtre principale au premier plan (la rouvre si elle est fermée).
    func showMainWindow() {
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.windows.filter { $0.isVisible && $0 is NSPanel }.forEach { $0.orderOut(nil) }
        if let main = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" && !($0 is NSPanel) }), main.isVisible || main.isMiniaturized {
            main.deminiaturize(nil)
            main.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func removePick(_ id: UUID) {
        picks.removeAll { $0.id == id }
        save()
    }

    func clearPicks() {
        picks.removeAll()
        save()
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
