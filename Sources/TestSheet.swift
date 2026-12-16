import Foundation

/// Testark: én sektion pr. ditherprofil med navn, gråtoneskala og et foto.
/// Bruger det første foto på papiret (med dets lysstyrke/kontrast), ellers et genereret testbillede.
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

    /// 20 px glidende overgang sort→hvid og 20 px i 8 trin.
    private static func scale() -> [UInt8] {
        let w = CatProtocol.width
        return (0..<40).flatMap { y in
            (0..<w).map { x in
                y < 20 ? UInt8(x * 255 / (w - 1)) : UInt8(min(255, (x * 8 / w) * 255 / 7))
            }
        }
    }

    /// Fotoet i fuld bredde, beskåret om midten til photoHeight.
    private static func cropped(_ photo: Item) -> [UInt8] {
        var item = photo
        item.x = 0
        item.width = Double(CatProtocol.width)
        let h = Renderer.size(of: item).height
        item.y = -((h - Double(photoHeight)) / 2).rounded()
        return Renderer.gray([item], height: photoHeight)
    }

    /// Kugle med blød skygge, fine linjer og en mørk kant: detaljer, flader og overgange.
    private static func synthetic() -> [UInt8] {
        let w = CatProtocol.width, h = photoHeight
        return (0..<h).flatMap { y in
            (0..<w).map { x -> UInt8 in
                if x < 120 { return (x / 3 + y / 3) % 2 == 0 ? 0 : 255 }  // ternet mønster
                if x < 140 { return x % 4 < 2 ? 0 : 255 }  // fine linjer
                let dx = Double(x - 262) / 70, dy = Double(y - 75) / 70
                let r = dx * dx + dy * dy
                if r > 1 { return UInt8(200 - y / 2) }  // baggrund med svag overgang
                let light = max(0, -dx * 0.6 - dy * 0.6 + (1 - r).squareRoot() * 0.7)
                return UInt8(min(255, 30 + light * 225))
            }
        }
    }
}
