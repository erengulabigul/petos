import Foundation
import WinSDK

// Yazılar GDI ile beyaz zemine siyah çizilir; koyuluk örtme (alfa) olarak kullanılır. Her yazı bir kez çizilip saklanır.

private var textCache: [String: TextMask] = [:]

func textMask(_ s: String, size: CGFloat, bold: Bool, maxWidth: CGFloat?) -> TextMask {
    let key = "\(size)|\(bold)|\(maxWidth.map { "\($0)" } ?? "-")|\(uiScale)|\(s)"
    if let m = textCache[key] { return m }
    if textCache.count > 300 { textCache.removeAll() }
    let m = renderText(s, size: size, bold: bold, maxWidth: maxWidth)
    textCache[key] = m
    return m
}

private func renderText(_ s: String, size: CGFloat, bold: Bool, maxWidth: CGFloat?) -> TextMask {
    let scale = uiScale
    guard !s.isEmpty, let dc = CreateCompatibleDC(nil) else { return .empty }
    defer { _ = DeleteDC(dc) }
    let height = -Int32((size * scale).rounded())
    let font = withWide("Segoe UI") { face in
        CreateFontW(height, 0, 0, 0, bold ? FW_BOLD : FW_NORMAL, 0, 0, 0, DWORD(DEFAULT_CHARSET),
                    DWORD(OUT_DEFAULT_PRECIS), DWORD(CLIP_DEFAULT_PRECIS), DWORD(ANTIALIASED_QUALITY), DWORD(DEFAULT_PITCH), face)
    }
    guard let font else { return .empty }
    defer { _ = DeleteObject(UnsafeMutableRawPointer(font)) }
    let oldFont = SelectObject(dc, UnsafeMutableRawPointer(font))
    defer { _ = SelectObject(dc, oldFont) }

    let text = Array(s.utf16)
    let format = UINT(DT_NOPREFIX) | (maxWidth != nil ? UINT(DT_WORDBREAK) : UINT(DT_SINGLELINE))
    let limit = maxWidth.map { LONG(($0 * scale).rounded()) } ?? 4000
    var rc = RECT(left: 0, top: 0, right: limit, bottom: 0)
    text.withUnsafeBufferPointer { _ = DrawTextW(dc, $0.baseAddress, Int32($0.count), &rc, format | UINT(DT_CALCRECT)) }
    let w = min(Int(rc.right - rc.left), Int(limit)) + 2, h = Int(rc.bottom - rc.top)
    guard w > 2, h > 0 else { return .empty }

    var bmi = dibInfo(w, h)
    var bits: UnsafeMutableRawPointer?
    guard let bmp = CreateDIBSection(dc, &bmi, UINT(DIB_RGB_COLORS), &bits, nil, 0), let bits else { return .empty }
    defer { _ = DeleteObject(UnsafeMutableRawPointer(bmp)) }
    let oldBmp = SelectObject(dc, UnsafeMutableRawPointer(bmp))
    defer { _ = SelectObject(dc, oldBmp) }
    bits.initializeMemory(as: UInt8.self, repeating: 0xFF, count: w * h * 4)
    _ = SetTextColor(dc, 0)
    _ = SetBkMode(dc, TRANSPARENT)
    var box = RECT(left: 1, top: 0, right: LONG(w), bottom: LONG(h))
    text.withUnsafeBufferPointer { _ = DrawTextW(dc, $0.baseAddress, Int32($0.count), &box, format) }
    _ = GdiFlush()

    let p = bits.assumingMemoryBound(to: UInt32.self)
    var a = [UInt8](repeating: 0, count: w * h)
    for i in 0..<(w * h) {
        let g = (p[i] >> 8) & 0xFF
        a[i] = UInt8(255 - g)
    }
    return TextMask(w: w, h: h, a: a, scale: scale)
}
