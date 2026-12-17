import Foundation
import WinSDK

/// "Windows açılınca başlat": HKCU\Software\Microsoft\Windows\CurrentVersion\Run altında bir değer
enum StartAtLogin {
    private static let runKey = "Software\\Microsoft\\Windows\\CurrentVersion\\Run"
    private static let valueName = "petos"
    /// HKEY_CURRENT_USER ((HKEY)(ULONG_PTR)((LONG)0x80000001))
    private static let hkcu = HKEY(bitPattern: Int(Int32(bitPattern: 0x8000_0001)))

    static var exePath: String {
        var buf = [WCHAR](repeating: 0, count: 4096)
        let n = GetModuleFileNameW(nil, &buf, DWORD(buf.count))
        return String(decoding: buf[0..<Int(n)], as: UTF16.self)
    }

    static var enabled: Bool {
        withWide(runKey) { k in
            withWide(valueName) { v in
                RegGetValueW(hkcu, k, v, DWORD(RRF_RT_REG_SZ), nil, nil, nil) == 0
            }
        }
    }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        withWide(runKey) { k in
            withWide(valueName) { v in
                if on {
                    let data = Array("\"\(exePath)\"".utf16) + [0]
                    return data.withUnsafeBytes {
                        RegSetKeyValueW(hkcu, k, v, DWORD(REG_SZ), $0.baseAddress, DWORD($0.count)) == 0
                    }
                }
                return RegDeleteKeyValueW(hkcu, k, v) == 0
            }
        }
    }
}
