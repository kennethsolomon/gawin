import Foundation

enum HabitFrequency: String, Codable, CaseIterable {
    case daily
    case weekly
    case monthly

    var label: String {
        switch self {
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }
}
