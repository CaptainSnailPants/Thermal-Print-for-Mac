import SwiftUI
import UniformTypeIdentifiers

@main
struct TinyPrintApp: App {
    // Ét vindue og én printerforbindelse; menuerne og vinduet deler dem.
    private let m = Model()
    private let printer = CatPrinter()

    var body: some Scene {
        Window("Thermal Print", id: "main") { ContentView(m: m, printer: printer) }
            .defaultSize(width: 900, height: 780)
            .commands { AppCommands(m: m, printer: printer) }
        Settings { SettingsView(m: m) }
    }
}

extension CatPrinter {
    func printStrip(_ m: Model) {
        print(CatProtocol.job(rows: Renderer.rows(m.items, dither: m.dither), energy: m.energy, speed: m.speed))
    }

    /// Alle ditherprofiler under hinanden, med første foto på papiret eller et testbillede.
    func printDitherTest(_ m: Model) {
        let photo = m.items.first { $0.kind == .photo && $0.photo != nil }
        print(CatProtocol.job(rows: TestSheet.rows(photo: photo, level: Int(m.level)), energy: m.energy, speed: m.speed))
    }
}

struct AppCommands: Commands {
    @ObservedObject var m: Model
    @ObservedObject var printer: CatPrinter

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Text") { m.addText() }.keyboardShortcut("t")
            Button("Insert Photo…") { m.choosingPhoto = true }.keyboardShortcut("o")
        }
        CommandGroup(replacing: .printItem) {
            Button("Print") { printer.printStrip(m) }
                .keyboardShortcut("p")
                .disabled(printer.busy || m.items.isEmpty)
            Button("Stop Printing") { printer.stop() }
                .keyboardShortcut(".")
                .disabled(!printer.busy)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Duplicate") { m.duplicate() }.keyboardShortcut("d").disabled(m.selection == nil)
            Button("Delete Item") { m.deleteSelected() }.disabled(m.selection == nil || m.editing != nil)
        }
        CommandGroup(replacing: .help) {}
        CommandMenu("Arrange") {
            Group {
                Group {
                    Button("Bring to Front") { m.bringToFront() }
                        .keyboardShortcut("f", modifiers: [.command, .option, .shift])
                    Button("Send to Back") { m.sendToBack() }
                        .keyboardShortcut("b", modifiers: [.command, .option, .shift])
                }
                .disabled(!m.canReorder)
                Divider()
                Button("Align Left") { m.align(.left) }
                Button("Align Center") { m.align(.center) }
                Button("Align Right") { m.align(.right) }
            }
            .disabled(m.selection == nil)
        }
        CommandMenu("Printer") {
            Button("Search for Printers") { printer.discover() }
                .keyboardShortcut("r")
                .disabled(printer.discovering)
            Toggle("Show All Bluetooth Devices", isOn: $printer.showAll)
            Divider()
            Button("Print Dither Test") { printer.printDitherTest(m) }
                .disabled(printer.busy)
        }
    }
}

struct ContentView: View {
    @ObservedObject var m: Model
    let printer: CatPrinter
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(m: m, printer: printer)
                .frame(width: 300)
            Divider()
            PaperView(m: m)
        }
        .frame(minWidth: 760, minHeight: 560)
        .onAppear {
            m.undo = undoManager
            m.installKeys()
        }
        .onChange(of: undoManager) { _, new in m.undo = new }
        .onReceive(m.$items.dropFirst()) { _ in printer.clearResult() }
        .fileImporter(isPresented: $m.choosingPhoto, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { m.addPhoto(url: url) }
        }
        .alert("Photo Couldn’t Be Opened", isPresented: Binding(get: { m.photoError != nil }, set: { if !$0 { m.photoError = nil } })) {
            Button("OK") {}
        } message: {
            Text(m.photoError ?? "")
        }
    }
}

