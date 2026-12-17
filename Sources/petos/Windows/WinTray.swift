import Foundation
import WinSDK

/// Saatin yanındaki simge (bildirim alanı)
final class TrayIcon {
    static let callbackMessage = UINT(WM_APP) + 1
    private var nid = NOTIFYICONDATAW()

    init(hwnd: HWND, icon: HICON?, tip: String) {
        nid.cbSize = DWORD(MemoryLayout<NOTIFYICONDATAW>.size)
        nid.hWnd = hwnd
        nid.uID = 1
        nid.uFlags = UINT(NIF_MESSAGE | NIF_ICON | NIF_TIP)
        nid.uCallbackMessage = TrayIcon.callbackMessage
        nid.hIcon = icon
        TrayIcon.copy(tip, into: &nid.szTip)
    }

    /// Sabit uzunluklu UTF-16 alana yaz (sonunda 0)
    private static func copy<T>(_ s: String, into field: inout T) {
        withUnsafeMutableBytes(of: &field) { raw in
            let buf = raw.bindMemory(to: UInt16.self)
            let chars = Array(s.utf16.prefix(buf.count - 1))
            for (i, c) in chars.enumerated() { buf[i] = c }
            buf[chars.count] = 0
        }
    }

    func add() { _ = Shell_NotifyIconW(DWORD(NIM_ADD), &nid) }
    func remove() { _ = Shell_NotifyIconW(DWORD(NIM_DELETE), &nid) }

    func setTip(_ tip: String) {
        TrayIcon.copy(tip, into: &nid.szTip)
        nid.uFlags = UINT(NIF_TIP)
        _ = Shell_NotifyIconW(DWORD(NIM_MODIFY), &nid)
        nid.uFlags = UINT(NIF_MESSAGE | NIF_ICON | NIF_TIP)
    }

    /// Simgenin üstünde kısa bir bilgi balonu
    func notify(title: String, text: String) {
        TrayIcon.copy(title, into: &nid.szInfoTitle)
        TrayIcon.copy(text, into: &nid.szInfo)
        nid.dwInfoFlags = DWORD(NIIF_INFO)
        nid.uFlags = UINT(NIF_INFO)
        _ = Shell_NotifyIconW(DWORD(NIM_MODIFY), &nid)
        nid.uFlags = UINT(NIF_MESSAGE | NIF_ICON | NIF_TIP)
    }
}

/// Açılır menü: her öğenin bir numarası ve çalışacak işi var. Menü her açılışta yeniden kurulur.
final class PopupMenu {
    let handle: HMENU
    private(set) var actions: [Int: () -> Void]
    private var nextID: Int
    private var children: [PopupMenu] = []
    /// Alt menüleri üst menü yok eder
    private var isChild = false

    init(firstID: Int = 100) {
        handle = CreatePopupMenu()
        actions = [:]
        nextID = firstID
    }

    @discardableResult
    func item(_ title: String, checked: Bool = false, enabled: Bool = true, _ action: (() -> Void)? = nil) -> Int {
        let id = nextID
        nextID += 1
        var flags = MF_STRING
        if checked { flags |= MF_CHECKED }
        if !enabled || action == nil { flags |= MF_GRAYED }
        if let action { actions[id] = action }
        withWide(title) { _ = AppendMenuW(handle, UINT(flags), UINT_PTR(id), $0) }
        return id
    }

    /// Bilgi satırı (tıklanmaz)
    func info(_ title: String) { item(title, enabled: false) }

    func separator() { _ = AppendMenuW(handle, UINT(MF_SEPARATOR), 0, nil) }

    func submenu(_ title: String, _ build: (PopupMenu) -> Void) {
        let sub = PopupMenu(firstID: nextID)
        sub.isChild = true
        build(sub)
        nextID = sub.nextID
        for (k, v) in sub.allActions() { actions[k] = v }
        children.append(sub)
        withWide(title) { _ = AppendMenuW(handle, UINT(MF_POPUP), UINT_PTR(UInt(bitPattern: sub.handle)), $0) }
    }

    private func allActions() -> [Int: () -> Void] { actions }

    /// İmlecin yerinde aç; seçilen öğenin numarası WM_COMMAND ile owner'a gelir
    func show(owner: HWND) {
        var p = POINT()
        _ = GetCursorPos(&p)
        _ = SetForegroundWindow(owner)
        _ = TrackPopupMenu(handle, UINT(TPM_RIGHTBUTTON | TPM_BOTTOMALIGN), p.x, p.y, 0, owner, nil)
        _ = PostMessageW(owner, UINT(WM_NULL), 0, 0)
    }

    deinit { if !isChild { _ = DestroyMenu(handle) } }   // alt menüler üst menüyle birlikte gider
}

/// Bir pixel-art resminden simge (görünen kısmı kırpılıp kareye sığdırılır)
func makeIcon(_ img: PetImage, size n: Int = 32) -> HICON? {
    // görünen piksellerin sınırı
    var x0 = img.w, y0 = img.h, x1 = -1, y1 = -1
    for y in 0..<img.h { for x in 0..<img.w where img.px[y * img.w + x] != 0 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
    guard x1 >= x0, y1 >= y0 else { return nil }
    let cw = x1 - x0 + 1, ch = y1 - y0 + 1
    let k = Double(max(cw, ch)) / Double(n)
    let ox = (Double(n) - Double(cw) / k) / 2, oy = (Double(n) - Double(ch) / k) / 2

    let screen = GetDC(nil)
    defer { _ = ReleaseDC(nil, screen) }
    var bmi = dibInfo(n, n)
    var bits: UnsafeMutableRawPointer?
    guard let color = CreateDIBSection(screen, &bmi, UINT(DIB_RGB_COLORS), &bits, nil, 0), let bits else { return nil }
    defer { _ = DeleteObject(UnsafeMutableRawPointer(color)) }
    let p = bits.assumingMemoryBound(to: UInt32.self)
    for y in 0..<n {
        for x in 0..<n {
            let sx = Int((Double(x) - ox) * k) + x0, sy = Int((Double(y) - oy) * k) + y0
            var v: UInt32 = 0
            if sx >= x0, sx <= x1, sy >= y0, sy <= y1 {
                let c = img.px[sy * img.w + sx]
                if c != 0 { v = 0xFF00_0000 | c }
            }
            p[y * n + x] = v
        }
    }
    guard let mask = CreateBitmap(Int32(n), Int32(n), 1, 1, nil) else { return nil }
    defer { _ = DeleteObject(UnsafeMutableRawPointer(mask)) }
    var ii = ICONINFO()
    ii.fIcon = true
    ii.hbmMask = mask
    ii.hbmColor = color
    return CreateIconIndirect(&ii)
}
