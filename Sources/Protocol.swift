import Foundation

/// The "cat printer" protocol (X6h, GB01, MX06 …), reverse-engineered by projects such as NaitLee/Cat-Printer.
/// Packet: 51 78 CMD 00 LEN 00 DATA… CRC8(DATA) FF, written to characteristic AE01.
enum CatProtocol {
    static let width = 384  // pixels per line (48 bytes)

    static func crc8(_ data: [UInt8]) -> UInt8 {
        var crc: UInt8 = 0
        for byte in data {
            crc ^= byte
            for _ in 0..<8 { crc = crc & 0x80 != 0 ? (crc << 1) ^ 0x07 : crc << 1 }
        }
        return crc
    }

    static func cmd(_ code: UInt8, _ data: [UInt8]) -> Data {
        Data([0x51, 0x78, code, 0x00, UInt8(data.count), 0x00] + data + [crc8(data), 0xFF])
    }

    static func u16(_ n: Int) -> [UInt8] { [UInt8(n & 0xFF), UInt8((n >> 8) & 0xFF)] }

    static let getState = cmd(0xA3, [0x00])
    static let quality200dpi = cmd(0xA4, [0x32])
    static let applyEnergy = cmd(0xBE, [0x01])
    static let latticeStart = cmd(0xA6, [0xAA, 0x55, 0x17, 0x38, 0x44, 0x5F, 0x5F, 0x5F, 0x44, 0x38, 0x2C])
    static let latticeEnd = cmd(0xA6, [0xAA, 0x55, 0x17, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x17])

    /// The whole print job as packets. Lower speed = faster.
    static func job(rows: [[UInt8]], energy: Int, speed: Int) -> [Data] {
        var packets = [getState, quality200dpi, cmd(0xBD, [UInt8(speed)]), cmd(0xAF, u16(energy)), applyEnergy, latticeStart]
        packets += rows.map { cmd(0xA2, $0) }
        return packets + jobEnd
    }

    /// Ends a job: lattice end, normal speed, feed the paper so the strip can be torn off.
    static let jobEnd = [latticeEnd, cmd(0xBD, [8]), cmd(0xA1, u16(100)), getState]

    /// Dithers a grayscale image (0 = black) into packed lines: LSB first, 1 = black.
    static func dither(gray: [UInt8], height: Int, method: Dither = .floydSteinberg) -> [[UInt8]] {
        var rows = [[UInt8]](repeating: [UInt8](repeating: 0, count: width / 8), count: height)
        func set(_ x: Int, _ y: Int) { rows[y][x / 8] |= 1 << UInt8(x % 8) }

        if let matrix = method.bayer {
            let n = matrix.count
            for y in 0..<height {
                for x in 0..<width where Double(gray[y * width + x]) < (Double(matrix[y % n][x % n]) + 0.5) * 255 / Double(n * n) {
                    set(x, y)
                }
            }
            return rows
        }

        let (kernel, divisor) = method.kernel
        var px = gray.map { Int($0) }
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                let black = px[i] < 128
                if black { set(x, y) }
                let err = px[i] - (black ? 0 : 255)
                for (dx, dy, w) in kernel {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0, nx < width, ny < height { px[ny * width + nx] += err * w / divisor }
                }
            }
        }
        return rows
    }

    /// Packed lines back to grayscale, for the preview.
    static func preview(rows: [[UInt8]]) -> [UInt8] {
        rows.flatMap { row in (0..<width).map { x in row[x / 8] & (1 << UInt8(x % 8)) != 0 ? 0 : 255 } }
    }
}
