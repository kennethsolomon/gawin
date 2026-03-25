import SwiftData
import SwiftUI

struct PreviewContainer {
    let container: ModelContainer

    init() throws {
        let schema = Schema([
            GawinTask.self,
            Project.self,
            TaskLabel.self,
            Filter.self,
            Reminder.self,
            RecurringRule.self,
            Attachment.self,
            Location.self,
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: [config])
    }

    @MainActor
    static var sample: ModelContainer {
        let preview = try! PreviewContainer()
        SampleData.populate(context: preview.container.mainContext)
        return preview.container
    }
}
