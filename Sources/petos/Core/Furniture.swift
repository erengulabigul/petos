import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Yatak ve kap dolabı: renkler, minder deseni, kabın üstündeki resim, yatağa yazılan isim

/// Yatak minderinin deseni
enum CushionPattern: String, CaseIterable, Identifiable {
    case plain, dots, stripes, bones
    var id: String { rawValue }
    var label: String {
        switch self {
        case .plain: return "Düz"
        case .dots: return "Puantiyeli"
        case .stripes: return "Çizgili"
        case .bones: return "Kemik desenli"
        }
    }
}

/// Mama kabının önündeki resim
enum BowlMark: String, CaseIterable, Identifiable {
    case bone, paw, heart, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .bone: return "Kemik"
        case .paw: return "Pati"
        case .heart: return "Kalp"
        case .none: return "Resimsiz"
        }
    }
}

extension WearColor {
    /// Yatak ve kap için beş ton (koyu → parlak)
    var furnitureRamp: [UInt32] {
        switch self {
        case .red: return [0x7A1E1A, 0xA82C25, 0xD0453A, 0xEE7462, 0xF8A08E]
        case .blue: return [0x243E7E, 0x3456A8, 0x4A78D6, 0x6A97EC, 0x8FB4F5]
        case .green: return [0x1C5A2C, 0x2A7E3E, 0x3EA455, 0x62C474, 0x96DEA0]
        case .pink: return [0x8A2E56, 0xB8487A, 0xDE6A9C, 0xF290B8, 0xFAB8D2]
        case .purple: return [0x3E2266, 0x5A3690, 0x7A50B8, 0x9C74D6, 0xC2A2EE]
        case .yellow: return [0x8A5E06, 0xB88A14, 0xDDB028, 0xF2CC4E, 0xFBE38E]
        }
    }
}

/// Rengi biraz koyulaştır (0..1: ne kadar koyu)
func darken(_ c: UInt32, _ f: Double) -> UInt32 {
    let k = 1 - f
    let r = UInt32(Double(c >> 16 & 0xFF) * k), g = UInt32(Double(c >> 8 & 0xFF) * k), b = UInt32(Double(c & 0xFF) * k)
    return r << 16 | g << 8 | b
}

struct BedStyle: Hashable {
    var color: WearColor = .blue
    var pattern: CushionPattern = .plain
    /// Ön duvara yazılan isim (yoksa pati izi)
    var name: String?
}

struct BowlStyle: Hashable {
    var color: WearColor = .red
    var mark: BowlMark = .bone
}

/// Küçük piksel yazı (3x5). Ç, Ş altta; Ö, Ü, Ğ, İ üstte bir işaret taşır.
enum PixelFont {
    static let glyphs: [Character: [String]] = [
        "A": [".X.", "X.X", "XXX", "X.X", "X.X"], "B": ["XX.", "X.X", "XX.", "X.X", "XX."],
        "C": [".XX", "X..", "X..", "X..", ".XX"], "D": ["XX.", "X.X", "X.X", "X.X", "XX."],
        "E": ["XXX", "X..", "XX.", "X..", "XXX"], "F": ["XXX", "X..", "XX.", "X..", "X.."],
        "G": [".XX", "X..", "X.X", "X.X", ".XX"], "H": ["X.X", "X.X", "XXX", "X.X", "X.X"],
        "I": ["XXX", ".X.", ".X.", ".X.", "XXX"], "J": ["..X", "..X", "..X", "X.X", ".X."],
        "K": ["X.X", "X.X", "XX.", "X.X", "X.X"], "L": ["X..", "X..", "X..", "X..", "XXX"],
        "M": ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"], "N": ["X..X", "XX.X", "X.XX", "X..X", "X..X"],
        "O": [".X.", "X.X", "X.X", "X.X", ".X."], "P": ["XX.", "X.X", "XX.", "X..", "X.."],
        "Q": [".X.", "X.X", "X.X", "XX.", ".XX"], "R": ["XX.", "X.X", "XX.", "X.X", "X.X"],
        "S": [".XX", "X..", ".X.", "..X", "XX."], "T": ["XXX", ".X.", ".X.", ".X.", ".X."],
        "U": ["X.X", "X.X", "X.X", "X.X", "XXX"], "V": ["X.X", "X.X", "X.X", "X.X", ".X."],
        "W": ["X...X", "X...X", "X.X.X", "XX.XX", "X...X"], "X": ["X.X", "X.X", ".X.", "X.X", "X.X"],
        "Y": ["X.X", "X.X", ".X.", ".X.", ".X."], "Z": ["XXX", "..X", ".X.", "X..", "XXX"],
        "0": ["XXX", "X.X", "X.X", "X.X", "XXX"], "1": [".X.", "XX.", ".X.", ".X.", "XXX"],
        "2": ["XX.", "..X", ".X.", "X..", "XXX"], "3": ["XX.", "..X", ".X.", "..X", "XX."],
        "4": ["X.X", "X.X", "XXX", "..X", "..X"], "5": ["XXX", "X..", "XX.", "..X", "XX."],
        "6": [".XX", "X..", "XXX", "X.X", "XXX"], "7": ["XXX", "..X", ".X.", ".X.", ".X."],
        "8": ["XXX", "X.X", "XXX", "X.X", "XXX"], "9": ["XXX", "X.X", "XXX", "..X", "XX."],
        "-": ["...", "...", "XXX", "...", "..."], ".": ["...", "...", "...", "...", ".X."],
        "!": [".X.", ".X.", ".X.", "...", ".X."], "'": [".X.", ".X.", "...", "...", "..."],
    ]
    /// Türkçe harfler: (taban harf, üst işaret, alt işaret)
    static let accents: [Character: (Character, String?, String?)] = [
        "Ç": ("C", nil, ".X."), "Ş": ("S", nil, ".X."), "Ö": ("O", "X.X", nil), "Ü": ("U", "X.X", nil),
        "Ğ": ("G", "XXX", nil), "İ": ("I", ".X.", nil), "Â": ("A", ".X.", nil), "Î": ("I", ".X.", nil), "Û": ("U", ".X.", nil),
    ]

    /// Harfler 3 piksel genişliğinde (M, N, W daha geniş), aralarında 1 piksel boşluk.
    /// Yazının pikselleri: (x, y), y = -1 üst işaret satırı, 0..4 harf, 5 alt işaret. Genişlik de döner.
    static func pixels(_ text: String, maxWidth: Int = .max) -> (points: [(Int, Int)], width: Int) {
        let up = text.uppercased(with: Locale(identifier: "tr_TR"))
        var pts: [(Int, Int)] = []
        var x = 0
        for ch in up {
            if ch == " " {
                if x > 0, x + 2 <= maxWidth { x += 2 }
                continue
            }
            var base = ch, top: String?, bottom: String?
            if let a = accents[ch] { (base, top, bottom) = a }
            guard let rows = glyphs[base] else { continue }
            let gw = rows[0].count
            guard x + gw <= maxWidth else { break }
            for (j, row) in rows.enumerated() {
                for (i, c) in row.enumerated() where c == "X" { pts.append((x + i, j)) }
            }
            if let top { for (i, c) in top.enumerated() where c == "X" { pts.append((x + i, -1)) } }
            if let bottom { for (i, c) in bottom.enumerated() where c == "X" { pts.append((x + i, 5)) } }
            x += gw + 1
        }
        return (pts, max(0, x - 1))
    }
}
