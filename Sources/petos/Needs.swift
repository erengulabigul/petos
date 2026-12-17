import Foundation

/// Karamel'in ihtiyaçları: açlık ve keyif. Uygulama kapanınca kaydedilir, açılınca geçen süre kadar ilerler.
struct Needs: Equatable {
    /// ~90 dakikada tamamen acıkır
    static let hungerPerSecond = 1.0 / 5400
    /// ilgilenilmezse ~25 dakikada sıkılır
    static let moodPerSecond = 1.0 / 1500
    /// Bu açlıkta mamaya gider
    static let hungryAt = 0.7
    /// Bir porsiyon mama açlığı bu kadar giderir
    static let portion = 0.6
    /// Bu açlığın altında doymuş sayılır
    static let fullAt = 0.25
    /// Uygulama kapalıyken keyif en fazla buraya kadar düşer
    static let offlineMoodFloor = 0.35

    /// 0 tok … 1 çok aç
    var hunger = 0.3
    /// 0 sıkılmış … 1 çok mutlu
    var mood = 0.6
    /// En son ne zaman mama yedi
    var lastMeal: Date?

    var isHungry: Bool { hunger > Needs.hungryAt }

    mutating func advance(_ dt: Double) {
        guard dt > 0 else { return }
        hunger = min(1, hunger + dt * Needs.hungerPerSecond)
        mood = max(0, mood - dt * Needs.moodPerSecond)
    }

    /// Uygulama kapalıyken (ya da Karamel gizliyken) geçen süre: acıkır ama çok sıkılmaz
    mutating func catchUp(elapsed: Double) {
        guard elapsed > 0 else { return }
        hunger = min(1, hunger + elapsed * Needs.hungerPerSecond)
        mood = max(min(mood, Needs.offlineMoodFloor), mood - elapsed * Needs.moodPerSecond)
    }

    mutating func cheer(_ amount: Double) { mood = min(1, mood + amount) }

    mutating func eatPortion() { hunger = max(0, hunger - Needs.portion); lastMeal = Date() }

    // MARK: Kayıt

    private static let hungerKey = "needsHunger", moodKey = "needsMood", savedKey = "needsSavedAt",
                       mealKey = "needsLastMeal"

    func save(to d: UserDefaults, now: Date = Date()) {
        d.set(hunger, forKey: Needs.hungerKey)
        d.set(mood, forKey: Needs.moodKey)
        d.set(now.timeIntervalSince1970, forKey: Needs.savedKey)
        d.set(lastMeal?.timeIntervalSince1970, forKey: Needs.mealKey)
    }

    static func load(from d: UserDefaults, now: Date = Date()) -> Needs {
        var n = Needs()
        n.lastMeal = (d.object(forKey: mealKey) as? Double).map { Date(timeIntervalSince1970: $0) }
        guard let h = d.object(forKey: hungerKey) as? Double,
              let m = d.object(forKey: moodKey) as? Double,
              let t = d.object(forKey: savedKey) as? Double else { return n }
        n.hunger = min(1, max(0, h))
        n.mood = min(1, max(0, m))
        n.catchUp(elapsed: now.timeIntervalSince1970 - t)
        return n
    }
}

/// Ödülle öğrenme: bir numaradan hemen sonra ödül verilirse o numarayı daha sık yapar
struct Learning: Equatable {
    static let maxLevel = 5
    /// Bu kadar saniye içinde verilen ödül, son yapılan numaraya sayılır
    static let window = 10.0

    private(set) var levels: [String: Int] = [:]

    func level(_ t: Trick) -> Int { levels["\(t)"] ?? 0 }

    /// Numaranın seçilme ağırlığı çarpanı
    func weight(_ t: Trick) -> Double { 1 + 0.8 * Double(level(t)) }

    /// Ödül verildi: seviye arttı mı
    @discardableResult
    mutating func reward(_ t: Trick) -> Bool {
        let l = level(t)
        guard l < Learning.maxLevel else { return false }
        levels["\(t)"] = l + 1
        return true
    }

    /// En çok öğrendiği numara
    var favorite: (Trick, Int)? {
        Trick.allCases.map { ($0, level($0)) }.filter { $0.1 > 0 }.max { $0.1 < $1.1 }
    }

    func save(to d: UserDefaults) { d.set(levels, forKey: "trickLevels") }

    static func load(from d: UserDefaults) -> Learning {
        var l = Learning()
        l.levels = (d.dictionary(forKey: "trickLevels") as? [String: Int]) ?? [:]
        return l
    }
}

/// Yılbaşı: 15 Aralık – 6 Ocak arası süsler
enum Holiday {
    static func inSeason(_ d: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.month, .day], from: d)
        return (c.month == 12 && (c.day ?? 0) >= 15) || (c.month == 1 && (c.day ?? 99) <= 6)
    }

    static func isNewYearsDay(_ d: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.month, .day], from: d)
        return c.month == 1 && c.day == 1
    }
}

/// Gün düzeni: yatma ve kalkma saatleri (gece yarısını aşabilir)
struct DayClock: Equatable {
    var bedtime = 23
    var wake = 7

    /// [from, to) aralığında mı (saat 24'te başa sarar)
    static func within(_ h: Int, from a: Int, to b: Int) -> Bool {
        a == b ? false : a < b ? (h >= a && h < b) : (h >= a || h < b)
    }

    func isNight(_ hour: Int) -> Bool { DayClock.within(hour, from: bedtime, to: wake) }
    /// Yatmadan önceki iki saat
    func isEvening(_ hour: Int) -> Bool { DayClock.within(hour, from: (bedtime + 22) % 24, to: bedtime) }
}

/// Türkçe ekler
enum Turkish {
    private static let vowels: Set<Character> = ["a", "e", "ı", "i", "o", "ö", "u", "ü", "A", "E", "I", "İ", "O", "Ö", "U", "Ü"]

    private static func harmony(_ v: Character) -> String {
        switch v {
        case "a", "ı", "A", "I": return "ı"
        case "e", "i", "E", "İ": return "i"
        case "o", "u", "O", "U": return "u"
        default: return "ü"
        }
    }

    /// Belirtme hâli: Karamel'i, Boncuk'u, Fındık'ı, Maya'yı
    static func accusative(_ name: String) -> String {
        guard let lastChar = name.last else { return name }
        guard let v = name.last(where: { vowels.contains($0) }) else { return name + "'i" }
        return name + "'" + (vowels.contains(lastChar) ? "y" : "") + harmony(v)
    }

    /// İlgi hâli: Karamel'in, Boncuk'un, Fındık'ın, Maya'nın
    static func genitive(_ name: String) -> String {
        guard let lastChar = name.last else { return name }
        guard let v = name.last(where: { vowels.contains($0) }) else { return name + "'in" }
        return name + "'" + (vowels.contains(lastChar) ? "n" : "") + harmony(v) + "n"
    }
}
