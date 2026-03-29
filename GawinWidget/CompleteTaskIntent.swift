import AppIntents
import SwiftData
import WidgetKit

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Task"
    static var description = IntentDescription("Mark a task as complete from the widget")

    @Parameter(title: "Task Supabase ID")
    var taskSupabaseID: String

    init() { self.taskSupabaseID = "" }
    init(taskSupabaseID: String) { self.taskSupabaseID = taskSupabaseID }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !taskSupabaseID.isEmpty else { return .result() }

        let container = WidgetDataProvider.makeContainer()
        let context = ModelContext(container)

        let sid = taskSupabaseID
        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { $0.supabaseId == sid && !$0.isCompleted }
        )
        if let task = (try? context.fetch(descriptor))?.first {
            task.isCompleted = true
            task.completedAt = .now
            task.syncStatusRaw = "pending"
            task.updatedAt = .now
            try? context.save()
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
