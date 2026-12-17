import AppKit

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
