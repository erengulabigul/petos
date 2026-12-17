import AppKit

/// Bir rozet: neyle kazanılır
struct Badge {
    let id: String
    let emoji: String
    let title: String
    /// Kilitliyken menüde yazan: nasıl kazanılır
    let how: String
    let goal: Int
    /// İlerleme: (baştan beri toplam, kaç gün üst üste mola)
    let value: (DayLog, Int) -> Int
}

/// Bütün rozetler
enum BadgeBook {
    static func count(_ kp: KeyPath<DayLog, Int>) -> (DayLog, Int) -> Int { { t, _ in t[keyPath: kp] } }

    static let all: [Badge] = [
        Badge(id: "treat1", emoji: "🍪", title: "İlk ödül", how: "Bir ödül ver", goal: 1, value: count(\.treats)),
        Badge(id: "play10", emoji: "🎾", title: "Oyun arkadaşı", how: "10 kez oynayın", goal: 10, value: count(\.plays)),
        Badge(id: "play100", emoji: "🏆", title: "Yüz oyun", how: "100 kez oynayın (top, kemik, halat, lazer…)", goal: 100, value: count(\.plays)),
        Badge(id: "learn1", emoji: "🎓", title: "İlk numara", how: "Bir numarayı ödülle öğret", goal: 1, value: count(\.learned)),
        Badge(id: "learn5", emoji: "🧠", title: "Çok bilmiş", how: "Ödülle 5 kez bir şey öğret", goal: 5, value: count(\.learned)),
        Badge(id: "pets50", emoji: "💕", title: "Sevgi pıtırcığı", how: "50 kez okşa", goal: 50, value: count(\.pets)),
        Badge(id: "meals30", emoji: "🍖", title: "Obur", how: "30 öğün mama yesin", goal: 30, value: count(\.meals)),
        Badge(id: "sleep10", emoji: "💤", title: "Uykucu", how: "Toplam 10 saat uyusun", goal: 10, value: { t, _ in Int(t.sleep / 3600) }),
        Badge(id: "break1", emoji: "☕", title: "İlk mola", how: "Hatırlatınca mola ver", goal: 1, value: count(\.breaks)),
        Badge(id: "breakStreak7", emoji: "🗓", title: "7 gün üst üste mola", how: "Bir hafta her gün mola ver", goal: 7, value: { _, s in s }),
        Badge(id: "focus1", emoji: "🎯", title: "İlk odak", how: "Bir odak oturumunu bitir", goal: 1, value: count(\.focus)),
        Badge(id: "focus10", emoji: "🧘", title: "Odak ustası", how: "10 odak oturumu bitir", goal: 10, value: count(\.focus)),
        Badge(id: "found1", emoji: "🙈", title: "Buldum!", how: "Saklambaçta onu bul", goal: 1, value: count(\.found)),
        Badge(id: "found10", emoji: "🕵️", title: "Dedektif", how: "Saklambaçta 10 kez bul", goal: 10, value: count(\.found)),
        Badge(id: "bath1", emoji: "🛁", title: "Mis gibi", how: "Banyo yaptır", goal: 1, value: count(\.baths)),
        Badge(id: "brush10", emoji: "🪮", title: "Parlak tüyler", how: "10 kez tara", goal: 10, value: count(\.brushes)),
        Badge(id: "dress1", emoji: "👕", title: "Şık köpek", how: "Dolaptan bir şey giydir", goal: 1, value: count(\.dressups)),
        Badge(id: "photo1", emoji: "📷", title: "İlk fotoğraf", how: "Fotoğrafını çek", goal: 1, value: count(\.photos)),
        Badge(id: "photo10", emoji: "🖼", title: "Albüm", how: "10 fotoğraf çek", goal: 10, value: count(\.photos)),
        Badge(id: "dance10", emoji: "🎵", title: "Dans kralı", how: "10 kez dans etsin", goal: 10, value: count(\.dances)),
        Badge(id: "greet30", emoji: "👋", title: "Hep kapıda", how: "Seni 30 kez karşılasın", goal: 30, value: count(\.greets)),
        Badge(id: "party1", emoji: "🎂", title: "Parti köpeği", how: "Doğum gününü kutla", goal: 1, value: count(\.parties)),
        Badge(id: "highFive1", emoji: "✋", title: "Çak bir beşlik!", how: "Beşlik çakınca patisine tıkla", goal: 1, value: count(\.highFives)),
        Badge(id: "shows20", emoji: "🎪", title: "Gösteri köpeği", how: "Komutla 20 numara yapsın", goal: 20, value: count(\.shows)),
        Badge(id: "treasure1", emoji: "🪙", title: "Hazine avcısı", how: "Kazıp bir hazine bulsun", goal: 1, value: count(\.treasures)),
        Badge(id: "treasure8", emoji: "🧺", title: "Koleksiyoncu", how: "8 farklı hazine bulsun", goal: 8, value: count(\.newTreasures)),
        Badge(id: "treasureAll", emoji: "🏴\u{200D}☠️", title: "Define ustası", how: "Bütün hazineleri bulsun", goal: TreasureBook.all.count, value: count(\.newTreasures)),
        Badge(id: "meeting5", emoji: "🤫", title: "Uslu köpek", how: "5 görüşmende sessizce beklesin", goal: 5, value: count(\.meetings)),
        Badge(id: "catPets10", emoji: "🐱", title: "Kedi dostu", how: "\(Cat.name)'i 10 kez sev", goal: 10, value: count(\.catPets)),
        Badge(id: "catBrush5", emoji: "✨", title: "İpek tüyler", how: "\(Cat.name)'i 5 kez tara", goal: 5, value: count(\.catBrushes)),
        Badge(id: "catMeals20", emoji: "🐟", title: "Kedi aşçısı", how: "\(Cat.name) 20 öğün mama yesin", goal: 20, value: count(\.catMeals)),
    ]
}

