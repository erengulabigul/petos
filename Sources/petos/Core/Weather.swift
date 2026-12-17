import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Gerçek hava durumu: kullanıcının seçtiği şehrin havası Open-Meteo'dan (anahtar gerektirmez) yarım saatte bir alınır.
// Yağmurda yağmurluk, karda / soğukta kazak giyer; sıcakta dili dışarıda soluyor; gök gürleyince yatağına kaçar.
// Gönderilen tek bilgi şehrin adı (ararken) ve koordinatları (hava sorulurken).

/// Gökyüzü
enum Sky: String, Equatable {
    case clear, cloudy, fog, drizzle, rain, snow, storm

    /// WMO hava kodundan
    init(code: Int) {
        switch code {
        case 0, 1: self = .clear
        case 2, 3: self = .cloudy
        case 45, 48: self = .fog
        case 51...57: self = .drizzle
        case 61...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...99: self = .storm
        default: self = .cloudy
        }
    }

    /// Islanır mı (yağmurluk giyer)
    var wet: Bool { self == .drizzle || self == .rain || self == .storm }

    func emoji(day: Bool = true) -> String {
        switch self {
        case .clear: return day ? "☀️" : "🌙"
        case .cloudy: return "☁️"
        case .fog: return "🌫"
        case .drizzle: return "🌦"
        case .rain: return "🌧"
        case .snow: return "❄️"
        case .storm: return "⛈"
        }
    }

    var label: String {
        switch self {
        case .clear: return "Açık"
        case .cloudy: return "Bulutlu"
        case .fog: return "Sisli"
        case .drizzle: return "Çiseliyor"
        case .rain: return "Yağmurlu"
        case .snow: return "Karlı"
        case .storm: return "Fırtınalı"
        }
    }
}

/// Şu anki hava
struct WeatherNow: Equatable {
    var sky: Sky
    /// °C
    var temp: Double
    /// km/sa
    var wind: Double = 0
    var isDay = true

    static let hotFrom = 28.0, coldTo = 4.0
    var hot: Bool { temp >= WeatherNow.hotFrom && !sky.wet }
    var cold: Bool { temp <= WeatherNow.coldTo }

    var summary: String { "\(sky.emoji(day: isDay)) \(sky.label), \(Int(temp.rounded()))°C" }

    /// Open-Meteo "current" yanıtı
    static func parse(_ data: Data) -> WeatherNow? {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let wind_speed_10m: Double?
                let is_day: Int?
            }
            let current: Current
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return WeatherNow(sky: Sky(code: r.current.weather_code), temp: r.current.temperature_2m,
                          wind: r.current.wind_speed_10m ?? 0, isDay: (r.current.is_day ?? 1) != 0)
    }
}

/// Aranan yer
struct Place: Equatable {
    var name: String
    var detail: String
    var lat: Double
    var lon: Double
    var title: String { detail.isEmpty ? name : "\(name), \(detail)" }

    /// Ülkenin kısa Türkçe adı: "Türkiye Cumhuriyeti" değil "Türkiye"
    static func countryName(code: String?, fallback: String?) -> String? {
        if let code, let n = Locale(identifier: "tr_TR").localizedString(forRegionCode: code), !n.isEmpty { return n }
        return fallback
    }

    /// Eski sürümün kaydettiği uzun ülke adını kısalt
    static func shortened(_ title: String) -> String {
        title.hasSuffix(", Türkiye Cumhuriyeti") ? String(title.dropLast(" Cumhuriyeti".count)) : title
    }

    static func parse(_ data: Data) -> [Place] {
        struct Response: Decodable {
            struct Result: Decodable {
                let name: String
                let latitude: Double
                let longitude: Double
                let country: String?
                let country_code: String?
                let admin1: String?
            }
            let results: [Result]?
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return [] }
        return (r.results ?? []).map { x in
            let parts = [x.admin1, countryName(code: x.country_code, fallback: x.country)]
                .compactMap { $0 }.filter { !$0.isEmpty && $0 != x.name }
            return Place(name: x.name, detail: parts.joined(separator: ", "), lat: x.latitude, lon: x.longitude)
        }
    }
}

enum WeatherAPI {
    static func searchURL(_ query: String) -> URL? {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: query), URLQueryItem(name: "count", value: "6"),
                        URLQueryItem(name: "language", value: "tr"), URLQueryItem(name: "format", value: "json")]
        return c.url
    }

    static func forecastURL(lat: Double, lon: Double) -> URL? {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [URLQueryItem(name: "latitude", value: String(format: "%.3f", lat)),
                        URLQueryItem(name: "longitude", value: String(format: "%.3f", lon)),
                        URLQueryItem(name: "current", value: "temperature_2m,weather_code,wind_speed_10m,is_day"),
                        URLQueryItem(name: "timezone", value: "auto")]
        return c.url
    }
}

