import XCTest
import Foundation
@testable import petos
#if canImport(AppKit)
import AppKit
#endif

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

/// Resmin piksellerini karşılaştırmak için (Mac'te TIFF verisi, Windows'ta piksel dizisi)
extension PetImage {
    var testPixels: Data? {
        #if canImport(AppKit)
        return tiffRepresentation
        #else
        return px.withUnsafeBytes { Data($0) }
        #endif
    }
}
