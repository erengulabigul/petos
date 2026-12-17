import AppKit

/// Kazarken bulunan bir şey
struct Treasure: Equatable {
    enum Rarity: Int { case common = 1, uncommon, rare }
    let id: String
    let emoji: String
    let name: String
    let rarity: Rarity
}

/// Bütün hazineler
enum TreasureBook {
    static let all: [Treasure] = [
        Treasure(id: "sock", emoji: "🧦", name: "Eski çorap", rarity: .common),
        Treasure(id: "leaf", emoji: "🍂", name: "Kuru yaprak", rarity: .common),
        Treasure(id: "pebble", emoji: "🪨", name: "Çakıl taşı", rarity: .common),
        Treasure(id: "acorn", emoji: "🌰", name: "Meşe palamudu", rarity: .common),
        Treasure(id: "feather", emoji: "🪶", name: "Kuş tüyü", rarity: .common),
        Treasure(id: "button", emoji: "🔘", name: "Kayıp düğme", rarity: .common),
        Treasure(id: "key", emoji: "🔑", name: "Paslı anahtar", rarity: .uncommon),
        Treasure(id: "shell", emoji: "🐚", name: "Deniz kabuğu", rarity: .uncommon),
        Treasure(id: "duck", emoji: "🦆", name: "Lastik ördek", rarity: .uncommon),
        Treasure(id: "marble", emoji: "🔵", name: "Mavi misket", rarity: .uncommon),
        Treasure(id: "spoon", emoji: "🥄", name: "Gümüş kaşık", rarity: .uncommon),
        Treasure(id: "coin", emoji: "🪙", name: "Eski altın para", rarity: .rare),
        Treasure(id: "gem", emoji: "💎", name: "Parlak taş", rarity: .rare),
        Treasure(id: "goldbone", emoji: "🦴", name: "Altın kemik", rarity: .rare),
        Treasure(id: "fossil", emoji: "🦖", name: "Dinozor fosili", rarity: .rare),
        Treasure(id: "vase", emoji: "🏺", name: "Antik vazo", rarity: .rare),
    ]

    static func item(_ id: String) -> Treasure? { all.first { $0.id == id } }

    /// Önce nadirlik seçilir (sıradan 10, ara sıra 4, nadir 1), sonra o gruptan biri;
    /// henüz bulunmamışlar biraz daha olası.
    static func pick(box: TreasureBox, roll: () -> Double) -> Treasure {
        let r = roll() * 15
        let rarity: Treasure.Rarity = r < 10 ? .common : r < 14 ? .uncommon : .rare
        let group = all.filter { $0.rarity == rarity }
        let weights = group.map { box.count($0.id) == 0 ? 2.0 : 1.0 }
        var x = roll() * weights.reduce(0, +)
        for (t, w) in zip(group, weights) {
            if x < w { return t }
            x -= w
        }
        return group.last!
    }
}

/// Bulunan hazineler: kaç tane, ilk ne zaman. UserDefaults'ta saklanır.
struct TreasureBox: Equatable {
    var counts: [String: Int] = [:]
    var first: [String: Date] = [:]

    func count(_ id: String) -> Int { counts[id] ?? 0 }
    /// Kaç farklı hazine bulundu
    var kinds: Int { counts.filter { $0.value > 0 }.count }

    /// Ekle; ilk kez mi bulundu
    @discardableResult
    mutating func add(_ id: String, now: Date = Date()) -> Bool {
        let new = count(id) == 0
        counts[id] = count(id) + 1
        if new { first[id] = now }
        return new
    }

    func save(to d: UserDefaults) {
        d.set(counts, forKey: "treasures")
        d.set(first.mapValues { $0.timeIntervalSince1970 }, forKey: "treasureDates")
    }

    static func load(from d: UserDefaults) -> TreasureBox {
        var b = TreasureBox()
        b.counts = d.dictionary(forKey: "treasures") as? [String: Int] ?? [:]
        let dates = d.dictionary(forKey: "treasureDates") as? [String: Double] ?? [:]
        b.first = dates.mapValues { Date(timeIntervalSince1970: $0) }
        return b
    }
}

/// Hazine koleksiyonu menüsü: bulunanlar (kaç tane, ilk ne zaman), bulunmayanlar soru işareti
final class TreasureMenu: NSObject {
    @objc private func noop(_ sender: NSMenuItem) {}

    /// dig: "hazine aramaya gönder" eylemi
    func menu(_ box: TreasureBox, target: AnyObject, dig: Selector) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let h = m.addItem(withTitle: "Kazarken bulduğu hazineler (\(box.kinds)/\(TreasureBook.all.count))", action: nil, keyEquivalent: "")
        h.isEnabled = false
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMMM"
        for t in TreasureBook.all {
            let n = box.count(t.id)
            let title: String
            if n > 0 {
                let when = box.first[t.id].map { " — ilk: \(f.string(from: $0))" } ?? ""
                let star = t.rarity == .rare ? " ✨" : ""
                title = "\(t.emoji) \(t.name)\(n > 1 ? " ×\(n)" : "")\(star)\(when)"
            } else {
                title = t.rarity == .rare ? "❓ Nadir bir hazine" : "❓ ???"
            }
            let i = m.addItem(withTitle: title, action: #selector(noop(_:)), keyEquivalent: "")
            i.target = self
            i.isEnabled = n > 0
        }
        m.addItem(.separator())
        let d = m.addItem(withTitle: "🐾 Hazine aramaya gönder", action: dig, keyEquivalent: "")
        d.target = target
        return m
    }
}
