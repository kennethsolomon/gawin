import SwiftData

enum SharedModelContainer {
    static let appGroupID = "group.com.gawin.app"

    static let schema = Schema([
        GawinTask.self,
        Project.self,
        TaskLabel.self,
        Filter.self,
        Reminder.self,
        RecurringRule.self,
        Attachment.self,
        Subtask.self,
        TaskTemplate.self,
        Location.self,
        Comment.self,
        ActivityLog.self,
        Habit.self,
        HabitCheckIn.self,
    ])

    static let shared: ModelContainer = makeContainer()

    static func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(schema: schema, groupContainer: .identifier(appGroupID))
        if let container = try? ModelContainer(for: schema, configurations: [config]) {
            return container
        }
        // Fallback: local store when App Group isn't provisioned (e.g. simulator without entitlements)
        return try! ModelContainer(for: schema)
    }
}
