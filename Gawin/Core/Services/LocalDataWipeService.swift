import Foundation
import SwiftData

@MainActor
enum LocalDataWipeService {
    static func wipeAll(context: ModelContext) {
        deleteAll(GawinTask.self, in: context)
        deleteAll(Subtask.self, in: context)
        deleteAll(Reminder.self, in: context)
        deleteAll(RecurringRule.self, in: context)
        deleteAll(Comment.self, in: context)
        deleteAll(ActivityLog.self, in: context)
        deleteAll(Attachment.self, in: context)
        deleteAll(Location.self, in: context)
        deleteAll(Project.self, in: context)
        deleteAll(TaskLabel.self, in: context)
        deleteAll(Filter.self, in: context)
        deleteAll(TaskTemplate.self, in: context)
        try? context.save()

        UserDefaults.standard.removeObject(forKey: "lastSyncErrorMessage")
    }

    private static func deleteAll<T: PersistentModel>(_ type: T.Type, in context: ModelContext) {
        let rows = (try? context.fetch(FetchDescriptor<T>())) ?? []
        for row in rows {
            context.delete(row)
        }
    }
}