/// Venstre kolonne: tilføj, lag, egenskaber og print. Printpanelet sidder altid nederst.
struct Sidebar: View {
    @ObservedObject var m: Model
    let printer: CatPrinter

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { m.addText() } label: { Label("Text", systemImage: "textformat") }
                    .help("New text (⌘T)")
                Button { m.choosingPhoto = true } label: { Label("Photo", systemImage: "photo") }
                    .help("Insert a photo (⌘O)")
                Spacer()
            }
            .padding(12)

            if !m.items.isEmpty {
                List(selection: $m.selection) {
                    ForEach(m.items.reversed()) { item in
                        Label(item.label, systemImage: item.kind == .photo ? "photo" : "textformat").tag(item.id)
                    }
                }
                .frame(height: min(CGFloat(m.items.count) * 26 + 12, 150))
                Divider()
            }

            ScrollView {
                if let id = m.selection, m.selectedIndex != nil {
                    Inspector(m: m, id: id).padding(12)
                } else {
                    Tips(hasItems: !m.items.isEmpty).padding(12)
                }
            }
            .frame(maxHeight: .infinity)

            Divider()
            PrintPanel(m: m, printer: printer).padding(12)
        }
    }
}

/// Indstillinger (⌘,): hvordan fotos omsættes til sort/hvid.
struct SettingsView: View {
    @ObservedObject var m: Model

    private static let info: [Dither: String] = [
        .jarvis: "Softest gradients, slightly darker. Recommended.",
        .floydSteinberg: "Smooth with fine grain.",
        .atkinson: "Lighter and crisper. Good for faces and graphics.",
    ]

