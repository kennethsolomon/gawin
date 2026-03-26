import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case inbox = "Inbox"
    case today = "Today"
    case upcoming = "Upcoming"
    case browse = "Browse"
    case insights = "Insights"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .inbox: "tray"
        case .today: "calendar.circle"
        case .upcoming: "calendar"
        case .browse: "square.grid.2x2"
        case .insights: "chart.bar.fill"
        }
    }
}
