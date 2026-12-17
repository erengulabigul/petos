import AppKit
import Carbon

/// Genel kısayol seçenekleri
enum Shortcut: String, CaseIterable, Identifiable {
    case off
    case ctrlOptT, ctrlOptB, cmdOptT, ctrlShiftT
    case ctrlOptH, ctrlOptK, ctrlShiftH

    var id: String { rawValue }

    static let throwOptions: [Shortcut] = [.ctrlOptT, .ctrlOptB, .cmdOptT, .ctrlShiftT, .off]
    static let hideOptions: [Shortcut] = [.ctrlOptH, .ctrlOptK, .ctrlShiftH, .off]

    var label: String {
        switch self {
        case .off: return "Kapalı"
        case .ctrlOptT: return "⌃⌥T"
        case .ctrlOptB: return "⌃⌥B"
        case .cmdOptT: return "⌥⌘T"
        case .ctrlShiftT: return "⌃⇧T"
        case .ctrlOptH: return "⌃⌥H"
        case .ctrlOptK: return "⌃⌥K"
        case .ctrlShiftH: return "⌃⇧H"
        }
    }

    /// Carbon tuş kodu
    var keyCode: UInt32? {
        switch self {
        case .off: return nil
        case .ctrlOptT, .cmdOptT, .ctrlShiftT: return UInt32(kVK_ANSI_T)
        case .ctrlOptB: return UInt32(kVK_ANSI_B)
        case .ctrlOptH, .ctrlShiftH: return UInt32(kVK_ANSI_H)
        case .ctrlOptK: return UInt32(kVK_ANSI_K)
        }
    }

    /// Carbon değiştirici tuşlar
    var carbonModifiers: UInt32 {
        switch self {
        case .off: return 0
        case .ctrlOptT, .ctrlOptB, .ctrlOptH, .ctrlOptK: return UInt32(controlKey | optionKey)
        case .cmdOptT: return UInt32(cmdKey | optionKey)
        case .ctrlShiftT, .ctrlShiftH: return UInt32(controlKey | shiftKey)
        }
    }

    /// Menüde göstermek için
    var keyEquivalent: String {
        switch self {
        case .off: return ""
        case .ctrlOptT, .cmdOptT, .ctrlShiftT: return "t"
        case .ctrlOptB: return "b"
        case .ctrlOptH, .ctrlShiftH: return "h"
        case .ctrlOptK: return "k"
        }
    }

    var menuModifiers: NSEvent.ModifierFlags {
        switch self {
        case .off: return []
        case .ctrlOptT, .ctrlOptB, .ctrlOptH, .ctrlOptK: return [.control, .option]
        case .cmdOptT: return [.command, .option]
        case .ctrlShiftT, .ctrlShiftH: return [.control, .shift]
        }
    }
}

/// Kullanıcı ayarları (UserDefaults'ta saklanır). Değişince onChange çağrılır.
final class Prefs: ObservableObject {
    static let defaultName = Dog.defaultName

    private let d: UserDefaults
    var onChange: (() -> Void)?

