import AppIntents
import SwiftData

// MARK: - Add Task Intent

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Task"
    static var description: IntentDescription = "Add a new task to Gawin"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task Name")
    var taskName: String

    @Parameter(title: "Priority", default: 0)
    var priority: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = SharedModelContainer.makeContainer()
        let context = ModelContext(container)

        let p = Priority(rawValue: priority) ?? .none
        let task = GawinTask(title: taskName, priority: p)
        context.insert(task)
        try context.save()

        return .result(dialog: "Added \"\(taskName)\" to your inbox")
    }
}

// MARK: - Quick Add (opens the app for adding)

struct QuickAddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Add Task"
    static var description: IntentDescription = "Open Gawin to quickly add a task"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        return .result()
    }
}

// MARK: - Shortcuts Provider

struct GawinShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "Create a task in \(.applicationName)"
            ],
            shortTitle: "Add Task",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: QuickAddTaskIntent(),
            phrases: [
                "Quick add in \(.applicationName)",
                "Open \(.applicationName) to add task"
            ],
            shortTitle: "Quick Add",
            systemImageName: "bolt.circle"
        )
    }
}
