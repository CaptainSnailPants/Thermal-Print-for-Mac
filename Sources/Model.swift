import AppKit
import ImageIO
import SwiftUI

enum Align: String, CaseIterable, Identifiable {
    case left, center, right
    var id: String { rawValue }
    var ns: NSTextAlignment { [.left: .left, .center: .center, .right: .right][self]! }
    var icon: String { ["left": "text.alignleft", "center": "text.aligncenter", "right": "text.alignright"][rawValue]! }
}

/// Et element på lærredet: tekst eller foto. Koordinater i printer-pixels fra øverste venstre hjørne.
struct Item: Identifiable {
    enum Kind { case text, photo }
    var id = UUID()
    var kind: Kind
    var x: Double = 8
    var y: Double = 8
    var width: Double = Double(CatProtocol.width) - 16
    // Tekst
    var text = "Text"
    var font = "Helvetica"
    var size: Double = 36
    var bold = false
    var italic = false
    var underline = false
    var align = Align.left
    var lineSpacing: Double = 0
    // Foto
    var photo: CGImage?
    var brightness: Double = 0
    var contrast: Double = 1

    var label: String {
        kind == .photo ? "Photo" : (text.split(separator: "\n").first.map(String.init) ?? "Text")
    }
}

struct Preset: Identifiable, Hashable {
    let name: String
    let speed: Int  // lavere = hurtigere
    let level: Int  // sværtning 1–10
    var id: String { name }
}

let presets = [
    Preset(name: "Fast", speed: 16, level: 3),
    Preset(name: "Normal", speed: 32, level: 4),
    Preset(name: "Best", speed: 48, level: 6),
]

let fontFamilies = ["Helvetica", "Avenir Next", "Futura", "Gill Sans", "Georgia", "Times New Roman",
                    "American Typewriter", "Courier New", "Menlo", "Chalkboard SE", "Marker Felt", "Noteworthy"]
    .filter(NSFontManager.shared.availableFontFamilies.contains)

/// Vindues-tilstand. ObservableObject i stedet for @State, fordi @State-makroen kun findes med Xcode.
final class Model: ObservableObject {
    @Published var items: [Item] = []  // appen åbner med tomt papir
    @Published var selection: UUID? { didSet { if selection != editing { editing = nil } } }
    /// Tekstelementet, der redigeres direkte på papiret. Tomme tekster fjernes, når redigeringen slutter.
    @Published var editing: UUID? {
        didSet {
            if oldValue != editing { pending = nil }  // redigeringen sluttede uden ændringer
            guard let old = oldValue, old != editing, let i = items.firstIndex(where: { $0.id == old }),
                  items[i].kind == .text, items[i].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            items.remove(at: i)
        }
    }
    /// Snapshot fra før redigeringen startede. Bliver først et fortryd-trin, når teksten faktisk ændres,
    /// så en tom ny tekst eller et dobbeltklik uden at skrive ikke giver tomme trin.
    private var pending: (items: [Item], selection: UUID?, name: String)?
    @Published var speed = presets[1].speed
    @Published var level = Double(presets[1].level)
    /// Den preset, der passer til hastighed og sværtning; nil = brugerens egen sværtning ("Custom").
    var preset: Preset? { presets.first { $0.speed == speed && Double($0.level) == level } }
    func apply(_ p: Preset) { speed = p.speed; level = Double(p.level) }
    @Published var hovered: UUID?
    @Published var photoError: String?
    /// Vinduets fortryd-historik (sættes af ContentView).
    weak var undo: UndoManager?
    @Published var dither = Dither(rawValue: UserDefaults.standard.string(forKey: "photoDither") ?? "")
        .flatMap { Dither.choices.contains($0) ? $0 : nil } ?? .jarvis {
        didSet { UserDefaults.standard.set(dither.rawValue, forKey: "photoDither") }
    }
    @Published var choosingPhoto = false
    private var dragStart: CGPoint?

    func startEditing(_ id: UUID) {
        guard items.first(where: { $0.id == id })?.kind == .text else { return selection = id }
        selection = id
        guard editing != id else { return }
        let snapshot = items
        editing = id
        pending = (snapshot, id, "Typing")
    }

    /// Gemmer elementerne før en ændring, så den kan fortrydes (og gentages).
    func checkpoint(_ name: String) {
        guard let undo else { return }
        flushPending()
        let snapshot = items, selected = selection
        undo.registerUndo(withTarget: self) { $0.restore(snapshot, selection: selected, name: name) }
        undo.setActionName(name)
    }

    /// Kaldes, når teksten under redigering ændres første gang.
    func flushPending() {
        guard let p = pending, let undo else { return }
        pending = nil
        undo.registerUndo(withTarget: self) { $0.restore(p.items, selection: p.selection, name: p.name) }
        undo.setActionName(p.name)
    }

    private func restore(_ snapshot: [Item], selection selected: UUID?, name: String) {
        pending = nil
        checkpoint(name)
        editing = nil
        items = snapshot
        selection = snapshot.contains { $0.id == selected } ? selected : nil
    }

    /// Binding til en egenskab på et element. Med `name` bliver hver ændring et fortryd-trin
    /// (skydere kalder i stedet checkpoint, når trækket begynder).
    func binding<T: Equatable>(_ id: UUID, _ key: WritableKeyPath<Item, T>, undo name: String? = nil) -> Binding<T> {
        let fallback = items.first { $0.id == id }![keyPath: key]
        return Binding(get: { [weak self] in self?.items.first { $0.id == id }?[keyPath: key] ?? fallback },
                       set: { [weak self] value in
            guard let self, let i = self.items.firstIndex(where: { $0.id == id }), self.items[i][keyPath: key] != value else { return }
            if let name { self.checkpoint(name) }
            self.items[i][keyPath: key] = value
            if key == \Item.width { self.clampWidth(i) }
        })
    }

