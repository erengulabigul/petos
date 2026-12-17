import AppKit
import SwiftUI

/// Ayarlar penceresi
final class SettingsWindowController {
    private var window: NSWindow?
    private let prefs: Prefs
    /// Hava durumu için şehir seçtir (AppDelegate)
    var chooseCity: () -> Void = {}

    init(prefs: Prefs) { self.prefs = prefs }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: prefs, chooseCity: { [weak self] in self?.chooseCity() }))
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
    var chooseCity: () -> Void = {}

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
                Toggle("Görüşmede sessizce kenara çekilsin (kamera ya da mikrofon açıkken)", isOn: $prefs.muteDuringCalls)
                Text("Havlamaz, bildirime ve müziğe tepki vermez, mola hatırlatmaz. Görüşme bitince kalkar. Kamera ve mikrofon dinlenmez; yalnızca açık olup olmadıklarına bakılır.")
                    .font(.footnote).foregroundStyle(.secondary)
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
            Section("Dolap") {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading) {
                        Picker("Üstünde", selection: $prefs.cloth) {
                            ForEach(Cloth.allCases) { Text($0.label).tag($0) }
                        }
                        Picker("Kıyafet rengi", selection: $prefs.clothColor) {
                            ForEach(WearColor.allCases) { Text("\($0.swatch) \($0.label)").tag($0) }
                        }
                        .disabled(!prefs.cloth.colorable)
                        Picker("Boynunda", selection: $prefs.neckItem) {
                            ForEach(NeckItem.allCases) { Text($0.label).tag($0) }
                        }
                        Picker("Rengi", selection: $prefs.wearColor) {
                            ForEach(WearColor.allCases) { Text("\($0.swatch) \($0.label)").tag($0) }
                        }
                        .disabled(prefs.neckItem == .none)
                        Picker("Gözlük", selection: $prefs.eyewear) {
                            ForEach(Eyewear.allCases) { Text($0.label).tag($0) }
                        }
                    }
                    let img = Sprites.image(.stand(0), look: Look(neck: prefs.neckItem, color: prefs.wearColor, eyes: prefs.eyewear,
                                                                   cloth: prefs.cloth, clothColor: prefs.clothColor))
                    Image(nsImage: img)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: img.size.width * 1.2, height: img.size.height * 1.2)
                }
            }
            Section("Yatak ve kap") {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading) {
                        Picker("Yatağın rengi", selection: $prefs.bedColor) {
                            ForEach(WearColor.allCases) { Text("\($0.swatch) \($0.label)").tag($0) }
                        }
                        Picker("Minder", selection: $prefs.bedPattern) {
                            ForEach(CushionPattern.allCases) { Text($0.label).tag($0) }
                        }
                        Toggle("Adı yatağında yazsın", isOn: $prefs.bedName)
                        Picker("Kabın rengi", selection: $prefs.bowlColor) {
                            ForEach(WearColor.allCases) { Text("\($0.swatch) \($0.label)").tag($0) }
                        }
                        Picker("Kabın resmi", selection: $prefs.bowlMark) {
                            ForEach(BowlMark.allCases) { Text($0.label).tag($0) }
                        }
                    }
                    VStack(spacing: 8) {
                        let beds = BedArt.images(prefs.bedStyle)
                        ZStack {
                            Image(nsImage: beds.back).interpolation(.none).resizable()
                            Image(nsImage: beds.front).interpolation(.none).resizable()
                        }
                        .frame(width: BedArt.size.width * 1.1, height: BedArt.size.height * 1.1)
                        let bowl = BowlArt.image(3, style: prefs.bowlStyle)
                        Image(nsImage: bowl).interpolation(.none).resizable()
                            .frame(width: bowl.size.width * 1.4, height: bowl.size.height * 1.4)
                    }
                }
            }
            Section("Eğlence") {
                Toggle("\(Cat.name) (İran kedisi) de ekranda olsun", isOn: $prefs.catOn)
                Toggle("Müzik çalınca dans etsin", isOn: $prefs.danceToMusic)
                Picker("Mevsim süsleri", selection: $prefs.holidayMode) {
                    ForEach(HolidayMode.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Yılbaşında masaüstüne kar yağsın", isOn: $prefs.snow)
                    .disabled(prefs.holidayMode == .off)
                Text("Yılbaşı (15 Aralık – 6 Ocak): Noel şapkası, çam ağacı, kar. Cadılar Bayramı (20 Ekim – 1 Kasım): cadı şapkası, kabak. Bahar (21 Mart – 31 Mayıs): çiçekler. Yaz (Haziran – Ağustos): güneş gözlüğü.")
                    .font(.footnote).foregroundStyle(.secondary)
                DatePicker("Doğum günü", selection: $prefs.birthday, in: ...Date(), displayedComponents: .date)
                Text("Doğum gününde \(prefs.dogName) parti şapkası takar, yatağının yanında pasta olur, konfeti yağar ve özel dansını yapar.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Hava durumu") {
                HStack {
                    Text(prefs.hasWeatherPlace ? "Şehir: \(prefs.weatherPlace)" : "Şehir seçilmedi")
                    Spacer()
                    Button(prefs.hasWeatherPlace ? "Değiştir…" : "Şehir seç…") { chooseCity() }
                }
                Toggle("Gerçek havayı takip et", isOn: $prefs.weatherOn)
                    .disabled(!prefs.hasWeatherPlace)
                Toggle("Havaya göre giyinsin (yağmurda yağmurluk, soğukta kazak)", isOn: $prefs.weatherDress)
                    .disabled(!prefs.weatherOn)
                Toggle("Yağmur ve kar masaüstüne de yağsın", isOn: $prefs.weatherFx)
                    .disabled(!prefs.weatherOn)
                Text("Açıkken yarım saatte bir şehrin koordinatları Open-Meteo'ya gönderilip hava sorulur. Başka bir bilgi gönderilmez.")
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
        .frame(width: 480, height: 680)   // küçük ekranlara da sığsın; içerik kaydırılabilir
    }
}
