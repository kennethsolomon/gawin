import AppIntents
import SwiftData

// MARK: - Testable Filter Helpers

enum IntentTaskFilter {
    static func activeTasks(from tasks: [GawinTask]) -> [GawinTask] {
        tasks.filter { !$0.isCompleted && $0.deletedAt == nil }
    }

    static func inboxTasks(from tasks: [GawinTask]) -> [GawinTask] {
        tasks.filter { $0.isInbox && !$0.isCompleted && $0.deletedAt == nil }
    }

    static func todayTasks(from tasks: [GawinTask]) -> [GawinTask] {
        tasks.filter { !$0.isCompleted && $0.deletedAt == nil && $0.isDueToday }
    }

    static func overdueTasks(from tasks: [GawinTask]) -> [GawinTask] {
        tasks.filter { !$0.isCompleted && $0.deletedAt == nil && $0.isOverdue }
    }

    static func matchTask(named name: String, in tasks: [GawinTask]) -> GawinTask? {
        tasks.first {
            !$0.isCompleted && $0.deletedAt == nil &&
            $0.title.lowercased().contains(name.lowercased())
        }
    }
}

// MARK: - Auth Guard

private func requireSignedIn() -> String? {
    let userId = KeychainService.load(forKey: KeychainService.userIdKey) ?? ""
    return userId.isEmpty ? "Please sign in to Gawin first." : nil
}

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

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext

        let parser = TaskInputParser()
        let parsed = parser.parse(taskName)

        let resolvedPriority = parsed.priority != .none
            ? parsed.priority
            : (Priority(rawValue: priority) ?? .none)

        let task = GawinTask(
            title: parsed.title,
            dueDate: parsed.dueDate ?? dueDate,
            priority: resolvedPriority
        )
        task.syncStatus = .pending
        task.updatedAt = .now

        // Match project by name if parsed
        if let projectName = parsed.projectName {
            let allProjects = (try? context.fetch(FetchDescriptor<Project>())) ?? []
            task.project = allProjects.first {
                $0.deletedAt == nil && $0.name.lowercased() == projectName.lowercased()
            }
        }

        // Match labels by name if parsed
        if !parsed.labelNames.isEmpty {
            let allLabels = (try? context.fetch(FetchDescriptor<TaskLabel>())) ?? []
            task.labels = parsed.labelNames.compactMap { labelName in
                allLabels.first { $0.deletedAt == nil && $0.name.lowercased() == labelName.lowercased() }
            }
        }

        context.insert(task)
        try context.save()

        var confirmation = "Added \"\(parsed.title)\""
        if let project = task.project { confirmation += " to \(project.name)" }
        if resolvedPriority != .none { confirmation += " (\(resolvedPriority) priority)" }
        if let due = task.dueDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            confirmation += ", due \(formatter.string(from: due))"
        }

        return .result(dialog: "\(IntentDialog(stringLiteral: confirmation))")
    }
}

// MARK: - List Today's Tasks

struct ListTodayTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Tasks"
    static var description: IntentDescription = "List tasks due today in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { !$0.isCompleted && $0.deletedAt == nil })
        let allTasks = (try? context.fetch(descriptor)) ?? []

        let today = IntentTaskFilter.todayTasks(from: allTasks)
        let overdue = IntentTaskFilter.overdueTasks(from: allTasks)

        if today.isEmpty && overdue.isEmpty {
            return .result(dialog: "No tasks for today — you're all clear!")
        }

        var lines: [String] = []
        if !overdue.isEmpty {
            lines.append("Overdue (\(overdue.count)):")
            overdue.prefix(3).forEach { lines.append("  • \($0.title)") }
        }
        if !today.isEmpty {
            lines.append("Today (\(today.count)):")
            today.prefix(5).forEach { lines.append("  • \($0.title)") }
        }

        return .result(dialog: "\(IntentDialog(stringLiteral: lines.joined(separator: "\n")))")
    }
}

