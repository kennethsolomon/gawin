import Foundation
import SwiftData

@Model
final class ActivityLog {
    var action: String
    var detail: String
    var createdAt: Date

    @Relationship(inverse: \GawinTask.activityLogs)
    var task: GawinTask?

    init(action: String, detail: String = "") {
        self.action = action
        self.detail = detail
        self.createdAt = .now
    }
}