    @Published var name: String { didSet { d.set(name, forKey: "dogName"); changed() } }
    @Published var soundEnabled: Bool { didSet { d.set(soundEnabled, forKey: "soundEnabled"); changed() } }
    @Published var volume: Double { didSet { d.set(volume, forKey: "soundVolume"); changed() } }
    @Published var muteDuringCalls: Bool { didSet { d.set(muteDuringCalls, forKey: "muteDuringCalls"); changed() } }
    @Published var breakReminders: Bool { didSet { d.set(breakReminders, forKey: "breakReminders"); changed() } }
    @Published var breakMinutes: Int { didSet { d.set(breakMinutes, forKey: "breakMinutes"); changed() } }
    @Published var bedtime: Int { didSet { d.set(bedtime, forKey: "bedtimeHour"); changed() } }
    @Published var wake: Int { didSet { d.set(wake, forKey: "wakeHour"); changed() } }
    @Published var throwShortcut: Shortcut { didSet { d.set(throwShortcut.rawValue, forKey: "throwShortcut"); changed() } }
    @Published var hideShortcut: Shortcut { didSet { d.set(hideShortcut.rawValue, forKey: "hideShortcut"); changed() } }
    @Published var hideInFullScreen: Bool { didSet { d.set(hideInFullScreen, forKey: "hideInFullScreen"); changed() } }
    @Published var hideFromCapture: Bool { didSet { d.set(hideFromCapture, forKey: "hideFromCapture"); changed() } }
    /// Mevsim süsleri: takvime göre, belirli bir mevsim ya da kapalı
    @Published var holidayMode: HolidayMode { didSet { d.set(holidayMode.rawValue, forKey: "holidayMode"); changed() } }
    /// Dolap: boyun aksesuarı, rengi, gözlük
    @Published var neckItem: NeckItem { didSet { d.set(neckItem.rawValue, forKey: "neckItem"); changed() } }
    @Published var wearColor: WearColor { didSet { d.set(wearColor.rawValue, forKey: "wearColor"); changed() } }
    @Published var eyewear: Eyewear { didSet { d.set(eyewear.rawValue, forKey: "eyewear"); changed() } }
    @Published var cloth: Cloth { didSet { d.set(cloth.rawValue, forKey: "cloth"); changed() } }
    @Published var clothColor: WearColor { didSet { d.set(clothColor.rawValue, forKey: "clothColor"); changed() } }
    /// Yatak ve kap: renk, minder deseni, ad yazsın mı, kabın resmi
    @Published var bedColor: WearColor { didSet { d.set(bedColor.rawValue, forKey: "bedColor"); changed() } }
    @Published var bedPattern: CushionPattern { didSet { d.set(bedPattern.rawValue, forKey: "bedPattern"); changed() } }
    @Published var bedName: Bool { didSet { d.set(bedName, forKey: "bedName"); changed() } }
    @Published var bowlColor: WearColor { didSet { d.set(bowlColor.rawValue, forKey: "bowlColor"); changed() } }
    @Published var bowlMark: BowlMark { didSet { d.set(bowlMark.rawValue, forKey: "bowlMark"); changed() } }
    /// Doğum günü (varsayılan: ilk kurulduğu gün)
    @Published var birthday: Date { didSet { d.set(birthday.timeIntervalSince1970, forKey: "birthday"); changed() } }
    /// Yılbaşında masaüstüne kar yağsın
    @Published var snow: Bool { didSet { d.set(snow, forKey: "snow"); changed() } }
    /// Başka bir uygulama müzik çalınca dans etsin
    @Published var danceToMusic: Bool { didSet { d.set(danceToMusic, forKey: "danceToMusic"); changed() } }
    /// Gerçek hava durumu: açık mı, hangi şehir (ad ve koordinat), havaya göre giyinsin mi, masaüstüne yağsın mı
    @Published var weatherOn: Bool { didSet { d.set(weatherOn, forKey: "weatherOn"); changed() } }
    @Published var weatherPlace: String { didSet { d.set(weatherPlace, forKey: "weatherPlace"); changed() } }
    @Published var weatherLat: Double { didSet { d.set(weatherLat, forKey: "weatherLat"); changed() } }
    @Published var weatherLon: Double { didSet { d.set(weatherLon, forKey: "weatherLon"); changed() } }
    @Published var weatherDress: Bool { didSet { d.set(weatherDress, forKey: "weatherDress"); changed() } }
    @Published var weatherFx: Bool { didSet { d.set(weatherFx, forKey: "weatherFx"); changed() } }
    /// Reçel (kedi) ekranda olsun mu
    @Published var catOn: Bool { didSet { d.set(catOn, forKey: "catOn"); changed() } }
    /// Reçel'in çıngıraklı tasması (nil = tasmasız)
    @Published var catCollar: WearColor? { didSet { d.set(catCollar?.rawValue ?? "", forKey: "catCollar"); changed() } }
    /// Günde iki kez GitHub'da yeni sürüm var mı diye bakar
    @Published var autoUpdate: Bool { didSet { d.set(autoUpdate, forKey: "autoUpdate"); changed() } }

    /// Kaydedilemeyen kısayollar (başka uygulama kullanıyor) — kaydedilmez
    @Published var shortcutProblem: String?

