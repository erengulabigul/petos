import AppKit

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
