/// Dither profiles for photos. Text is always drawn sharp (threshold), see Renderer.rows.
enum Dither: String, CaseIterable, Identifiable {
    case threshold = "None (threshold)"
    case floydSteinberg = "Floyd–Steinberg"
    case atkinson = "Atkinson"
    case jarvis = "Jarvis-Judice-Ninke"
    case stucki = "Stucki"
    case burkes = "Burkes"
    case sierra = "Sierra"
    case bayer4 = "Bayer 4×4"
    case bayer8 = "Bayer 8×8"

    var id: String { rawValue }

    /// The ones that looked best on the dither test (no. 2, 3 and 4). Only these can be picked in Settings; Jarvis is the default.
    static let choices: [Dither] = [.jarvis, .floydSteinberg, .atkinson]

    var shortName: String { [.floydSteinberg: "Floyd", .atkinson: "Atkinson", .jarvis: "Jarvis"][self] ?? rawValue }

    /// Error diffusion: (dx, dy, weight) and divisor. Atkinson only spreads 6/8 of the error, so it comes out lighter.
    var kernel: ([(Int, Int, Int)], Int) {
        switch self {
        case .threshold: return ([], 1)
        case .floydSteinberg: return ([(1, 0, 7), (-1, 1, 3), (0, 1, 5), (1, 1, 1)], 16)
        case .atkinson: return ([(1, 0, 1), (2, 0, 1), (-1, 1, 1), (0, 1, 1), (1, 1, 1), (0, 2, 1)], 8)
        case .jarvis: return ([(1, 0, 7), (2, 0, 5),
                               (-2, 1, 3), (-1, 1, 5), (0, 1, 7), (1, 1, 5), (2, 1, 3),
                               (-2, 2, 1), (-1, 2, 3), (0, 2, 5), (1, 2, 3), (2, 2, 1)], 48)
        case .stucki: return ([(1, 0, 8), (2, 0, 4),
                               (-2, 1, 2), (-1, 1, 4), (0, 1, 8), (1, 1, 4), (2, 1, 2),
                               (-2, 2, 1), (-1, 2, 2), (0, 2, 4), (1, 2, 2), (2, 2, 1)], 42)
        case .burkes: return ([(1, 0, 8), (2, 0, 4),
                               (-2, 1, 2), (-1, 1, 4), (0, 1, 8), (1, 1, 4), (2, 1, 2)], 32)
        case .sierra: return ([(1, 0, 5), (2, 0, 3),
                               (-2, 1, 2), (-1, 1, 4), (0, 1, 5), (1, 1, 4), (2, 1, 2),
                               (-1, 2, 2), (0, 2, 3), (1, 2, 2)], 32)
        case .bayer4, .bayer8: return ([], 1)
        }
    }

    var bayer: [[Int]]? {
        switch self {
        case .bayer4: return [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
        case .bayer8:
            return [[0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26],
                    [12, 44, 4, 36, 14, 46, 6, 38], [60, 28, 52, 20, 62, 30, 54, 22],
                    [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25],
                    [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]]
        default: return nil
        }
    }
}