// MARK: - Show Inbox

struct ShowInboxIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Inbox"
    static var description: IntentDescription = "List your inbox tasks in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { !$0.isCompleted && $0.deletedAt == nil })
        let allTasks = (try? context.fetch(descriptor)) ?? []
        let inbox = IntentTaskFilter.inboxTasks(from: allTasks)

        if inbox.isEmpty {
            return .result(dialog: "Your inbox is empty!")
        }

        var lines = ["Inbox (\(inbox.count) tasks):"]
        inbox.prefix(5).forEach { lines.append("  • \($0.title)") }
        if inbox.count > 5 { lines.append("  … and \(inbox.count - 5) more") }

        return .result(dialog: "\(IntentDialog(stringLiteral: lines.joined(separator: "\n")))")
    }
}

// MARK: - Show Overdue

struct ShowOverdueIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Overdue Tasks"
    static var description: IntentDescription = "List overdue tasks in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { !$0.isCompleted && $0.deletedAt == nil })
        let allTasks = (try? context.fetch(descriptor)) ?? []
        let overdue = IntentTaskFilter.overdueTasks(from: allTasks)

        if overdue.isEmpty {
            return .result(dialog: "No overdue tasks — great work!")
        }

        let formatter = DateFormatter()
        formatter.dateStyle = .short
        var lines = ["\(overdue.count) overdue task\(overdue.count == 1 ? "" : "s"):"]
        overdue.prefix(5).forEach { task in
            if let due = task.dueDate {
                lines.append("  • \(task.title) (due \(formatter.string(from: due)))")
            } else {
                lines.append("  • \(task.title)")
            }
        }
        if overdue.count > 5 { lines.append("  … and \(overdue.count - 5) more") }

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
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { !$0.isCompleted && $0.deletedAt == nil })
        let allTasks = (try? context.fetch(descriptor)) ?? []

        guard let task = IntentTaskFilter.matchTask(named: taskName, in: allTasks) else {
            return .result(dialog: "Couldn't find an active task matching \"\(taskName)\"")
        }

        task.isCompleted = true
        task.completedAt = .now
        task.syncStatus = .pending
        task.updatedAt = .now
        try? context.save()

        return .result(dialog: "Completed \"\(task.title)\" ✓")
    }
}

// MARK: - Get Summary

struct GetSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Task Summary"
    static var description: IntentDescription = "Get a summary of your tasks in Gawin"
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let error = requireSignedIn() {
            return .result(dialog: "\(IntentDialog(stringLiteral: error))")
        }

        let context = SharedModelContainer.shared.mainContext
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { !$0.isCompleted && $0.deletedAt == nil })
        let allTasks = (try? context.fetch(descriptor)) ?? []

        let active = IntentTaskFilter.activeTasks(from: allTasks)
        let overdue = IntentTaskFilter.overdueTasks(from: allTasks)
        let today = IntentTaskFilter.todayTasks(from: allTasks)
        let inbox = IntentTaskFilter.inboxTasks(from: allTasks)

        let summary = """
        You have \(active.count) active task\(active.count == 1 ? "" : "s").
        Today: \(today.count) • Overdue: \(overdue.count) • Inbox: \(inbox.count)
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
            intent: ShowInboxIntent(),
            phrases: [
                "Show my inbox in \(.applicationName)",
                "What's in my \(.applicationName) inbox",
                "Open inbox in \(.applicationName)",
            ],
            shortTitle: "Inbox",
            systemImageName: "tray"
        )
        AppShortcut(
            intent: ShowOverdueIntent(),
            phrases: [
                "Show overdue tasks in \(.applicationName)",
                "What's overdue in \(.applicationName)",
                "Any overdue tasks in \(.applicationName)",
            ],
            shortTitle: "Overdue Tasks",
            systemImageName: "exclamationmark.circle"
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
                "What's my task count in \(.applicationName)",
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
