import AppKit
import SwiftUI
import ServiceManagement

/// Mac açılınca başlatma (macOS Giriş Öğeleri). Menü ve ayarlar penceresi aynı nesneyi kullanır.
final class LoginItem: ObservableObject {
    static let shared = LoginItem()
    @Published private(set) var enabled = false
    @Published private(set) var needsApproval = false
    @Published var problem: String?

    /// Uygulama paket olarak çalışıyorsa (swift run ile değil) kullanılabilir
    var available: Bool { Bundle.main.bundleIdentifier != nil }

    init() { refresh() }

    func refresh() {
        guard available else { return }
        let st = SMAppService.mainApp.status
        enabled = st == .enabled
        needsApproval = st == .requiresApproval
    }

    func set(_ on: Bool) {
        guard available else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
        } catch {
            problem = "Değiştirilemedi: \(error.localizedDescription)"
            NSLog("petos: giriş öğesi değiştirilemedi: \(error)")
        }
        refresh()
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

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
        LoginItem.shared.refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var login = LoginItem.shared
    var chooseCity: () -> Void = {}
    @State var tab = 0

    private static let bedtimes = [20, 21, 22, 23, 0, 1, 2]
    private static let wakes = [5, 6, 7, 8, 9, 10, 11]

    private func hour(_ h: Int) -> String { String(format: "%02d:00", h) }

    private func note(_ s: String) -> some View {
        Text(s).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        TabView(selection: $tab) {
            general.tabItem { Label("Genel", systemImage: "gearshape") }.tag(0)
            dog.tabItem { Label(prefs.dogName, systemImage: "pawprint") }.tag(1)
            cat.tabItem { Label(Cat.name, systemImage: "cat") }.tag(2)
            day.tabItem { Label("Gün düzeni", systemImage: "clock") }.tag(3)
            world.tabItem { Label("Hava ve mevsim", systemImage: "cloud.sun") }.tag(4)
        }
        .padding(.top, 8)
        .frame(width: 520, height: 600)
    }

    // MARK: Genel

