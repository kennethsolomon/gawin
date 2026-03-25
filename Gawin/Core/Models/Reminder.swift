import Foundation
import SwiftData

@Model
final class Reminder {
    var date: Date
    var type: ReminderType

    @Relationship(inverse: \GawinTask.reminders)
    var task: GawinTask?

    init(date: Date, type: ReminderType = .atTime) {
        self.date = date
        self.type = type
    }
}
