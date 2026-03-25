import Foundation
import SwiftData

@Model
final class Filter {
    var name: String
    var criteriaJSON: String
    var isFavorite: Bool
    var isLocked: Bool?
    var sortOrder: Int?

    init(
        name: String,
        criteriaJSON: String = "{}",
        isFavorite: Bool = false,
        isLocked: Bool = false,
        sortOrder: Int = 0
    ) {
        self.name = name
        self.criteriaJSON = criteriaJSON
        self.isFavorite = isFavorite
        self.isLocked = isLocked
        self.sortOrder = sortOrder
    }
}

struct FilterCriteria: Codable {
    var priorityRawValue: Int?
    var isCompleted: Bool?
    var hasProject: Bool?
    var projectName: String?
    var labelName: String?
    var dueDateRange: DateRange?

    enum DateRange: String, Codable {
        case today
        case thisWeek
        case overdue
        case noDueDate
    }
}
