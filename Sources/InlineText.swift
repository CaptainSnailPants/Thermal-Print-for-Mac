import SwiftUI

/// Redigerbar tekst direkte på papiret, med samme skrift og layout som det printede.
struct InlineText: NSViewRepresentable {
    @ObservedObject var m: Model
    let id: UUID

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextView {
        let tv = NSTextView()
        tv.drawsBackground = false
        tv.isRichText = false
        tv.allowsUndo = true
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0  // samme layout som Renderer.draw(in:)
        tv.textContainer?.widthTracksTextView = true
        tv.delegate = context.coordinator
        DispatchQueue.main.async {
            tv.window?.makeFirstResponder(tv)
            tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))
        }
        return tv
    }

    func updateNSView(_ tv: NSTextView, context: Context) {
        context.coordinator.parent = self
        guard let item = m.items.first(where: { $0.id == id }) else { return }
        let attrs = Renderer.attributes(item)
        if tv.string != item.text { tv.string = item.text }
        if let storage = tv.textStorage, !tv.hasMarkedText() {
            storage.setAttributes(attrs, range: NSRange(location: 0, length: storage.length))
        }
        tv.typingAttributes = attrs
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: InlineText
        init(_ parent: InlineText) { self.parent = parent }

        func textDidChange(_ note: Notification) {
            guard let tv = note.object as? NSTextView,
                  let i = parent.m.items.firstIndex(where: { $0.id == parent.id }) else { return }
            parent.m.flushPending()
            parent.m.items[i].text = tv.string
        }

        /// Egen fortryd-historik mens der skrives, så tastetryk ikke blandes med lærredets fortryd.
        let undo = UndoManager()
        func undoManager(for view: NSTextView) -> UndoManager? { undo }

        // Esc afslutter redigeringen.
        func textView(_ tv: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
            parent.m.editing = nil
            return true
        }
    }
}
