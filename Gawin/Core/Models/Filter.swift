import Foundation
import SwiftData

@Model
final class Filter {
    var name: String
    var criteriaJSON: String
    var isFavorite: Bool

    init(
        name: String,
        criteriaJSON: String = "{}",
        isFavorite: Bool = false
    ) {
        self.name = name
        self.criteriaJSON = criteriaJSON
        self.isFavorite = isFavorite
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