    /// Sværtning 1–10 omsat til printerens energy-værdi. Niveau 4 ≈ 11000, tæt på de 12000, der virkede.
    var energy: Int { 2000 + Int(level - 1) * 3000 }

    var selectedIndex: Int? { items.firstIndex { $0.id == selection } }

    func addText() {
        flushPending()
        selection = nil  // afslutter en anden redigering først
        let snapshot = items
        let item = Item(kind: .text, y: nextY, text: "")
        items.append(item)
        selection = item.id
        editing = item.id
        pending = (snapshot, nil, "New Text")
    }

    func addPhoto(url: URL, y: Double? = nil) {
        guard let photo = Self.loadPhoto(url) else {
            photoError = "“\(url.lastPathComponent)” could not be opened. Choose a JPEG, PNG, HEIC or another image file."
            return
        }
        if let i = selectedIndex, items[i].kind == .photo, y == nil {
            checkpoint("Replace Photo")
            items[i].photo = photo
            return
        }
        checkpoint("Insert Photo")
        let item = Item(kind: .photo, x: 0, y: y ?? nextY, width: Double(CatProtocol.width), photo: photo)
        items.append(item)
        selection = item.id
    }

    private var keyMonitor: Any?

    /// ⌫/⌦ sletter og piletaster flytter det valgte element (⇧ = 10 px) – men ikke når et felt,
    /// en knap eller listen har tastaturet.
    func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let responder = event.window?.firstResponder
            guard let self, self.selection != nil, self.editing == nil,
                  !(responder is NSText || responder is NSControl),  // også når lag-listen har fokus
                  event.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return event }
            let step = event.modifierFlags.contains(.shift) ? 10.0 : 1.0
            switch event.keyCode {
            case 51, 117: self.deleteSelected()
            case 123: self.nudge(-step, 0)
            case 124: self.nudge(step, 0)
            case 125: self.nudge(0, step)
            case 126: self.nudge(0, -step)
            default: return event
            }
            return nil
        }
    }

    func deleteSelected() {
        guard selectedIndex != nil else { return }
        checkpoint("Delete")
        items.removeAll { $0.id == selection }
        selection = nil
    }

    /// Kopi af det valgte element, lagt nederst på strimlen.
    func duplicate() {
        guard let i = selectedIndex else { return }
        checkpoint("Duplicate")
        var copy = items[i]
        copy.id = UUID()
        copy.y = nextY
        items.append(copy)
        selection = copy.id
    }

    func nudge(_ dx: Double, _ dy: Double) {
        guard let i = selectedIndex else { return }
        checkpoint("Move")
        items[i].x = min(max(0, items[i].x + dx), max(0, Double(CatProtocol.width) - items[i].width))
        items[i].y = max(0, items[i].y + dy)
    }

    /// Tekst printes altid over fotos, så rækkefølgen kan kun byttes med et element af samme slags.
    var canReorder: Bool {
        guard let i = selectedIndex else { return false }
        return items.filter { $0.kind == items[i].kind }.count > 1
    }

    func bringToFront() { if let i = selectedIndex { checkpoint("Bring to Front"); items.append(items.remove(at: i)) } }
    func sendToBack() { if let i = selectedIndex { checkpoint("Send to Back"); items.insert(items.remove(at: i), at: 0) } }

    func align(_ a: Align) {
        guard let i = selectedIndex else { return }
        checkpoint("Align")
        let free = Double(CatProtocol.width) - items[i].width
        items[i].x = [.left: 0, .center: (free / 2).rounded(), .right: free][a]!
    }

    func drag(_ id: UUID, by t: CGSize) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        selection = id
        if dragStart == nil { checkpoint("Move"); dragStart = CGPoint(x: items[i].x, y: items[i].y) }
        let maxX = max(0, Double(CatProtocol.width) - items[i].width)
        items[i].x = min(max(0, (dragStart!.x + t.width).rounded()), maxX)
        items[i].y = max(0, (dragStart!.y + t.height).rounded())
    }

    func endDrag() { dragStart = nil }

    private var resizeStart: (width: Double, height: Double, size: Double)?

    /// Kant: ændrer kun bredden. Hjørne: skalerer – fotos beholder proportioner, tekst får skriftstørrelsen med.
    func resize(_ id: UUID, by t: CGSize, corner: Bool) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        if resizeStart == nil {
            checkpoint("Resize")
            resizeStart = (items[i].width, max(1, Renderer.size(of: items[i]).height), items[i].size)
        }
        let start = resizeStart!
        let maxW = Double(CatProtocol.width) - items[i].x
        var scale = (start.width + t.width) / start.width
        if corner {
            let vertical = (start.height + t.height) / start.height
            if abs(vertical - 1) > abs(scale - 1) { scale = vertical }  // træk i den retning, der flytter mest
        }
        let width = min(max(24, (start.width * scale).rounded()), maxW)
        items[i].width = width
        if corner && items[i].kind == .text {
            items[i].size = min(max(10, (start.size * width / start.width).rounded()), 150)
        }
    }

    func endResize() { resizeStart = nil }

    func clampWidth(_ i: Int) {
        items[i].x = min(items[i].x, Double(CatProtocol.width) - items[i].width)
    }

    private var nextY: Double {
        (items.map { $0.y + Renderer.size(of: $0).height }.max() ?? 0) + 8
    }

    /// Indlæser og skalerer ned til max 1024 px, med EXIF-rotation anvendt.
    static func loadPhoto(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1024,
                    kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts)
    }
}
