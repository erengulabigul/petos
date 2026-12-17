import XCTest
import Foundation

extension XCTestCase {
    /// Teste özel geçici ayar deposu. Ad bir dosya yolu olduğu için ayarlar ~/Library/Preferences'a değil
    /// geçici klasöre yazılır; test bitince o dosya da silinir. Testler arkalarında ayar dosyası bırakmaz.
    func scratchDefaults(_ tag: String = "test") -> UserDefaults {
        let path = NSTemporaryDirectory() + "petos-\(tag)-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: path)!
        addTeardownBlock {
            d.removePersistentDomain(forName: path)
            try? FileManager.default.removeItem(atPath: path + ".plist")
        }
        return d
    }
}
