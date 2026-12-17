import AppKit

/// GitHub'daki son sürümü denetler; yenisi varsa indirip kurar ve uygulamayı yeniden başlatır.
final class Updater {
    static let repo = "erengulabigul/petos"

    struct Release: Equatable {
        let version: String
        let zipURL: URL
        let notes: String
    }

    enum CheckResult {
        case upToDate(String)
        case available(Release)
        case failed(String)
    }

    /// Bilinen yeni sürüm (menüde gösterilir)
    private(set) var available: Release?
    private(set) var installing = false
    private(set) var lastCheck: Date?

    let current: String

    init(current: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0") {
        self.current = current
    }

    /// Paketten çalışan gerçek bir sürüm mü (geliştirme sürümü kendini güncellemez)
    static var canUpdate: Bool { Bundle.main.bundleIdentifier == "com.petos.app" }

    // MARK: - Sürüm karşılaştırma

    /// "v1.2.0" → [1, 2, 0]
    static func components(_ v: String) -> [Int] {
        let t = v.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return t.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = components(a), y = components(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// GitHub API yanıtından sürümü çıkarır
    static func parse(_ data: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]],
              let zip = assets.first(where: { ($0["name"] as? String) == "petos.zip" }),
              let urlString = zip["browser_download_url"] as? String,
              let url = URL(string: urlString) else { return nil }
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return Release(version: version, zipURL: url, notes: json["body"] as? String ?? "")
    }

    // MARK: - Denetleme

    func check(completion: @escaping (CheckResult) -> Void) {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Updater.repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("petos-updater", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.lastCheck = Date()
                if let error {
                    completion(.failed(error.localizedDescription)); return
                }
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200, let r = Updater.parse(data) else {
                    completion(.failed("Sürüm bilgisi okunamadı.")); return
                }
                if Updater.isNewer(r.version, than: self.current) {
                    self.available = r
                    completion(.available(r))
                } else {
                    self.available = nil
                    completion(.upToDate(self.current))
                }
            }
        }.resume()
    }

    // MARK: - Kurma

    /// İndirir, doğrular; sonra uygulama kapanınca eskisini yenisiyle değiştirip açan küçük bir betik başlatır.
    func install(_ r: Release, completion: @escaping (String?) -> Void) {
        guard !installing else { return }
        let dest = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: dest.deletingLastPathComponent().path) else {
            completion("Uygulama klasörüne yazılamıyor. Kurulum satırını Terminal'de çalıştırabilirsin.")
            return
        }
        installing = true
        URLSession.shared.downloadTask(with: r.zipURL) { [weak self] file, response, error in
            let result: String? = {
                guard let file, error == nil, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    return "İndirilemedi: \(error?.localizedDescription ?? "bağlantı hatası")"
                }
                return Updater.stage(zip: file, version: r.version, dest: dest)
            }()
            DispatchQueue.main.async {
                self?.installing = false
                completion(result)
                if result == nil { NSApp.terminate(nil) }   // betik uygulamanın kapanmasını bekliyor
            }
        }.resume()
    }

    /// ZIP'i açar, içindeki uygulamayı doğrular ve değiştirme betiğini başlatır. Hata varsa açıklamasını döner.
    private static func stage(zip: URL, version: String, dest: URL) -> String? {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("petos-update-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            let z = tmp.appendingPathComponent("petos.zip")
            try fm.moveItem(at: zip, to: z)
            guard run("/usr/bin/ditto", ["-x", "-k", z.path, tmp.path]) == 0 else { return "Dosya açılamadı." }
        } catch {
            return "Dosya hazırlanamadı: \(error.localizedDescription)"
        }
        let app = tmp.appendingPathComponent("petos.app")
        guard let b = Bundle(url: app), b.bundleIdentifier == "com.petos.app",
              (b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) == version else {
            return "İndirilen dosya beklenen sürüm değil."
        }
        let script = """
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
        DEST="$1"; NEW="$2"; TMP="$3"
        rm -rf "$DEST.old"
        # eskisi kenara alınamazsa hiçbir şeye dokunma; yenisi kopyalanamazsa eskisini geri koy
        if mv "$DEST" "$DEST.old"; then
            if ditto "$NEW" "$DEST"; then
                rm -rf "$DEST.old"
            else
                rm -rf "$DEST"; mv "$DEST.old" "$DEST"
            fi
        fi
        xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
        open "$DEST"
        rm -rf "$TMP"
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "petos-update", dest.path, app.path, tmp.path]
        do { try p.run() } catch { return "Kurulum başlatılamadı: \(error.localizedDescription)" }
        return nil
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
