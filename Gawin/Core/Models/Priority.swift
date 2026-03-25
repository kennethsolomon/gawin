import Foundation

enum Priority: Int, Codable, CaseIterable, Comparable, Identifiable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3
    case urgent = 4

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .urgent: "Urgent"
        }
    }

    var iconName: String {
        switch self {
        case .none: "flag"
        case .low: "flag.fill"
        case .medium: "flag.fill"
        case .high: "flag.fill"
        case .urgent: "flag.fill"
        }
    }

    static func < (lhs: Priority, rhs: Priority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
