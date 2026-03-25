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
    ])

    static func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(schema: schema, groupContainer: .identifier(appGroupID))
        return try! ModelContainer(for: schema, configurations: [config])
    }
}
