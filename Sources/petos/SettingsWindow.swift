import AppKit
import SwiftUI

/// Ayarlar penceresi
final class SettingsWindowController {
    private var window: NSWindow?
    private let prefs: Prefs

    init(prefs: Prefs) { self.prefs = prefs }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: prefs))
            let w = NSWindow(contentViewController: host)
            w.title = "petos Ayarları"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var prefs: Prefs

    private static let bedtimes = [20, 21, 22, 23, 0, 1, 2]
    private static let wakes = [5, 6, 7, 8, 9, 10, 11]

    private func hour(_ h: Int) -> String { String(format: "%02d:00", h) }

    var body: some View {
        Form {
            Section("Köpek") {
                TextField("Adı", text: $prefs.name, prompt: Text(Prefs.defaultName))
            }
            Section("Ses") {
                Toggle("Ses açık", isOn: $prefs.soundEnabled)
                Slider(value: $prefs.volume, in: 0...1) { Text("Ses seviyesi") }
                    .disabled(!prefs.soundEnabled)
                Toggle("Görüşmedeyken sessiz ol (mikrofon kullanılırken)", isOn: $prefs.muteDuringCalls)
            }
            Section("Gün düzeni") {
                Picker("Yatma saati", selection: $prefs.bedtime) {
                    ForEach(Self.bedtimes, id: \.self) { Text(hour($0)).tag($0) }
                }
                Picker("Kalkma saati", selection: $prefs.wake) {
                    ForEach(Self.wakes, id: \.self) { Text(hour($0)).tag($0) }
                }
            }
            Section("Mola hatırlatıcısı") {
                Toggle("Uzun süre ara vermezsem hatırlat", isOn: $prefs.breakReminders)
                Stepper("\(prefs.breakMinutes) dakika çalışınca", value: $prefs.breakMinutes, in: 15...120, step: 5)
                    .disabled(!prefs.breakReminders)
            }
            Section("Kısayollar") {
                Picker("Top at", selection: $prefs.throwShortcut) {
                    ForEach(Shortcut.throwOptions) { Text($0.label).tag($0) }
                }
                Picker("Gizle / göster", selection: $prefs.hideShortcut) {
                    ForEach(Shortcut.hideOptions) { Text($0.label).tag($0) }
                }
                if let problem = prefs.shortcutProblem {
                    Text(problem).foregroundStyle(.red).font(.callout)
                }
            }
            Section("Görünürlük") {
                Toggle("Tam ekran uygulamalarda görünmesin", isOn: $prefs.hideInFullScreen)
                Toggle("Ekran paylaşımı ve kayıtlarında görünmesin", isOn: $prefs.hideFromCapture)
                Text("Paylaşım gizlemesi bazı uygulamalarda çalışmayabilir. Ekran görüntüsü alırken bu seçenek açıksa \(prefs.dogName) görüntüye çıkmaz.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("⌘ tuşunu basılı tutarken \(Turkish.genitive(prefs.dogName)) altındaki pencereye tıklayabilirsin.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Eğlence") {
                Toggle("Müzik çalınca dans etsin", isOn: $prefs.danceToMusic)
                Picker("Yılbaşı süsleri", selection: $prefs.holidayMode) {
                    ForEach(HolidayMode.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Masaüstüne kar yağsın", isOn: $prefs.snow)
                    .disabled(prefs.holidayMode == .off)
                Text("Yılbaşında \(prefs.dogName) Noel şapkası takar, yatağın yanında bir çam ağacı durur. Kar, pencerelerin arkasında, masaüstünde yağar.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Güncelleme") {
                Toggle("Yeni sürümleri denetle", isOn: $prefs.autoUpdate)
                Text("Açıkken günde iki kez GitHub'a yeni sürüm olup olmadığı sorulur. Başka bir bilgi gönderilmez.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("petos \(SystemWatch.version)").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 640)   // küçük ekranlara da sığsın; içerik kaydırılabilir
    }
}
