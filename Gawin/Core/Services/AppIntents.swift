import AppIntents
import SwiftData

// MARK: - Add Task Intent

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Task"
    static var description: IntentDescription = "Add a new task to Gawin"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task Name")
    var taskName: String

    @Parameter(title: "Due Date", default: nil)
    var dueDate: Date?

    @Parameter(title: "Priority (0=none, 1=low, 2=med, 3=high, 4=urgent)", default: 0)
    var priority: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = SharedModelContainer.makeContainer()
        let context = ModelContext(container)

        let p = Priority(rawValue: priority) ?? .none
        let task = GawinTask(title: taskName, dueDate: dueDate, priority: p)
        context.insert(task)
        try context.save()

        return .result(dialog: "Added \"\(taskName)\" to your inbox")
    }
}

// MARK: - List Today's Tasks

struct ListTodayTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Tasks"
    static var description: IntentDescription = "List tasks due today in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = SharedModelContainer.makeContainer()
        let context = container.mainContext

        let allTasks = (try? context.fetch(FetchDescriptor<GawinTask>())) ?? []
        let today = allTasks.filter { !$0.isCompleted && $0.deletedAt == nil && $0.isDueToday }
        let overdue = allTasks.filter { !$0.isCompleted && $0.deletedAt == nil && $0.isOverdue }

        if today.isEmpty && overdue.isEmpty {
            return .result(dialog: "No tasks for today. You're all clear!")
        }

        var lines: [String] = []
        if !overdue.isEmpty {
            lines.append("Overdue (\(overdue.count)):")
            for task in overdue.prefix(5) {
                lines.append("  - \(task.title)")
            }
        }
        if !today.isEmpty {
            lines.append("Today (\(today.count)):")
            for task in today.prefix(5) {
                lines.append("  - \(task.title)")
            }
        }

        return .result(dialog: "\(IntentDialog(stringLiteral: lines.joined(separator: "\n")))")
    }
}

// MARK: - Complete Task

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Task"
    static var description: IntentDescription = "Mark a task as complete in Gawin"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task Name")
    var taskName: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = SharedModelContainer.makeContainer()
        let context = container.mainContext

        let allTasks = (try? context.fetch(FetchDescriptor<GawinTask>())) ?? []
        let match = allTasks.first {
            !$0.isCompleted && $0.deletedAt == nil &&
            $0.title.lowercased().contains(taskName.lowercased())
        }

        guard let task = match else {
            return .result(dialog: "Couldn't find an active task matching \"\(taskName)\"")
        }

        task.isCompleted = true
        task.completedAt = .now
        task.syncStatus = .pending
        task.updatedAt = .now
        try? context.save()

        return .result(dialog: "Completed \"\(task.title)\"")
    }
}

// MARK: - Get Summary

struct GetSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Task Summary"
    static var description: IntentDescription = "Get a summary of your tasks in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = SharedModelContainer.makeContainer()
        let context = container.mainContext

        let allTasks = (try? context.fetch(FetchDescriptor<GawinTask>())) ?? []
        let active = allTasks.filter { !$0.isCompleted && $0.deletedAt == nil }
        let overdue = active.filter(\.isOverdue)
        let today = active.filter(\.isDueToday)
        let inbox = active.filter(\.isInbox)

        let summary = """
        Active: \(active.count) tasks
        Today: \(today.count)
        Overdue: \(overdue.count)
        Inbox: \(inbox.count)
        """

        return .result(dialog: "\(IntentDialog(stringLiteral: summary))")
    }
}

// MARK: - Quick Add (opens the app)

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
                "Create a task in \(.applicationName)",
                "New task in \(.applicationName)",
            ],
            shortTitle: "Add Task",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: ListTodayTasksIntent(),
            phrases: [
                "What's on my list in \(.applicationName)",
                "Show today's tasks in \(.applicationName)",
                "What do I have today in \(.applicationName)",
            ],
            shortTitle: "Today's Tasks",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: [
                "Complete a task in \(.applicationName)",
                "Mark done in \(.applicationName)",
                "Finish task in \(.applicationName)",
            ],
            shortTitle: "Complete Task",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: GetSummaryIntent(),
            phrases: [
                "Task summary in \(.applicationName)",
                "How many tasks in \(.applicationName)",
            ],
            shortTitle: "Summary",
            systemImageName: "chart.bar"
        )
        AppShortcut(
            intent: QuickAddTaskIntent(),
            phrases: [
                "Quick add in \(.applicationName)",
                "Open \(.applicationName) to add task",
            ],
            shortTitle: "Quick Add",
            systemImageName: "bolt.circle"
        )
    }
}
