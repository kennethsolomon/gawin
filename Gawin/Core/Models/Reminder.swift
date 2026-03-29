import Foundation
import SwiftData

@Model
final class Reminder {
    var date: Date
    var type: ReminderType
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    var syncStatus: SyncStatus {
        get { syncStatusRaw.flatMap(SyncStatus.init) ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    @Relationship(inverse: \GawinTask.reminders)
    var task: GawinTask?

    init(date: Date, type: ReminderType = .atTime) {
        self.date = date
        self.type = type
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
    }
}
