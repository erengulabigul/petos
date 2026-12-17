import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Menüde gösterilen durum yazıları (Mac ve Windows menüleri aynı yazıları kullanır)
enum StatusText {
    static func bar(_ v: Double) -> String {
        let n = Int((min(1, max(0, v)) * 5).rounded())
        return String(repeating: "●", count: n) + String(repeating: "○", count: 5 - n)
    }

    /// Karamel ne yapıyor
    static func dogMood(_ dog: Dog) -> String {
        switch dog.state {
        case .sleeping: return "uyuyor 💤"
        case .inBed: return dog.bedMode == .sleep ? "yatağında uyuyor 💤" : "yatağında dinleniyor"
        case .eating, .snacking: return "yemek yiyor 🍖"
        case .walking: return dog.running ? "koşuyor" : "geziniyor"
        case .petted: return "seviliyor 💕"
        case .trick, .dancing: return "gösteri yapıyor ✨"
        case .grooming: return "bakımda 🫧"
        case .hiding: return "saklanıyor 🙈"
        case .held, .airborne, .climbing: return "havada!"
        default: return dog.needs.isHungry ? "acıktı" : "etrafı izliyor"
        }
    }

    /// Menüde Reçel ne yapıyor
    static func catMood(_ cat: Cat, dogName: String) -> String {
        switch cat.state {
        case .sleeping: return cat.sunning ? "güneşte uyuyor ☀️" : "uyuyor 💤"
        case .loafing: return cat.sunning ? "güneşleniyor ☀️" : "dinleniyor"
        case .grooming: return "yalanıyor"
        case .petted: return "mırlıyor 💕"
        case .hissing, .swatting: return "huysuz 😾"
        case .walking:
            if cat.goal == .laser { return "lazeri kovalıyor 🔴" }
            if cat.goal == .bowl { return "mamasına gidiyor 🐟" }
            if case .bed = cat.goal { return "yatmaya gidiyor" }
            return "geziniyor"
        case .airborne, .held: return "havada!"
        case .eating: return cat.eatingTreat ? "balık yiyor 🐟" : "mama yiyor 🐟"
        case .brushed: return "taranıyor 🪮"
        case .inBed: return cat.inBed == .dog ? "\(Turkish.genitive(dogName)) yatağını kaptı 😼" : "minderinde " + (cat.bedAwake ? "dinleniyor" : "uyuyor 💤")
        default: return "etrafı izliyor"
        }
    }
}
