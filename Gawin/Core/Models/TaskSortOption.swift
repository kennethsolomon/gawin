import Foundation

enum TaskSortOption: String, CaseIterable {
    case manual    = "manual"
    case priority  = "priority"
    case dueDate   = "dueDate"
    case title     = "title"
    case createdAt = "createdAt"
    case label     = "label"

    var displayName: String {
        switch self {
        case .manual:    return "Manual"
        case .priority:  return "Priority"
        case .dueDate:   return "Due Date"
        case .title:     return "Title"
        case .createdAt: return "Date Added"
        case .label:     return "Label"
        }
    }

    var icon: String {
        switch self {
        case .manual:    return "arrow.up.arrow.down"
        case .priority:  return "flag"
        case .dueDate:   return "calendar"
        case .title:     return "textformat.abc"
        case .createdAt: return "clock"
        case .label:     return "tag"
        }
    }

    var comparator: (GawinTask, GawinTask) -> Bool {
        switch self {
        case .manual:
            return { $0.sortOrder < $1.sortOrder }
        case .priority:
            return { $0.priority.rawValue > $1.priority.rawValue }
        case .dueDate:
            return {
                switch ($0.dueDate, $1.dueDate) {
                case (let a?, let b?): return a < b
                case (_?, nil):        return true
                case (nil, _?):        return false
                case (nil, nil):       return false
                }
            }
        case .title:
            return { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .createdAt:
            return { $0.createdAt > $1.createdAt }
        case .label:
            return {
                let a = $0.labels.min(by: { $0.name < $1.name })?.name ?? "\u{FFFF}"
                let b = $1.labels.min(by: { $0.name < $1.name })?.name ?? "\u{FFFF}"
                return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        }
    }
}
