import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Gösteri numaraları (beşlik, yuvarlanma, ölü taklidi, arka ayaklar, selam) ve hazine arama.
// Numaralar ödülle öğretilir: henüz bilmediği numarada bazen şaşırır, ödül verdikçe her seferinde yapar.

extension Trick {
    /// Menüden komutla istenebilen numaralar
    static let shows: [Trick] = [.highFive, .roll, .playDead, .beg, .bow]

    /// Menüdeki komut
    var command: String {
        switch self {
        case .highFive: return "✋ Beşlik çak"
        case .roll: return "🔄 Yuvarlan"
        case .playDead: return "😵 Ölü taklidi yap"
        case .beg: return "🐾 Arka ayaklarına kalk"
        case .bow: return "🙇 Selam ver"
        default: return title
        }
    }

    /// Komutu duyunca yapma olasılığı: seviye arttıkça artar, 4. seviyede hep yapar
    static func successChance(level: Int) -> Double { min(1, 0.4 + 0.15 * Double(level)) }
}

extension Dog {
    /// Ölü taklidinde ne zaman devrilir
    static let deadFall = 0.5
    /// Hazine: koklama ve kazma ne zaman biter
    static let sniffTime = 1.2
    static let digEnd = 3.4
    /// Kendiliğinden hazine aramaları arasında en az bu kadar saniye
    static let treasureCooldown = 900.0

    /// Komutla numara. counted: komut günlüğe sayıldı mı (yataktan kalkıp yapınca ikinci kez sayılmaz)
    func perform(_ t: Trick, counted: Bool = true) {
        lastAttention = clock
        if counted { diary.add(\.commands) }
        switch state {
        case .held, .eating, .snacking:
            say("Hav?", for: 1)
            return
        case .airborne, .climbing:
            pendingTrick = t
            return
        case .inBed:
            leaveBed()
            morningOut = false
            vx = facing * 140; vy = -480
            state = .airborne
            pendingTrick = t
            return
        case .hiding:
            comeOut(found: false, text: "Tamam, çıktım!")
            return
        case .grooming:
            say("Önce banyo bitsin! 🛁", for: 1.6)
            return
        case .tugging:
            endTug(dogKeeps: true)
        case .dancing:
            finishDance()
        default:
            break
        }
        if quiet {
            say(focusing ? "Şşş... odaklanıyoruz 🤫" : "Şşş... görüşmedesin 🤫", for: 1.8)
            return
        }
        goal = nil; plan = nil; running = false; leapTarget = nil
        stayUntil = -1
        cuddling = false
        if carriedToy != nil { dropToy() }
        guard platformID != nil else { pendingTrick = t; return }
        if dice() < Trick.successChance(level: learning.level(t)) {
            startTrick(t)
            diary.add(\.shows)
        } else {
            // henüz tam bilmiyor: oturup düşünür
            state = .sitting; timer = 2.2
            let lines = ["Hı? 🤔", "Nasıl yapılıyordu? 🤔", "\(t.title.capitalized(with: Locale(identifier: "tr_TR")))? Hmm… 🤔"]
            say(lines.randomElement()!, for: 1.8)
            onBark?(.small)
        }
    }

    /// Beşlikte havadaki patisine tıklandı
    func highFiveHit() {
        guard state == .trick, trick == .highFive, !highFived else { return }
        highFived = true
        trickTime = max(trickTime, trickDuration - 1.2)
        diary.add(\.highFives)
        needs.cheer(0.05)
        say(["Çak! ✋", "Yaşasın! ✋", "Süper beşlik! ✋"].randomElement()!, for: 1.6)
        onBark?(.double)
        for i in 0..<3 { hearts.append(Heart(dx: CGFloat(i - 1) * 12, age: 0)) }
    }

    // MARK: - Hazine

    /// Yeri koklayıp kazar. fromMenu: sahibi gönderdi (sık sık gönderilirse çoğu zaman bir şey çıkmaz)
    @discardableResult
    func startTreasureDig(fromMenu: Bool = false) -> Bool {
        if fromMenu {
            switch state {
            case .held, .airborne, .climbing, .eating, .snacking, .inBed, .grooming, .hiding:
                say("Şimdi olmaz, sonra arayalım 🐾", for: 1.8)
                return false
            case .tugging:
                endTug(dogKeeps: true)
            default:
                break
            }
            if quiet { say("Şşş... 🤫", for: 1.5); return false }
            goal = nil; plan = nil; running = false
            stayUntil = -1
            cuddling = false
            if carriedToy != nil { dropToy() }
        }
        guard platformID != nil else { return false }
        treasureLuck = !fromMenu || clock - lastTreasure > 120 || dice() < 0.25
        foundTreasure = nil
        startTrick(.treasure)
        return true
    }

    /// Kazı bitti: bir şey çıktı mı
    func revealTreasure() {
        needs.soil(0.06)
        guard treasureLuck else {
            say(["Bir şey çıkmadı… 🤷", "Burada bir şey yokmuş 🤷"].randomElement()!, for: 2)
            return
        }
        lastTreasure = clock
        let item = TreasureBook.pick(box: treasures, roll: dice)
        let new = treasures.add(item.id)
        foundTreasure = (item, clock)
        diary.add(\.treasures)
        if new { diary.add(\.newTreasures) }
        needs.cheer(0.08)
        onBark?(.double)
        let text: String
        if item.rarity == .rare {
            text = new ? "İnanılmaz! \(item.emoji) \(item.name)! ✨" : "Yine \(item.name)! \(item.emoji) ✨"
            for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        } else {
            text = new ? "Buldum: \(item.name)! \(item.emoji)" : "Bir \(item.name.lowercased(with: Locale(identifier: "tr_TR"))) daha! \(item.emoji)"
        }
        say(text, for: 2.8)
    }
}