    init(defaults: UserDefaults = .standard) {
        d = defaults
        func get<T>(_ key: String, _ fallback: T) -> T { defaults.object(forKey: key) as? T ?? fallback }
        name = get("dogName", Prefs.defaultName)
        soundEnabled = get("soundEnabled", true)
        volume = get("soundVolume", 0.6)
        muteDuringCalls = get("muteDuringCalls", true)
        breakReminders = get("breakReminders", true)
        breakMinutes = get("breakMinutes", 50)
        bedtime = get("bedtimeHour", 23)
        wake = get("wakeHour", 7)
        throwShortcut = Shortcut(rawValue: get("throwShortcut", "")) ?? .ctrlOptT
        hideShortcut = Shortcut(rawValue: get("hideShortcut", "")) ?? .ctrlOptH
        hideInFullScreen = get("hideInFullScreen", true)
        hideFromCapture = get("hideFromCapture", false)
        autoUpdate = get("autoUpdate", true)
        holidayMode = HolidayMode(rawValue: get("holidayMode", "")) ?? .auto
        neckItem = NeckItem(rawValue: get("neckItem", "")) ?? .none
        wearColor = WearColor(rawValue: get("wearColor", "")) ?? .red
        eyewear = Eyewear(rawValue: get("eyewear", "")) ?? .none
        cloth = Cloth(rawValue: get("cloth", "")) ?? .none
        clothColor = WearColor(rawValue: get("clothColor", "")) ?? .blue
        bedColor = WearColor(rawValue: get("bedColor", "")) ?? .blue
        bedPattern = CushionPattern(rawValue: get("bedPattern", "")) ?? .plain
        bedName = get("bedName", true)
        bowlColor = WearColor(rawValue: get("bowlColor", "")) ?? .red
        bowlMark = BowlMark(rawValue: get("bowlMark", "")) ?? .bone
        // ilk açılış günü kaydedilir: doğum günü varsayılan olarak o gün
        if defaults.object(forKey: "firstLaunch") == nil { defaults.set(Date().timeIntervalSince1970, forKey: "firstLaunch") }
        let first = defaults.double(forKey: "firstLaunch")
        birthday = Date(timeIntervalSince1970: get("birthday", first))
        snow = get("snow", true)
        danceToMusic = get("danceToMusic", true)
        weatherOn = get("weatherOn", false)
        weatherPlace = Place.shortened(get("weatherPlace", ""))
        weatherLat = get("weatherLat", 0.0)
        weatherLon = get("weatherLon", 0.0)
        weatherDress = get("weatherDress", true)
        weatherFx = get("weatherFx", true)
        catOn = get("catOn", true)
        catCollar = WearColor(rawValue: get("catCollar", "pink"))
    }

    /// Şehir seçildi mi
    var hasWeatherPlace: Bool { !weatherPlace.isEmpty }

    /// Boş bırakılırsa varsayılan ad
    var dogName: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? Prefs.defaultName : String(t.prefix(16))
    }

    var dayClock: DayClock { DayClock(bedtime: bedtime, wake: wake) }

    var bedStyle: BedStyle { BedStyle(color: bedColor, pattern: bedPattern, name: bedName ? dogName : nil) }
    var bowlStyle: BowlStyle { BowlStyle(color: bowlColor, mark: bowlMark) }

    private func changed() { onChange?() }
}

/// Mevsim süsleri ayarı. "on" eski sürümlerdeki "yılbaşı hep açık" seçeneği (kayıtlı değer bozulmasın diye adı aynı).
enum HolidayMode: String, CaseIterable, Identifiable {
    case auto, on, halloween, spring, summer, off
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Takvime göre"
        case .on: return "Hep yılbaşı"
        case .halloween: return "Hep Cadılar Bayramı"
        case .spring: return "Hep bahar"
        case .summer: return "Hep yaz"
        case .off: return "Kapalı"
        }
    }
    func season(on date: Date = Date()) -> Season? {
        switch self {
        case .auto: return Season.current(date)
        case .on: return .winter
        case .halloween: return .halloween
        case .spring: return .spring
        case .summer: return .summer
        case .off: return nil
        }
    }
}
