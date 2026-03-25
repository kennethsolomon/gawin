import SwiftUI
import SwiftData

@main
struct GawinWatchApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([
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
        ])
        container = (try? ModelContainer(for: schema)) ?? (try! ModelContainer(for: schema))
    }

    var body: some Scene {
        WindowGroup {
            WatchTaskListView()
        }
        .modelContainer(container)
    }
}