/// Kazanılan rozetler ve tarihleri. UserDefaults'ta saklanır.
struct Badges: Equatable {
    var earned: [String: Date] = [:]

    var count: Int { earned.count }

    /// Yeni kazanılanları işaretle ve döndür
    mutating func check(_ diary: Diary, now: Date = Date()) -> [Badge] {
        let streak = diary.breakStreak(now: now)
        var new: [Badge] = []
        for b in BadgeBook.all where earned[b.id] == nil && b.value(diary.totals, streak) >= b.goal {
            earned[b.id] = now
            new.append(b)
        }
        return new
    }

    func save(to d: UserDefaults) {
        d.set(earned.mapValues { $0.timeIntervalSince1970 }, forKey: "badges")
    }

    static func load(from d: UserDefaults) -> Badges {
        let raw = d.dictionary(forKey: "badges") as? [String: Double] ?? [:]
        return Badges(earned: raw.mapValues { Date(timeIntervalSince1970: $0) })
    }

    /// Karamel'in yeni rozet(ler) için söyleyeceği
    static func announcement(_ new: [Badge]) -> String {
        if new.count == 1, let b = new.first { return "Yeni rozet: \(b.emoji) \(b.title)! 🏅" }
        return "\(new.count) yeni rozet kazandım! 🏅 Menüye bak"
    }
}

/// Rozetler menüsü: kazanılanlar tarihleriyle, kilitliler nasıl kazanılacağıyla
final class BadgeMenu: NSObject {
    @objc private func noop(_ sender: NSMenuItem) {}

    func menu(_ badges: Badges, diary: Diary, now: Date = Date()) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMMM yyyy"
        let earned = BadgeBook.all.filter { badges.earned[$0.id] != nil }
            .sorted { badges.earned[$0.id]! > badges.earned[$1.id]! }
        let locked = BadgeBook.all.filter { badges.earned[$0.id] == nil }
        if earned.isEmpty {
            let i = m.addItem(withTitle: "Henüz rozet yok — oynamaya başla!", action: nil, keyEquivalent: "")
            i.isEnabled = false
        }
        for b in earned {
            let i = m.addItem(withTitle: "\(b.emoji) \(b.title) — \(f.string(from: badges.earned[b.id]!))",
                              action: #selector(noop(_:)), keyEquivalent: "")
            i.target = self
        }
        if !locked.isEmpty {
            m.addItem(.separator())
            let h = m.addItem(withTitle: "Kilitli", action: nil, keyEquivalent: "")
            h.isEnabled = false
            let streak = diary.breakStreak(now: now)
            for b in locked {
                let v = min(b.goal, b.value(diary.totals, streak))
                let progress = b.goal > 1 ? " (\(v)/\(b.goal))" : ""
                let i = m.addItem(withTitle: "🔒 \(b.title): \(b.how)\(progress)", action: nil, keyEquivalent: "")
                i.isEnabled = false
            }
        }
        return m
    }
}
