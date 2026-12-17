import AppKit
import CoreGraphics

/// Ekranları ve pencereleri macOS'tan okur
extension World {
    // MARK: - Sistemden okuma


    func refresh() {
        guard let main = NSScreen.screens.first else { return }
        let ph = main.frame.height
        let areas = NSScreen.screens.enumerated().map { i, s in
            ScreenArea(groundID: -1 - i,
                       frame: CGRect(x: s.frame.minX, y: ph - s.frame.maxY, width: s.frame.width, height: s.frame.height),
                       groundY: ph - s.visibleFrame.minY,
                       topY: ph - s.visibleFrame.maxY)
        }

        // Bildirim Merkezi yeniden başlarsa süreç numarası değişir: kapanmışsa yeniden bul
        let now = CACurrentMediaTime()
        if NCWatch.app?.isTerminated ?? true, now - NCWatch.lookup > 5 {
            NCWatch.lookup = now
            NCWatch.app = NSRunningApplication
                .runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        }
        let ncPID = NCWatch.app.map { Int($0.processIdentifier) }

        var list: [WindowInfo] = []
        var notif = false
        let allBounds = areas.reduce(areas[0].frame) { $0.union($1.frame) }
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        if let info = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] {
            for w in info {
                let layer = w[kCGWindowLayer as String] as? Int ?? -1
                let pid = w[kCGWindowOwnerPID as String] as? Int ?? 0
                if let ncPID, pid == ncPID, layer >= 0 { notif = true }
                guard layer == 0, pid != myPID,
                      let num = w[kCGWindowNumber as String] as? Int,
                      let b = w[kCGWindowBounds as String] as? NSDictionary,
                      let r = CGRect(dictionaryRepresentation: b) else { continue }
                if let a = w[kCGWindowAlpha as String] as? Double, a < 0.05 { continue }
                if r.width < 100 || r.height < 60 || !r.intersects(allBounds) { continue }
                list.append(WindowInfo(id: num, frame: r))
            }
        }
        notificationVisible = notif
        load(screens: areas, windows: list, primaryHeight: ph)
    }

    /// Pencere hâlâ var mı (başka masaüstünde, simge durumunda ya da gizli olsa bile)
    static func platformWindowExists(_ id: Int) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(id)) as? [[String: Any]]
        else { return false }
        return !info.isEmpty
    }

}

/// Bildirim Merkezi süreci (yeniden başlarsa yeniden aranır)
private enum NCWatch {
    static var app: NSRunningApplication?
    static var lookup: Double = 0
}
