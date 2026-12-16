import AppKit
import CoreImage

/// Draws the canvas items into a 384 px wide grayscale image. The paper length follows the content.
enum Renderer {
    static let bottomMargin = 8.0
    private static let ciContext = CIContext()
    private static var photoCache: [String: CGImage] = [:]

    static func attributed(_ item: Item) -> NSAttributedString {
        // Empty text is measured as one line, so the item can still be selected.
        NSAttributedString(string: item.text.isEmpty ? " " : item.text, attributes: attributes(item))
    }

    static func attributes(_ item: Item) -> [NSAttributedString.Key: Any] {
        var traits: NSFontTraitMask = []
        if item.bold { traits.insert(.boldFontMask) }
        if item.italic { traits.insert(.italicFontMask) }
        let size = CGFloat(item.size)
        let font = NSFontManager.shared.font(withFamily: item.font, traits: traits, weight: 5, size: size)
            ?? .systemFont(ofSize: size, weight: item.bold ? .bold : .regular)
        let para = NSMutableParagraphStyle()
        para.alignment = item.align.ns
        para.lineSpacing = CGFloat(item.lineSpacing)
        para.lineBreakMode = .byWordWrapping
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: para]
        if item.underline { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        return attrs
    }

    static func size(of item: Item) -> CGSize {
        switch item.kind {
        case .photo:
            guard let p = item.photo, p.width > 0 else { return CGSize(width: item.width, height: 0) }
            return CGSize(width: item.width, height: (item.width * Double(p.height) / Double(p.width)).rounded())
        case .text:
            let box = CGSize(width: item.width, height: .greatestFiniteMagnitude)
            let h = attributed(item).boundingRect(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading]).height
            return CGSize(width: item.width, height: ceil(h))
        }
    }

    static func paperHeight(_ items: [Item]) -> Int {
        let bottom = items.map { $0.y + size(of: $0).height }.max() ?? 0
        return max(40, Int(ceil(bottom + bottomMargin)))
    }

    /// Print-ready lines. Photos are dithered with the chosen profile; text is drawn sharp with a threshold on top.
    /// `hiding` leaves out one item (the one being edited on the paper) without changing the paper length.
    static func rows(_ items: [Item], dither: Dither, hiding: UUID? = nil) -> [[UInt8]] {
        let height = paperHeight(items)
        let visible = items.filter { $0.id != hiding }
        let photos = CatProtocol.dither(gray: gray(visible.filter { $0.kind == .photo }, height: height), height: height, method: dither)
        let texts = CatProtocol.dither(gray: gray(visible.filter { $0.kind == .text }, height: height), height: height, method: .threshold)
        return zip(photos, texts).map { a, b in zip(a, b).map { $0 | $1 } }
    }

    static func gray(_ items: [Item], height: Int) -> [UInt8] {
        let width = CatProtocol.width
        var pixels = [UInt8](repeating: 255, count: width * height)
        pixels.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            for item in items {
                let s = size(of: item)
                // CG has its origin at the bottom left; item y is measured from the top.
                let rect = CGRect(x: item.x, y: Double(height) - item.y - s.height, width: s.width, height: s.height)
                switch item.kind {
                case .photo: if let img = adjusted(item) { ctx.draw(img, in: rect) }
                case .text: attributed(item).draw(in: rect)
                }
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        return pixels
    }

    /// Brightness/contrast via CoreImage, cached so dragging on the canvas doesn't recompute it every time.
    private static func adjusted(_ item: Item) -> CGImage? {
        guard let photo = item.photo else { return nil }
        if item.brightness == 0 && item.contrast == 1 { return photo }
        let key = "\(item.id)-\(ObjectIdentifier(photo))-\(item.brightness)-\(item.contrast)"
        if let hit = photoCache[key] { return hit }
        let input = CIImage(cgImage: photo)
        guard let filter = CIFilter(name: "CIColorControls") else { return photo }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(item.brightness, forKey: kCIInputBrightnessKey)
        filter.setValue(item.contrast, forKey: kCIInputContrastKey)
        guard let out = filter.outputImage, let img = ciContext.createCGImage(out, from: input.extent) else { return photo }
        if photoCache.count > 50 { photoCache.removeAll() }  // shortcut: simple cache limit
        photoCache[key] = img
        return img
    }
}