/// Havayı yarım saatte bir yeniler (başarısız olursa 5 dakika sonra yeniden dener)
final class WeatherService {
    static let interval = 30.0 * 60, retry = 5.0 * 60
    private(set) var current: WeatherNow?
    private var lastAttempt: Date?
    private var lastSuccess: Date?
    private var loading = false
    /// Hava değişti (ana iş parçacığında)
    var onUpdate: ((_ old: WeatherNow?, _ new: WeatherNow?) -> Void)?

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "petos"]
        return URLSession(configuration: c)
    }()

    /// Gerekiyorsa yenile
    func refresh(lat: Double, lon: Double, force: Bool = false, now: Date = Date()) {
        guard !loading else { return }
        if !force, let a = lastAttempt {
            let wait = lastSuccess == a ? WeatherService.interval : WeatherService.retry
            if now.timeIntervalSince(a) < wait { return }
        }
        guard let url = WeatherAPI.forecastURL(lat: lat, lon: lon) else { return }
        loading = true
        lastAttempt = now
        session.dataTask(with: url) { [weak self] data, _, _ in
            let w = data.flatMap(WeatherNow.parse)
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading = false
                guard let w else { return }
                self.lastSuccess = self.lastAttempt
                let old = self.current
                self.current = w
                self.onUpdate?(old, w)
            }
        }.resume()
    }

    /// Elle ayarla (geliştirme tetikleyicileri ve testler)
    func set(_ w: WeatherNow?) {
        let old = current
        current = w
        onUpdate?(old, w)
    }

    /// Hava durumu kapatıldı
    func clear() {
        let old = current
        current = nil
        lastAttempt = nil
        lastSuccess = nil
        if old != nil { onUpdate?(old, nil) }
    }

    /// Şehir ara (sonuç ana iş parçacığında; nil = bağlantı hatası)
    func search(_ query: String, completion: @escaping ([Place]?) -> Void) {
        guard let url = WeatherAPI.searchURL(query) else { completion([]); return }
        session.dataTask(with: url) { data, _, error in
            let places = data.map(Place.parse)
            DispatchQueue.main.async { completion(error != nil && places == nil ? nil : places ?? []) }
        }.resume()
    }
}

// MARK: - Karamel'in hava tepkileri

extension Dog {
    /// Hava değişti. dressed: havaya göre giydirildi mi; announce: ilk kez açıldı / şehir değişti (durumu söyler)
    func weatherChanged(from old: WeatherNow?, to new: WeatherNow?, dressed: Bool, announce: Bool = false) {
        weather = new
        guard let w = new, !quiet, canRemark else { return }
        var line: String?
        if w.sky == .storm, old?.sky != .storm {
            line = "Gök gürlüyor! 😨"
            onBark?(.whine)
            if bedRect?() != nil, goal == nil, !isBusy { setGoal(.bed) }
        } else if w.sky.wet, old?.sky.wet != true {
            line = dressed ? "Yağmur yağıyor! ☔ İyi ki yağmurluğum var" : "Yağmur yağıyor! ☔"
        } else if w.sky == .snow, old?.sky != .snow {
            line = "Kar yağıyor! ❄️ Hadi oynayalım!"
            onBark?(.double)
        } else if let o = old, o.sky.wet || o.sky == .snow, !w.sky.wet, w.sky != .snow {
            line = o.sky == .snow ? "Kar durdu ⛄" : "Yağmur dindi! 🌈"
        } else if w.hot, old?.hot != true {
            line = "Çok sıcak… 🥵"
        } else if w.cold, old?.cold != true {
            line = dressed ? "Hava soğuk, kazağım sıcacık 🧣" : "Brr, hava soğuk! 🥶"
        } else if announce {
            line = "Dışarıda hava: \(w.summary)"
        }
        if let line { say(line, for: 3) }
    }

    /// Söz söyleyebilecek durumda mı (tutulmuyor, saklanmıyor, banyoda değil)
    private var canRemark: Bool { ![.held, .hiding, .grooming, .airborne, .climbing].contains(state) }
    private var isBusy: Bool { ![.idle, .walking, .sitting, .petted, .sleeping, .lying].contains(state) }

    /// Kendi kendine: havaya göre bir şey yap (decide içinden). Bir şey yaptıysa true.
    func weatherMood() -> Bool {
        guard let w = weather, carriedToy == nil else { return false }
        switch w.sky {
        case .storm:
            guard bedRect?() != nil else { return false }
            say(["Gök gürlüyor… 😨", "Yatağıma kaçıyorum! 😨"].randomElement()!, for: 2)
            onBark?(.whine)
            setGoal(.bed)
            return true
        case .snow:
            // kar tanesi yakalamaya zıplar
            say(["Kar tanesi yakaladım! ❄️", "Hap! ❄️"].randomElement()!, for: 1.6)
            vx = 0; vy = -400
            state = .airborne
            platformID = nil
            rideFrame = nil
            return true
        case .drizzle, .rain:
            say(["Dışarısı yağmurlu, içerisi iyi 🏠", "Yağmur sesi ne güzel 🌧"].randomElement()!, for: 2.2)
            state = .sitting; timer = 4
            return true
        default:
            if w.hot {
                say(["Çok sıcak… biraz yatayım 🥵", "Su içsem mi? 🥵"].randomElement()!, for: 2)
                lieDown(cuddle: false, for: 10)
                return true
            }
            return false
        }
    }
}
