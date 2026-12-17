import AppKit

/// Menüdeki "Neler yapabilir?" rehberi: her özellik başlık + kısa açıklama olarak okunur,
/// tıklanınca Karamel ya gösterir (top atılır, dans eder…) ya da nasıl yapılacağını söyler.
final class FeatureGuide: NSObject {
    struct Feature {
        let emoji: String
        let title: String
        let text: String
        /// Tıklanınca ne olur ("Dene")
        let action: () -> Void
        /// Tıklama ipucu: dener mi, yoksa sadece anlatır mı
        var tryIt = true
    }

    struct Section {
        let title: String
        let features: [Feature]
    }

    private var actions: [() -> Void] = []

    func menu(_ sections: [Section]) -> NSMenu {
        actions = []
        let m = NSMenu()
        m.autoenablesItems = false
        let intro = NSMenuItem()
        intro.attributedTitle = NSAttributedString(string: "Bir özelliğe tıkla: Karamel göstersin ya da anlatsın.",
                                                   attributes: [.font: NSFont.menuFont(ofSize: 11),
                                                                .foregroundColor: NSColor.secondaryLabelColor])
        intro.isEnabled = false
        m.addItem(intro)
        for s in sections {
            m.addItem(.separator())
            let header = NSMenuItem()
            header.attributedTitle = NSAttributedString(string: s.title.uppercased(),
                                                        attributes: [.font: NSFont.boldSystemFont(ofSize: 10.5),
                                                                     .foregroundColor: NSColor.secondaryLabelColor])
            header.isEnabled = false
            m.addItem(header)
            for f in s.features {
                let item = NSMenuItem(title: f.title, action: #selector(run(_:)), keyEquivalent: "")
                item.target = self
                item.tag = actions.count
                actions.append(f.action)
                item.attributedTitle = FeatureGuide.title(f)
                item.toolTip = f.tryIt ? "Tıkla: dene" : "Tıkla: Karamel anlatsın"
                m.addItem(item)
            }
        }
        return m
    }

    static func title(_ f: Feature) -> NSAttributedString {
        let s = NSMutableAttributedString(string: "\(f.emoji)  \(f.title)",
                                          attributes: [.font: NSFont.menuFont(ofSize: 13.5).bold])
        if f.tryIt {
            s.append(NSAttributedString(string: "   ▶ dene", attributes: [.font: NSFont.menuFont(ofSize: 11),
                                                                         .foregroundColor: NSColor.controlAccentColor]))
        }
        let para = NSMutableParagraphStyle()
        para.headIndent = 0
        para.paragraphSpacingBefore = 1
        s.append(NSAttributedString(string: "\n" + f.text, attributes: [.font: NSFont.menuFont(ofSize: 11.5),
                                                                       .foregroundColor: NSColor.secondaryLabelColor,
                                                                       .paragraphStyle: para]))
        return s
    }

    @objc private func run(_ sender: NSMenuItem) {
        guard actions.indices.contains(sender.tag) else { return }
        actions[sender.tag]()
    }
}

private extension NSFont {
    var bold: NSFont { NSFontManager.shared.convert(self, toHaveTrait: .boldFontMask) }
}