    private var general: some View {
        Form {
            Section("Başlangıç") {
                Toggle("Mac açılınca petos da başlasın", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                    .disabled(!login.available)
                if !login.available {
                    note("Uygulama Uygulamalar klasöründen açılınca kullanılabilir.")
                } else if login.needsApproval {
                    HStack {
                        note("macOS onay istiyor: Sistem Ayarları › Genel › Giriş Öğeleri'nde petos'u aç.")
                        Spacer()
                        Button("Sistem Ayarları…") { login.openSystemSettings() }
                    }
                }
                if let p = login.problem { Text(p).foregroundStyle(.red).font(.callout) }
            }
            Section("Ses") {
                Toggle("Ses açık", isOn: $prefs.soundEnabled)
                Slider(value: $prefs.volume, in: 0...1) { Text("Ses seviyesi") }
                    .disabled(!prefs.soundEnabled)
                Toggle("Görüşmede sessizce kenara çekilsinler (kamera ya da mikrofon açıkken)", isOn: $prefs.muteDuringCalls)
                note("Havlamaz, bildirime ve müziğe tepki vermez, mola hatırlatmaz. Görüşme bitince kalkar. Kamera ve mikrofon dinlenmez; yalnızca açık olup olmadıklarına bakılır.")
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
                Toggle("Tam ekran uygulamalarda görünmesinler", isOn: $prefs.hideInFullScreen)
                Toggle("Ekran paylaşımı ve kayıtlarında görünmesinler", isOn: $prefs.hideFromCapture)
                note("Paylaşım gizlemesi bazı uygulamalarda çalışmayabilir. Açıkken ekran görüntülerine de çıkmazlar.")
                note("⌘ tuşunu basılı tutarken altlarındaki pencereye tıklayabilirsin.")
            }
            Section("Güncelleme") {
                Toggle("Yeni sürümleri denetle", isOn: $prefs.autoUpdate)
                note("Açıkken günde iki kez GitHub'a yeni sürüm olup olmadığı sorulur. Başka bir bilgi gönderilmez.")
                note("petos \(SystemWatch.version)")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Karamel

    private var dog: some View {
        Form {
            Section("Köpek") {
                TextField("Adı", text: $prefs.name, prompt: Text(Prefs.defaultName))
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
                Toggle("Müzik çalınca dans etsin", isOn: $prefs.danceToMusic)
                DatePicker("Doğum günü", selection: $prefs.birthday, in: ...Date(), displayedComponents: .date)
                note("Doğum gününde \(prefs.dogName) parti şapkası takar, yatağının yanında pasta olur, konfeti yağar ve özel dansını yapar.")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Reçel

    private var cat: some View {
        Form {
            Section(Cat.name) {
                Toggle("\(Cat.name) (İran kedisi) de ekranda olsun", isOn: $prefs.catOn)
                note("\(Turkish.genitive(prefs.dogName)) uykucu, nazlı ev arkadaşı. Kendi minderi ve mama kabı var; tokluğu, keyfi ve tüyleri menüde \(Cat.name) bölümünde yazar.")
            }
            Section("Tasma") {
                HStack(alignment: .center, spacing: 16) {
                    Picker("Çıngıraklı tasma", selection: $prefs.catCollar) {
                        Text("Tasmasız").tag(WearColor?.none)
                        ForEach(WearColor.allCases) { Text("\($0.swatch) \($0.label)").tag(WearColor?.some($0)) }
                    }
                    .disabled(!prefs.catOn)
                    let img = CatArt.image(.sit(0))
                    Image(nsImage: img)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: img.size.width * 1.2, height: img.size.height * 1.2)
                        .id(prefs.catCollar)
                }
            }
            Section("Minder ve mama kabı") {
                HStack(spacing: 24) {
                    ZStack {
                        Image(nsImage: CatBedArt.back).interpolation(.none).resizable()
                        Image(nsImage: CatBedArt.front).interpolation(.none).resizable()
                    }
                    .frame(width: CatBedArt.size.width * 1.2, height: CatBedArt.size.height * 1.2)
                    Image(nsImage: CatBowlArt.image(3)).interpolation(.none).resizable()
                        .frame(width: CatBowlArt.size.width * 1.5, height: CatBowlArt.size.height * 1.5)
                }
                note("İkisini de sürükleyip istediğin yere koyabilirsin; kaba tıklayınca dolar. Göstermek, gizlemek ve yerine getirmek için: menü › \(Cat.name) › Bakım.")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Gün düzeni

    private var day: some View {
        Form {
            Section("Gün düzeni") {
                Picker("Yatma saati", selection: $prefs.bedtime) {
                    ForEach(Self.bedtimes, id: \.self) { Text(hour($0)).tag($0) }
                }
                Picker("Kalkma saati", selection: $prefs.wake) {
                    ForEach(Self.wakes, id: \.self) { Text(hour($0)).tag($0) }
                }
                note("Gece \(prefs.dogName) yatağına gider, \(Cat.name) da minderine kıvrılır. Sabah gerinip kalkarlar.")
            }
            Section("Mola hatırlatıcısı") {
                Toggle("Uzun süre ara vermezsem hatırlat", isOn: $prefs.breakReminders)
                Stepper("\(prefs.breakMinutes) dakika çalışınca", value: $prefs.breakMinutes, in: 15...120, step: 5)
                    .disabled(!prefs.breakReminders)
                note("\(prefs.dogName) önce kendisi gerinip esner, sonra gelip mola ister. Mola verip dönünce sevinir.")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Hava ve mevsim

    private var world: some View {
        Form {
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
                note("Açıkken yarım saatte bir şehrin koordinatları Open-Meteo'ya gönderilip hava sorulur. Başka bir bilgi gönderilmez.")
            }
            Section("Mevsim süsleri") {
                Picker("Süsler", selection: $prefs.holidayMode) {
                    ForEach(HolidayMode.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Yılbaşında masaüstüne kar yağsın", isOn: $prefs.snow)
                    .disabled(prefs.holidayMode == .off)
                note("Yılbaşı (15 Aralık – 6 Ocak): Noel şapkası, çam ağacı, kar. Cadılar Bayramı (20 Ekim – 1 Kasım): cadı şapkası, kabak. Bahar (21 Mart – 31 Mayıs): çiçekler. Yaz (Haziran – Ağustos): güneş gözlüğü.")
            }
        }
        .formStyle(.grouped)
    }
}
