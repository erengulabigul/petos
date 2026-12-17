import Foundation
import WinSDK

// Ekranlar (EnumDisplayMonitors) ve pencereler (EnumWindows + DWM sınırları) okunur; platform hesabı çekirdekte.

private var foundMonitors: [(frame: RECT, work: RECT, primary: Bool)] = []
private var foundWindows: [HWND] = []

/// Masaüstü ve görev çubuğu gibi "pencere" sayılmayanlar
private let shellClasses: Set<String> = ["Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd",
                                         "Windows.UI.Core.CoreWindow", "NotifyIconOverflowWindow"]

extension World {
    static func platformWindowExists(_ id: Int) -> Bool {
        guard let h = HWND(bitPattern: id) else { return false }
        return ok(IsWindow(h))
    }

    func refresh() {
        let s = uiScale
        func rect(_ r: RECT) -> CGRect {
            CGRect(x: CGFloat(r.left) / s, y: CGFloat(r.top) / s,
                   width: CGFloat(r.right - r.left) / s, height: CGFloat(r.bottom - r.top) / s)
        }

        foundMonitors = []
        _ = EnumDisplayMonitors(nil, nil, { hmon, _, _, _ in
            var mi = MONITORINFO()
            mi.cbSize = DWORD(MemoryLayout<MONITORINFO>.size)
            if let hmon, ok(GetMonitorInfoW(hmon, &mi)) {
                foundMonitors.append((mi.rcMonitor, mi.rcWork, (mi.dwFlags & DWORD(MONITORINFOF_PRIMARY)) != 0))
            }
            return true
        }, 0)
        guard !foundMonitors.isEmpty else { return }
        let ordered = foundMonitors.filter { $0.primary } + foundMonitors.filter { !$0.primary }
        let areas = ordered.enumerated().map { i, m in
            ScreenArea(groundID: -1 - i, frame: rect(m.frame),
                       groundY: CGFloat(m.work.bottom) / s, topY: CGFloat(m.work.top) / s)
        }
        let all = areas.reduce(areas[0].frame) { $0.union($1.frame) }

        foundWindows = []
        _ = EnumWindows({ h, _ in
            if let h { foundWindows.append(h) }
            return true
        }, 0)
        let me = GetCurrentProcessId()
        var list: [WindowInfo] = []
        var name = [WCHAR](repeating: 0, count: 128)
        for h in foundWindows {
            guard ok(IsWindowVisible(h)), !ok(IsIconic(h)) else { continue }
            var pid: DWORD = 0
            _ = GetWindowThreadProcessId(h, &pid)
            if pid == me { continue }
            let ex = GetWindowLongPtrW(h, GWL_EXSTYLE)
            if ex & LONG_PTR(WS_EX_TOOLWINDOW) != 0 { continue }
            if GetWindowTextLengthW(h) == 0 { continue }
            var cloaked: DWORD = 0
            if DwmGetWindowAttribute(h, DWORD(DWMWA_CLOAKED.rawValue), &cloaked, DWORD(MemoryLayout<DWORD>.size)) >= 0,
               cloaked != 0 { continue }
            let n = GetClassNameW(h, &name, Int32(name.count))
            if n > 0, shellClasses.contains(String(decoding: name[0..<Int(n)], as: UTF16.self)) { continue }
            var r = RECT()
            if DwmGetWindowAttribute(h, DWORD(DWMWA_EXTENDED_FRAME_BOUNDS.rawValue), &r, DWORD(MemoryLayout<RECT>.size)) < 0 {
                _ = GetWindowRect(h, &r)
            }
            let f = rect(r)
            if f.width < 100 || f.height < 60 || !f.intersects(all) { continue }
            list.append(WindowInfo(id: Int(bitPattern: UnsafeMutableRawPointer(h)), frame: f))
        }
        notificationVisible = false
        load(screens: areas, windows: list, primaryHeight: areas[0].frame.height)
    }
}
