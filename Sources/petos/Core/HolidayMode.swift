import Foundation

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