    var body: some View {
        Form {
            Picker("Photo dithering:", selection: $m.dither) {
                ForEach(Dither.choices) { d in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.rawValue)
                        Text(Self.info[d] ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 4)
                    .tag(d)
                }
            }
            .pickerStyle(.radioGroup)
            Text("Text always prints sharp. Dithering only affects photos.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// Vises i sidepanelet, når intet er valgt: de vigtigste genveje.
struct Tips: View {
    let hasItems: Bool
    private static let shortcuts = [("⌘T", "New text"), ("⌘O", "Insert photo"), ("⌘D", "Duplicate"),
                                    ("⌘Z", "Undo"), ("⌘P", "Print")]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if hasItems { Text("Select an item to change it.") }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                ForEach(Self.shortcuts, id: \.0) { key, action in
                    GridRow {
                        Text(key).monospacedDigit().frame(minWidth: 26, alignment: .leading)
                        Text(action)
                    }
                }
            }
            .font(.callout)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Overskrift for en gruppe i sidepanelet.
private func sectionTitle(_ title: String) -> some View {
    Text(title).font(.subheadline.weight(.semibold))
}

/// Papiret: viser præcis de pixels, printeren får, på en strimmel med revet kant.
struct PaperView: View {
    @ObservedObject var m: Model
    /// Svag termopapirtone. Sort forbliver sort, så previewet stadig viser de printede pixels.
    private static let paperTone = Color(red: 0.992, green: 0.984, blue: 0.962)

    var body: some View {
        let rows = Renderer.rows(m.items, dither: m.dither, hiding: m.editing)
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                strip(rows)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
            }
            .background(Color(nsColor: .underPageBackgroundColor))
            if !m.items.isEmpty {
            Divider()
            HStack {
                Text(hint)
                Spacer()
                Text("Strip length \(rows.count / 8) mm").monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            }
        }
    }

    private var hint: String {
        guard let item = m.items.first(where: { $0.id == m.selection }) else {
            return m.items.isEmpty ? "" : "Click an item to select it. Drop photos onto the paper."
        }
        if m.editing == item.id { return "Press Esc or click outside the text when you are done." }
        let move = "Drag to move, or use the arrow keys. Drag the handles to resize."
        return item.kind == .text ? "Double-click to type. " + move : move
    }

    private func strip(_ rows: [[UInt8]]) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if m.items.isEmpty {
                    emptyState
                } else {
                    Image(nsImage: previewImage(rows)).interpolation(.none)
                        .blendMode(.multiply)  // hvidt bliver papirtone, sort forbliver sort
                        .onTapGesture { deselectFocus(); m.selection = nil }
                        .accessibilityHidden(true)
                    ForEach(m.items) { item(for: $0) }
                    if let item = m.items.first(where: { $0.id == m.selection && $0.id != m.editing }) {
                        let s = Renderer.size(of: item)
                        let h = max(s.height, 8)
                        handle(item, corner: false).offset(x: item.x + s.width - 4, y: item.y + h / 2 - 4)
                        handle(item, corner: true).offset(x: item.x + s.width - 5, y: item.y + h - 5)
                    }
                }
            }
            .coordinateSpace(name: "paper")
            .frame(width: CGFloat(CatProtocol.width), alignment: .topLeading)
            .background(Self.paperTone)
            TornEdge()
                .fill(Self.paperTone)
                .frame(width: CGFloat(CatProtocol.width), height: 7)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.16), radius: 4, x: 0, y: 2)
        .dropDestination(for: URL.self) { urls, location in
            urls.forEach { m.addPhoto(url: $0, y: max(0, location.y.rounded())) }
            return !urls.isEmpty
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "scroll").font(.system(size: 28)).foregroundStyle(.tertiary)
            Text("Nothing to print yet").font(.headline)
            Text("Add text, or drop a photo here.").foregroundStyle(.secondary)
            HStack {
                Button { m.addText() } label: { Label("Text", systemImage: "textformat") }
                Button { m.choosingPhoto = true } label: { Label("Photo", systemImage: "photo") }
            }
            .padding(.top, 4)
        }
        .frame(width: CGFloat(CatProtocol.width), height: 240)
    }

    @ViewBuilder private func item(for item: Item) -> some View {
        let s = Renderer.size(of: item)
        let selected = item.id == m.selection
        if item.id == m.editing {
            InlineText(m: m, id: item.id)
                .frame(width: s.width, height: s.height + 2)
                .overlay(Rectangle().stroke(Color.accentColor, lineWidth: 1).padding(-2))
                .offset(x: item.x, y: item.y)
        } else {
            Rectangle()
                .fill(Color.white.opacity(0.001))  // klikbar, men usynlig
                .frame(width: s.width, height: max(s.height, 8))
                .overlay {
                    if selected {
                        Rectangle().stroke(Color.accentColor, lineWidth: 1.5)
                    } else if m.hovered == item.id {
                        Rectangle().stroke(Color.gray.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4]))
                    }
                }
                .offset(x: item.x, y: item.y)
                .onHover { inside in
                    if inside { m.hovered = item.id } else if m.hovered == item.id { m.hovered = nil }
                }
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("paper"))
                    .onChanged { m.drag(item.id, by: $0.translation) }
                    .onEnded { _ in m.endDrag() })
                .onTapGesture(count: 2) { m.startEditing(item.id) }
                .onTapGesture { deselectFocus(); m.selection = item.id }
                .accessibilityElement()
                .accessibilityLabel(item.kind == .text ? "Text: \(item.label)" : "Photo")
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { m.selection = item.id }
        }
    }

    /// Klik på papiret afslutter redigering i sidepanelets felter, så piletasterne flytter elementet.
    private func deselectFocus() { NSApp.keyWindow?.makeFirstResponder(nil) }

    /// Håndtag til at ændre størrelse: kant = bredde, hjørne = skalér.
    private func handle(_ item: Item, corner: Bool) -> some View {
        let side: CGFloat = corner ? 10 : 8
        return Rectangle()
            .fill(Color.white)
            .frame(width: side, height: side)
            .overlay(Rectangle().stroke(Color.accentColor, lineWidth: 1.5))
            .help(corner ? Text("Drag to scale") : Text("Drag to change the width"))
            .accessibilityLabel(corner ? "Scale handle" : "Width handle")
            .accessibilityHint("Width and size can also be set in the sidebar.")
            .onHover { inside in
                if inside { (corner ? NSCursor.crosshair : NSCursor.resizeLeftRight).push() } else { NSCursor.pop() }
            }
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("paper"))
                .onChanged { m.resize(item.id, by: $0.translation, corner: corner) }
                .onEnded { _ in m.endResize() })
    }

    private func previewImage(_ rows: [[UInt8]]) -> NSImage {
        let width = CatProtocol.width
        let data = CFDataCreate(nil, CatProtocol.preview(rows: rows), width * rows.count)!
        let cg = CGImage(width: width, height: rows.count, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                         provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return NSImage(cgImage: cg, size: NSSize(width: width, height: rows.count))
    }
}

