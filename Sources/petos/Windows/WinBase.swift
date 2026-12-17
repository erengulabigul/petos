import Foundation
import WinSDK

// Win32 yardımcıları: BOOL dönüşleri, geniş (UTF-16) yazılar, zaman, imleç.

/// Win32 BOOL dönüşünü Bool'a çevirir (içe aktarma Bool da WindowsBool da verebilir)
@inline(__always) func ok(_ b: Bool) -> Bool { b }
@inline(__always) func ok(_ b: WindowsBool) -> Bool { b.boolValue }

/// Yazıyı UTF-16 (sonunda 0) olarak geçici bir işaretçiyle kullan
func withWide<R>(_ s: String, _ body: (UnsafePointer<WCHAR>) -> R) -> R {
    let w = Array(s.utf16) + [0]
    return w.withUnsafeBufferPointer { body($0.baseAddress!) }
}

/// Saniye cinsinden yüksek çözünürlüklü saat
enum Clock {
    private static let freq: Double = {
        var f = LARGE_INTEGER()
        _ = QueryPerformanceFrequency(&f)
        return Double(f.QuadPart)
    }()
    static func now() -> Double {
        var c = LARGE_INTEGER()
        _ = QueryPerformanceCounter(&c)
        return Double(c.QuadPart) / freq
    }
}

/// İmlecin ekrandaki yeri (punto, sol-üst köken)
func cursorPoint() -> CGPoint {
    var p = POINT()
    _ = GetCursorPos(&p)
    return CGPoint(x: CGFloat(p.x) / uiScale, y: CGFloat(p.y) / uiScale)
}

/// Sol fare düğmesi basılı mı
func mouseButtonDown() -> Bool {
    (UInt16(bitPattern: GetAsyncKeyState(Int32(VK_LBUTTON))) & 0x8000) != 0
}

/// Uygulamanın modülü
let hInstance: HINSTANCE? = GetModuleHandleW(nil)

/// MAKEINTRESOURCE(n)
func resourceID(_ n: Int) -> UnsafePointer<WCHAR>? { UnsafePointer<WCHAR>(bitPattern: n) }

/// HWND_TOPMOST ((HWND)-1)
let topmostHWND = HWND(bitPattern: -1)

/// 32 bit, yukarıdan aşağı DIB bilgisi
func dibInfo(_ w: Int, _ h: Int) -> BITMAPINFO {
    var bmi = BITMAPINFO()
    bmi.bmiHeader.biSize = DWORD(MemoryLayout<BITMAPINFOHEADER>.size)
    bmi.bmiHeader.biWidth = LONG(w)
    bmi.bmiHeader.biHeight = -LONG(h)
    bmi.bmiHeader.biPlanes = 1
    bmi.bmiHeader.biBitCount = 32
    bmi.bmiHeader.biCompression = DWORD(BI_RGB)
    return bmi
}

/// Kısa bir uyarı kutusu
func messageBox(_ text: String, title: String = "petos") {
    withWide(text) { t in withWide(title) { c in _ = MessageBoxW(nil, t, c, UINT(MB_OK | MB_ICONINFORMATION)) } }
}
