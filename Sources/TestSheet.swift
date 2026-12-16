import Foundation

/// Test sheet: one section per dither profile with name, grayscale ramp and a photo.
/// Uses the first photo on the paper (with its brightness/contrast), otherwise a generated test image.
enum TestSheet {
    static let photoHeight = 150

    static func rows(photo: Item?, level: Int) -> [[UInt8]] {
        var out = label("Dither test · darkness \(level)", size: 26)
        let photoGray = photo.map(cropped) ?? synthetic()
        for (n, method) in Dither.allCases.enumerated() {
            out += blank(14)
            out += label("\(n + 1). \(method.rawValue)", size: 22)
            out += CatProtocol.dither(gray: scale(), height: 40, method: method)
            out += blank(4)
            out += CatProtocol.dither(gray: photoGray, height: photoHeight, method: method)
        }
        return out + blank(20)
    }

    private static func label(_ text: String, size: Double) -> [[UInt8]] {
        let item = Item(kind: .text, y: 0, text: text, size: size, bold: true)
        let h = Int(Renderer.size(of: item).height)
        return CatProtocol.dither(gray: Renderer.gray([item], height: h), height: h, method: .threshold)
    }

    private static func blank(_ h: Int) -> [[UInt8]] {
        Array(repeating: [UInt8](repeating: 0, count: CatProtocol.width / 8), count: h)
    }

    /// 20 px smooth ramp black to white and 20 px in 8 steps.
    private static func scale() -> [UInt8] {
        let w = CatProtocol.width
        return (0..<40).flatMap { y in
            (0..<w).map { x in
                y < 20 ? UInt8(x * 255 / (w - 1)) : UInt8(min(255, (x * 8 / w) * 255 / 7))
            }
        }
    }

    /// The photo at full width, cropped around the middle to photoHeight.
    private static func cropped(_ photo: Item) -> [UInt8] {
        var item = photo
        item.x = 0
        item.width = Double(CatProtocol.width)
        let h = Renderer.size(of: item).height
        item.y = -((h - Double(photoHeight)) / 2).rounded()
        return Renderer.gray([item], height: photoHeight)
    }

    /// Sphere with soft shading, fine lines and a dark edge: detail, flat areas and gradients.
    private static func synthetic() -> [UInt8] {
        let w = CatProtocol.width, h = photoHeight
        return (0..<h).flatMap { y in
            (0..<w).map { x -> UInt8 in
                if x < 120 { return (x / 3 + y / 3) % 2 == 0 ? 0 : 255 }  // checkerboard
                if x < 140 { return x % 4 < 2 ? 0 : 255 }  // fine lines
                let dx = Double(x - 262) / 70, dy = Double(y - 75) / 70
                let r = dx * dx + dy * dy
                if r > 1 { return UInt8(200 - y / 2) }  // background with a faint gradient
                let light = max(0, -dx * 0.6 - dy * 0.6 + (1 - r).squareRoot() * 0.7)
                return UInt8(min(255, 30 + light * 225))
            }
        }
    }
}
