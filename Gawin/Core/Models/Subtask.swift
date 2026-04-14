import Foundation
import SwiftData

@Model
final class Subtask {
    var title: String
    var isCompleted: Bool
    var sortOrder: Int
    var createdAt: Date
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?
    var isRecurring: Bool?

    var syncStatus: SyncStatus {
        get { syncStatusRaw.flatMap(SyncStatus.init) ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    @Relationship(inverse: \GawinTask.subtasks)
    var task: GawinTask?

    init(title: String, sortOrder: Int = 0) {
        self.title = title
        self.isCompleted = false
        self.sortOrder = sortOrder
        self.createdAt = .now
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
    }
}
