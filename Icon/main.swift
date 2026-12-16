// Tegner app-ikonet (1024 px PNG). Kør via Icon/build_icon.sh (filen hedder main.swift, fordi den har topniveau-kode), der også laver AppIcon.icns.
// Motiv: brugerens printer set forfra, vendt så strimlen hænger nedad som i appen. Ikonfladen er den hvide
// krop med en grøn statuslampe øverst; papiret kommer ned af sprækken med en Jarvis-dithered cirkel.
import AppKit

let size = 1024.0
let out = CommandLine.arguments[1]

func color(_ hex: UInt32, _ a: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: a)
}

/// Rektangel i top-venstre-koordinater (som i en tegning), omsat til AppKits bund-venstre.
func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NSRect {
    NSRect(x: x, y: size - y - h, width: w, height: h)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Ikonfladen er selve printeren: hvid krop med afrundede hjørner og blød skygge.
let tile = NSBezierPath(roundedRect: rect(100, 100, 824, 824), xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let tileShadow = NSShadow()
tileShadow.shadowColor = color(0x000000, 0.25)
tileShadow.shadowOffset = NSSize(width: 0, height: -12)
tileShadow.shadowBlurRadius = 28
tileShadow.set()
color(0xF2F3F5).setFill()
tile.fill()
NSGraphicsContext.restoreGraphicsState()

let seam = 344.0  // samlingen mellem knap-delen og låget, hvor papiret kommer ud nedad
ctx.saveGState()
tile.addClip()
NSGradient(starting: color(0xFFFFFF), ending: color(0xEDEEF1))!.draw(in: rect(100, 100, 824, seam - 100), angle: -90)
NSGradient(starting: color(0xFBFBFC), ending: color(0xE6E8EB))!.draw(in: rect(100, seam, 824, 924 - seam), angle: -90)
// Samlingen: mørk linje med en lys kant under.
color(0x9BA1A8).setFill()
NSBezierPath(rect: rect(100, seam - 2, 824, 4)).fill()
color(0xFFFFFF, 0.9).setFill()
NSBezierPath(rect: rect(100, seam + 2, 824, 2)).fill()
ctx.restoreGState()

// Afriverkant: savtakker, der peger ned langs sprækken, synlige på begge sider af papiret.
let cutterX = 224.0, cutterW = 576.0, toothW = 18.0
let cutter = NSBezierPath()
cutter.move(to: NSPoint(x: cutterX, y: size - seam + 2))
var tx = cutterX
while tx < cutterX + cutterW {
    cutter.line(to: NSPoint(x: tx + toothW / 2, y: size - seam - 16))
    cutter.line(to: NSPoint(x: min(tx + toothW, cutterX + cutterW), y: size - seam + 2))
    tx += toothW
}
cutter.close()
color(0x7D848C).setFill()
cutter.fill()

// Papiret: varm termopapirtone, kommer ned af sprækken, revet kant forneden.
let paperTone = color(0xFDFBF5)
let px = 272.0, pw = 480.0, pTop = seam + 4, pBottom = 856.0
let teeth = 12
let paper = NSBezierPath()
paper.move(to: NSPoint(x: px, y: size - pTop))
paper.line(to: NSPoint(x: px + pw, y: size - pTop))
paper.line(to: NSPoint(x: px + pw, y: size - pBottom + 16))
for i in stride(from: teeth, to: 0, by: -1) {
    let tw = pw / Double(teeth)
    paper.line(to: NSPoint(x: px + Double(i) * tw - tw / 2, y: size - pBottom))
    paper.line(to: NSPoint(x: px + Double(i - 1) * tw, y: size - pBottom + 16))
}
paper.close()
NSGraphicsContext.saveGraphicsState()
let paperShadow = NSShadow()
paperShadow.shadowColor = color(0x000000, 0.18)
paperShadow.shadowOffset = NSSize(width: 0, height: -6)
paperShadow.shadowBlurRadius = 18
paperShadow.set()
paperTone.setFill()
paper.fill()
NSGraphicsContext.restoreGraphicsState()
// Svag kant, så papiret skiller sig ud fra den hvide krop (som rammen på fotoet).
color(0xC9B8AC, 0.55).setStroke()
paper.lineWidth = 3
paper.stroke()
// Papiret kommer ud af sprækken: en svag skygge øverst.
NSGradient(starting: color(0x000000, 0.09), ending: color(0x000000, 0))!
    .draw(in: rect(px, pTop, pw, 36), angle: -90)

// Dithered cirkel med appens Jarvis-dithering i grove pixels, så prikkerne kan ses.
let ink = color(0x16181C)
ink.setFill()
let cell = 10.0
let cols = 36, rows = 34
var gray = [UInt8](repeating: 255, count: CatProtocol.width * rows)
let cx = Double(cols) / 2, cy = Double(rows) / 2, r = 15.6
for y in 0..<rows {
    for x in 0..<cols {
        let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy
        guard dx * dx + dy * dy <= r * r else { continue }
        // Lyset kommer oppe fra venstre. Også den lyse side har prikker, så cirklen får en kant.
        let light = max(0.1, min(0.78, 0.5 - (dy / r) * 0.32 - (dx / r) * 0.22))
        gray[y * CatProtocol.width + x] = UInt8(light * 255)
    }
}
let dots = CatProtocol.dither(gray: gray, height: rows, method: .jarvis)
let ox = px + (pw - Double(cols) * cell) / 2, oy = 424.0
for y in 0..<rows {
    for x in 0..<cols where dots[y][x / 8] & (1 << UInt8(x % 8)) != 0 {
        NSBezierPath(rect: rect(ox + Double(x) * cell, oy + Double(y) * cell, cell, cell)).fill()
    }
}

// Statuslampe øverst: lyser grønt med halation – et bredt, blødt skær ud i den hvide krop.
let lamp = NSPoint(x: 512, y: size - 222)
let lampR = 34.0
ctx.saveGState()
tile.addClip()
NSGradient(colors: [color(0x3DDC6A, 0.42), color(0x3DDC6A, 0.14), color(0x3DDC6A, 0)],
           atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
    .draw(fromCenter: lamp, radius: 0, toCenter: lamp, radius: 125, options: [])
ctx.restoreGState()
NSGraphicsContext.saveGraphicsState()
let glow = NSShadow()
glow.shadowColor = color(0x3DDC6A, 0.8)
glow.shadowOffset = .zero
glow.shadowBlurRadius = 24
glow.set()
color(0x3FCF68).setFill()
NSBezierPath(ovalIn: NSRect(x: lamp.x - lampR, y: lamp.y - lampR, width: lampR * 2, height: lampR * 2)).fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(starting: color(0x9DF5B5), ending: color(0x2BB553))!
    .draw(in: NSBezierPath(ovalIn: NSRect(x: lamp.x - lampR, y: lamp.y - lampR, width: lampR * 2, height: lampR * 2)), angle: -90)
// Lys kerne, så lampen ser ud til at lyse og ikke bare er grøn.
NSGradient(colors: [color(0xF2FFF5, 0.9), color(0xF2FFF5, 0)], atLocations: [0, 1], colorSpace: .sRGB)!
    .draw(fromCenter: NSPoint(x: lamp.x - 6, y: lamp.y + 8), radius: 0,
          toCenter: NSPoint(x: lamp.x - 6, y: lamp.y + 8), radius: 22, options: [])

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

// AppIcon.icns: PNG-udgaver pakket direkte i ICNS-formatet (iconutil virker ikke i Claudes sandbox).
if CommandLine.arguments.count > 2 {
    let big = NSImage(size: NSSize(width: size, height: size))
    big.addRepresentation(rep)
    func png(_ n: Int) -> Data {
        let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: small)
        NSGraphicsContext.current!.imageInterpolation = .high
        big.draw(in: NSRect(x: 0, y: 0, width: n, height: n))
        NSGraphicsContext.restoreGraphicsState()
        return small.representation(using: .png, properties: [:])!
    }
    // ICNS-typer og deres pixelstørrelse (1x og @2x).
    let types: [(String, Int)] = [("icp4", 16), ("ic11", 32), ("icp5", 32), ("ic12", 64), ("ic07", 128),
                                  ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)]
    func be32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).bigEndian) { Data($0) } }
    var body = Data()
    for (type, n) in types {
        let data = png(n)
        body += type.data(using: .ascii)! + be32(data.count + 8) + data
    }
    let icns = "icns".data(using: .ascii)! + be32(body.count + 8) + body
    try! icns.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
