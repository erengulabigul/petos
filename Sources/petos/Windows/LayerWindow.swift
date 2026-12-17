import Foundation
import WinSDK

/// Saydam, her zaman üstte, odak çalmayan bir pencere. İçeriği Surface'ten piksel piksel basılır (UpdateLayeredWindow).
/// Saydam pikseller tıklamaları alttaki pencerelere geçirir; yalnızca çizili yerler tıklanır.
final class LayerWindow: ShellWindow {
    private static var all: [HWND: LayerWindow] = [:]
    private static let className = "petos.layer"
    private static var registered = false

    let hwnd: HWND
    var onMouse: ((MouseEvent) -> Void)?
    private(set) var shown = false
    private(set) var pixelOrigin = POINT(x: -32000, y: -32000)
    private var captured = false

    private var dc: HDC?
    private var bitmap: HBITMAP?
    private var stockBitmap: HGDIOBJ?
    private var bits: UnsafeMutableRawPointer?
    private var bw = 0, bh = 0

    /// clickThrough: hiç tıklanmaz (lazer noktası gibi)
    init(clickThrough: Bool = false) {
        LayerWindow.register()
        var ex = WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST
        if clickThrough { ex |= WS_EX_TRANSPARENT }
        hwnd = withWide(LayerWindow.className) { cls in
            withWide("petos") { title in
                CreateWindowExW(DWORD(ex), cls, title, DWORD(WS_POPUP), -32000, -32000, 1, 1, nil, nil, hInstance, nil)
            }
        }!
        LayerWindow.all[hwnd] = self
    }

    private static func register() {
        guard !registered else { return }
        registered = true
        withWide(className) { name in
            var wc = WNDCLASSEXW()
            wc.cbSize = UINT(MemoryLayout<WNDCLASSEXW>.size)
            wc.lpfnWndProc = { hwnd, msg, wParam, lParam in
                guard let hwnd, let w = LayerWindow.all[hwnd] else { return DefWindowProcW(hwnd, msg, wParam, lParam) }
                return w.handle(msg, wParam, lParam)
            }
            wc.hInstance = hInstance
            wc.hCursor = LoadCursorW(nil, resourceID(32512))   // IDC_ARROW
            wc.lpszClassName = name
            _ = RegisterClassExW(&wc)
        }
    }

    private func handle(_ msg: UINT, _ wParam: WPARAM, _ lParam: LPARAM) -> LRESULT {
        switch msg {
        case UINT(WM_MOUSEACTIVATE):
            return LRESULT(MA_NOACTIVATE)
        case UINT(WM_LBUTTONDOWN):
            captured = true
            _ = SetCapture(hwnd)
            onMouse?(.down(cursorPoint()))
            return 0
        case UINT(WM_MOUSEMOVE):
            if captured { onMouse?(.drag(cursorPoint())) }
            return 0
        case UINT(WM_LBUTTONUP):
            if captured {
                captured = false
                _ = ReleaseCapture()
                onMouse?(.up(cursorPoint()))
            }
            return 0
        case UINT(WM_CAPTURECHANGED):
            if captured {
                captured = false
                onMouse?(.up(cursorPoint()))
            }
            return 0
        case UINT(WM_RBUTTONUP):
            onMouse?(.right(cursorPoint()))
            return 0
        default:
            return DefWindowProcW(hwnd, msg, wParam, lParam)
        }
    }

    /// İçeriği bas ve pencereyi origin'e (punto, sol-üst) taşı
    func present(_ s: Surface, at origin: CGPoint) {
        ensureBitmap(s.w, s.h)
        guard let bits, let dc else { return }
        s.px.withUnsafeBytes { src in bits.copyMemory(from: src.baseAddress!, byteCount: s.w * s.h * 4) }
        var dst = POINT(x: LONG((origin.x * uiScale).rounded()), y: LONG((origin.y * uiScale).rounded()))
        var size = SIZE(cx: LONG(s.w), cy: LONG(s.h))
        var src = POINT(x: 0, y: 0)
        var blend = BLENDFUNCTION(BlendOp: BYTE(AC_SRC_OVER), BlendFlags: 0, SourceConstantAlpha: 255, AlphaFormat: BYTE(AC_SRC_ALPHA))
        let screen = GetDC(nil)
        _ = UpdateLayeredWindow(hwnd, screen, &dst, &size, dc, &src, 0, &blend, DWORD(ULW_ALPHA))
        _ = ReleaseDC(nil, screen)
        pixelOrigin = dst
    }

    /// Yalnızca taşı (içerik aynı)
    func move(to origin: CGPoint) {
        let x = LONG((origin.x * uiScale).rounded()), y = LONG((origin.y * uiScale).rounded())
        guard x != pixelOrigin.x || y != pixelOrigin.y else { return }
        _ = SetWindowPos(hwnd, nil, x, y, 0, 0, UINT(SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE))
        pixelOrigin = POINT(x: x, y: y)
    }

    func show() {
        guard !shown else { return }
        shown = true
        _ = ShowWindow(hwnd, SW_SHOWNOACTIVATE)
        raise()
    }

    func hide() {
        guard shown else { return }
        shown = false
        _ = ShowWindow(hwnd, SW_HIDE)
    }

    /// En öne (her zaman üstte olanların da önüne)
    func raise() {
        _ = SetWindowPos(hwnd, topmostHWND, 0, 0, 0, 0, UINT(SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE))
    }

    private func ensureBitmap(_ w: Int, _ h: Int) {
        if w == bw, h == bh, bits != nil { return }
        if dc == nil { dc = CreateCompatibleDC(nil) }
        guard let dc else { return }
        var bmi = dibInfo(w, h)
        var b: UnsafeMutableRawPointer?
        guard let nb = CreateDIBSection(dc, &bmi, UINT(DIB_RGB_COLORS), &b, nil, 0) else { return }
        let old = SelectObject(dc, UnsafeMutableRawPointer(nb))
        if stockBitmap == nil { stockBitmap = old }
        if let prev = bitmap { _ = DeleteObject(UnsafeMutableRawPointer(prev)) }
        bitmap = nb
        bits = b
        bw = w; bh = h
    }
}
