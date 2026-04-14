import Foundation
import SwiftData

@Model
final class GawinTask {
    var title: String
    var taskDescription: String
    var createdAt: Date
    var dueDate: Date?
    var completedAt: Date?
    var priority: Priority
    var isCompleted: Bool
    var isInbox: Bool
    var sortOrder: Int
    var isInProgress: Bool?
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    var syncStatus: SyncStatus {
        get { syncStatusRaw.flatMap(SyncStatus.init) ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    @Relationship(inverse: \Project.tasks)
    var project: Project?

    @Relationship(inverse: \TaskLabel.tasks)
    var labels: [TaskLabel]

    @Relationship(deleteRule: .cascade)
    var reminders: [Reminder]

    @Relationship(deleteRule: .cascade, inverse: \RecurringRule.task)
    var recurringRule: RecurringRule?

    @Relationship(deleteRule: .cascade)
    var nextSpawnRule: RecurringRule?

    @Relationship(deleteRule: .cascade)
    var attachments: [Attachment]

    @Relationship(deleteRule: .cascade)
    var subtasks: [Subtask]

    @Relationship(deleteRule: .cascade)
    var comments: [Comment]

    @Relationship(deleteRule: .cascade)
    var activityLogs: [ActivityLog]

    @Relationship(deleteRule: .nullify)
    var location: Location?

    var isOverdue: Bool {
        guard let dueDate, !isCompleted else { return false }
        return dueDate < Calendar.current.startOfDay(for: .now)
    }

    var isDueToday: Bool {
        guard let dueDate else { return false }
        return Calendar.current.isDateInToday(dueDate)
    }

    init(
        title: String,
        taskDescription: String = "",
        dueDate: Date? = nil,
        priority: Priority = .none,
        isInbox: Bool = true
    ) {
        self.title = title
        self.taskDescription = taskDescription
        self.createdAt = .now
        self.dueDate = dueDate
        self.priority = priority
        self.isCompleted = false
        self.isInbox = isInbox
        self.sortOrder = 0
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
        self.labels = []
        self.reminders = []
        self.attachments = []
        self.subtasks = []
        self.comments = []
        self.activityLogs = []
    }
}
