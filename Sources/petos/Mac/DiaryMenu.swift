import AppKit

/// Günlük menüsü: bugün en üstte, önceki günler alt menüde
final class DiaryMenu: NSObject {
    @objc private func noop(_ sender: NSMenuItem) {}

    private func item(_ s: String, font: NSFont = .menuFont(ofSize: 0), color: NSColor = .labelColor) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: #selector(noop(_:)), keyEquivalent: "")
        i.target = self
        i.attributedTitle = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        return i
    }

    private func fill(_ m: NSMenu, _ l: DayLog, hour: Int, hungry: Bool = false) {
        let note = NSFont(descriptor: NSFont.menuFont(ofSize: 0).fontDescriptor.withSymbolicTraits(.italic), size: 0)
            ?? .menuFont(ofSize: 0)
        m.addItem(item("“\(Diary.note(l, hour: hour, hungry: hungry))”", font: note, color: .secondaryLabelColor))
        for line in Diary.lines(l) { m.addItem(item(line)) }
    }

    func menu(_ diary: Diary, name: String, hungry: Bool = false, now: Date = Date()) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let hour = Calendar.current.component(.hour, from: now)
        let header = NSMenuItem(title: "\(Turkish.genitive(name)) günlüğü — Bugün", action: nil, keyEquivalent: "")
        header.isEnabled = false
        m.addItem(header)
        fill(m, diary.log(on: now), hour: hour, hungry: hungry)
        let todayKey = Diary.key(now)
        let past = diary.days.keys.filter { $0 < todayKey }.sorted(by: >)
        let nonEmpty = past.filter { !(diary.days[$0]?.isEmpty ?? true) }
        if !nonEmpty.isEmpty {
            m.addItem(.separator())
            let sub = NSMenu()
            sub.autoenablesItems = false
            for k in nonEmpty {
                let dm = NSMenu()
                dm.autoenablesItems = false
                fill(dm, diary.days[k]!, hour: 23)
                let di = NSMenuItem(title: Diary.dayTitle(k, today: now), action: nil, keyEquivalent: "")
                di.submenu = dm
                sub.addItem(di)
            }
            let pi = NSMenuItem(title: "Önceki günler", action: nil, keyEquivalent: "")
            pi.submenu = sub
            m.addItem(pi)
        }
        return m
    }
}