/// Savtakket nederste kant, som når strimlen rives af printeren.
struct TornEdge: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let teeth = 24
        let w = rect.width / CGFloat(teeth)
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        for i in stride(from: teeth, to: 0, by: -1) {
            p.addLine(to: CGPoint(x: rect.minX + CGFloat(i) * w - w / 2, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX + CGFloat(i - 1) * w, y: rect.minY))
        }
        p.closeSubpath()
        return p
    }
}

/// Egenskaber for det valgte element.
struct Inspector: View {
    @ObservedObject var m: Model
    let id: UUID

    var body: some View {
        if let i = m.items.firstIndex(where: { $0.id == id }) { content(m.items[i]) }
    }

    private func content(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if item.kind == .text {
                HStack {
                    sectionTitle("Text")
                    Spacer()
                    if m.editing != id {
                        Button { m.startEditing(id) } label: { Label("Edit Text", systemImage: "character.cursor.ibeam") }
                            .controlSize(.small)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        label("Font")
                        Picker("Font", selection: m.binding(id, \.font, undo: "Font")) {
                            ForEach(fontFamilies, id: \.self) { Text($0).font(.custom($0, size: 13)).tag($0) }
                        }
                        .labelsHidden()
                    }
                    number("Size", \.size, 10...150, unit: "px")
                    HStack {
                        label("Style")
                        HStack {
                            Toggle(isOn: m.binding(id, \.bold, undo: "Bold")) { Image(systemName: "bold") }.help("Bold")
                            Toggle(isOn: m.binding(id, \.italic, undo: "Italic")) { Image(systemName: "italic") }.help("Italic")
                            Toggle(isOn: m.binding(id, \.underline, undo: "Underline")) { Image(systemName: "underline") }.help("Underline")
                            Spacer()
                            Picker("Alignment", selection: m.binding(id, \.align, undo: "Text Alignment")) {
                                ForEach(Align.allCases) { Image(systemName: $0.icon).tag($0) }
                            }
                            .pickerStyle(.segmented).labelsHidden().fixedSize()
                            .help("Text alignment")
                        }
                        .toggleStyle(.button)
                    }
                    number("Line spacing", \.lineSpacing, 0...40, unit: "px")
                }
            } else {
                HStack {
                    sectionTitle("Photo")
                    Spacer()
                    Button("Replace…") { m.choosingPhoto = true }.controlSize(.small)
                }
                VStack(alignment: .leading, spacing: 8) {
                    number("Brightness", \.brightness, -0.5...0.5, unit: "%", scale: 100)
                    number("Contrast", \.contrast, 0.5...2, unit: "%", scale: 100)
                }
            }

            Divider().padding(.vertical, 2)
            sectionTitle("Layout")
            VStack(alignment: .leading, spacing: 8) {
                number("Width", \.width, 40...Double(CatProtocol.width), unit: "px")
                HStack {
                    label("Position")
                    HStack {
                        Button { m.align(.left) } label: { Image(systemName: "align.horizontal.left") }.help("Align left")
                        Button { m.align(.center) } label: { Image(systemName: "align.horizontal.center") }.help("Align center")
                        Button { m.align(.right) } label: { Image(systemName: "align.horizontal.right") }.help("Align right")
                    }
                }
            }
            HStack {
                Group {
                    Button("Bring to Front") { m.bringToFront() }
                    Button("Send to Back") { m.sendToBack() }
                }
                .disabled(!m.canReorder)
                .help("Changes the order among items of the same kind. Text always prints on top of photos.")
                Spacer()
                Button(role: .destructive) { m.deleteSelected() } label: { Image(systemName: "trash") }
                    .help("Delete (⌫)")
            }
            .controlSize(.small)
        }
    }

    private func label(_ title: String) -> some View {
        Text(title).frame(width: 78, alignment: .leading)
    }

    /// Skyder med et tal, der også kan skrives. `scale` viser fx 0,25 som 25 %.
    private func number(_ title: String, _ key: WritableKeyPath<Item, Double>, _ range: ClosedRange<Double>,
                        unit: String, scale: Double = 1) -> some View {
        let value = m.binding(id, key)
        let typed = Binding<Double>(
            get: { (value.wrappedValue * scale).rounded() },
            set: { new in
                let clamped = min(max((new / scale).rounded(toPlaces: scale), range.lowerBound), range.upperBound)
                guard clamped != value.wrappedValue else { return }
                m.checkpoint(title)
                value.wrappedValue = clamped
            })
        return HStack {
            label(title)
            Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = scale == 1 ? $0.rounded() : $0 }),
                   in: range) { began in if began { m.checkpoint(title) } }
            TextField(title, value: typed, format: .number)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 46)
            Text(unit).foregroundStyle(.secondary).frame(width: 18, alignment: .leading)
        }
    }
}

