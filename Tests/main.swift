// Build and run: ./build.sh test
import Foundation

func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

// Known packets from other implementations.
precondition(hex(CatProtocol.getState) == "5178a30001000000ff")
precondition(hex(CatProtocol.quality200dpi) == "5178a4000100329eff")
precondition(hex(CatProtocol.latticeStart) == "5178a6000b00aa551738445f5f5f44382ca1ff")

// Bit order: pixel (0,0) -> bit 0 in byte 0, pixel (9,1) -> bit 1 in byte 1.
var gray = [UInt8](repeating: 255, count: CatProtocol.width * 2)
gray[0] = 0
gray[CatProtocol.width + 9] = 0
let rows = CatProtocol.dither(gray: gray, height: 2)
precondition(rows[0][0] == 0x01 && rows[1][1] == 0x02 && rows[0].count == 48)
precondition(CatProtocol.preview(rows: rows) == gray)
for method in Dither.allCases {
    precondition(CatProtocol.preview(rows: CatProtocol.dither(gray: gray, height: 2, method: method)) == gray, method.rawValue)
}
let job = CatProtocol.job(rows: rows, energy: 12000, speed: 32)
precondition(job.count == 6 + rows.count + CatProtocol.jobEnd.count && Array(job.suffix(4)) == CatProtocol.jobEnd)
print("selftest ok")