private extension Double {
    /// Afrunder en værdi, der er skrevet med `scale` (fx procent), til det, feltet kan vise.
    func rounded(toPlaces scale: Double) -> Double { scale == 1 ? rounded() : (self * scale).rounded() / scale }
}

struct PrintPanel: View {
    @ObservedObject var m: Model
    @ObservedObject var printer: CatPrinter

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("Printer")
                HStack {
                    Picker("Printer", selection: $printer.selectedID) {
                        Text("Automatic").tag(UUID?.none)
                        ForEach(printer.found) { Text($0.label).tag(UUID?.some($0.id)) }
                        if let id = printer.selectedID, !printer.found.contains(where: { $0.id == id }) {
                            Text("Saved printer · \(String(id.uuidString.suffix(4)))").tag(UUID?.some(id))
                        }
                    }
                    .labelsHidden()
                    Button { printer.discover() } label: { Image(systemName: "arrow.clockwise") }
                        .help("Search for printers (⌘R)")
                        .disabled(printer.discovering)
                }
                connection.font(.caption)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionTitle("Quality")
                    Spacer()
                    if m.preset == nil { Text("Custom darkness").font(.caption).foregroundStyle(.secondary) }
                }
                Picker("Quality", selection: Binding<Preset?>(get: { m.preset }, set: { if let p = $0 { m.apply(p) } })) {
                    ForEach(presets) { Text($0.name).tag(Preset?.some($0)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack {
                    Text("Darkness")
                    Slider(value: $m.level, in: 1...10, step: 1)
                    Text("\(Int(m.level))").monospacedDigit().frame(width: 20, alignment: .trailing)
                }
            }

            if printer.busy {
                HStack {
                    ProgressView(value: printer.progress ?? 0)
                    Button("Stop") { printer.stop() }.help("Stop printing (⌘.)")
                }
                .frame(height: 32)
            } else {
                Button { printer.printStrip(m) } label: {
                    Label("Print", systemImage: "printer").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(m.items.isEmpty)
                .help("Print the strip (⌘P)")
            }
            result
        }
    }

    /// Om en printer er fundet eller forbundet. Altid med tekst, ikke kun farve.
    @ViewBuilder private var connection: some View {
        HStack(spacing: 6) {
            if !printer.started {
                Circle().strokeBorder(.secondary, lineWidth: 1).frame(width: 7, height: 7)
                Text("Turn on the printer, then click \(Image(systemName: "arrow.clockwise")) to find it.")
            } else if printer.discovering && printer.connectedName == nil {
                ProgressView().controlSize(.mini)
                Text("Searching for printers…")
            } else if let name = printer.connectedName {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("Connected to \(name)")
            } else if printer.found.isEmpty {
                Circle().strokeBorder(.secondary, lineWidth: 1).frame(width: 7, height: 7)
                Text("No printer nearby. Turn it on, then search again.")
            } else {
                Circle().fill(.secondary).frame(width: 7, height: 7)
                Text(printer.found.count == 1 ? "\(printer.found[0].name) is nearby" : "\(printer.found.count) printers nearby")
            }
        }
        .foregroundStyle(.secondary)
    }

    /// Resultatet af seneste job: fremdrift, fejl med "Try Again", eller en bekræftelse.
    @ViewBuilder private var result: some View {
        if printer.failed {
            VStack(alignment: .leading, spacing: 6) {
                Label(printer.status, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = printer.settingsURL {
                    Button("Open Bluetooth Settings") { NSWorkspace.shared.open(url) }.controlSize(.small)
                } else if !printer.lastJob.isEmpty {
                    Button("Try Again") { printer.retry() }.controlSize(.small)
                }
            }
            .font(.callout)
        } else if !printer.status.isEmpty {
            Text(printer.status).font(.callout).foregroundStyle(.secondary)
        }
    }
}
