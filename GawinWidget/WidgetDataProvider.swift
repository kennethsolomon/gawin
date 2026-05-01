import Foundation
import SwiftData

enum WidgetDataProvider {
    static let appGroupID = "group.com.kennethsolomon.gawin"

    @MainActor
    static let sharedContainer: ModelContainer = makeContainer()

    static func makeContainer() -> ModelContainer {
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
        let config = ModelConfiguration(schema: schema, groupContainer: .identifier(appGroupID))
        if let container = try? ModelContainer(for: schema, configurations: [config]) {
            return container
        }
        // Fallback: local store when App Group isn't provisioned (e.g. simulator without entitlements)
        return try! ModelContainer(for: schema)
    }

    @MainActor
    static func fetchTodayTasks() -> [TaskSnapshot] {
        let container = sharedContainer
        let context = container.mainContext
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: .now)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        var descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil && task.dueDate! >= startOfDay && task.dueDate! < endOfDay
            },
            sortBy: [SortDescriptor(\GawinTask.dueDate)]
        )
        descriptor.fetchLimit = 5

        let tasks = (try? context.fetch(descriptor)) ?? []
        return tasks.map { TaskSnapshot(id: $0.supabaseId ?? "", title: $0.title, priorityRaw: $0.priority.rawValue, projectName: $0.project?.name) }
    }

    @MainActor
    static func fetchOverdueCount() -> Int {
        let container = sharedContainer
        let context = container.mainContext
        let startOfDay = Calendar.current.startOfDay(for: .now)

        var descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil && task.dueDate! < startOfDay
            }
        )
        descriptor.propertiesToFetch = []
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    @MainActor
    static func fetchUpcomingTasks(days: Int = 7) -> [(date: Date, tasks: [TaskSnapshot])] {
        let container = sharedContainer
        let context = container.mainContext
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: .now)
        let endDate = calendar.date(byAdding: .day, value: days, to: startOfDay)!

        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil && task.dueDate! >= startOfDay && task.dueDate! < endDate
            },
            sortBy: [SortDescriptor(\GawinTask.dueDate)]
        )

        let tasks = (try? context.fetch(descriptor)) ?? []
        var groups: [Date: [TaskSnapshot]] = [:]

        for task in tasks {
            guard let dueDate = task.dueDate else { continue }
            let day = calendar.startOfDay(for: dueDate)
            let snapshot = TaskSnapshot(id: task.supabaseId ?? "", title: task.title, priorityRaw: task.priority.rawValue, projectName: task.project?.name)
            groups[day, default: []].append(snapshot)
        }

        return groups.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    @MainActor
    static func fetchTotalActiveCount() -> Int {
        let container = sharedContainer
        let context = container.mainContext
        var descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { !$0.isCompleted }
        )
        descriptor.propertiesToFetch = []
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    @MainActor
    static func fetchNextTask() -> TaskSnapshot? {
        let container = sharedContainer
        let context = container.mainContext
        let now = Date.now
        var descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil && $0.dueDate! >= now },
            sortBy: [SortDescriptor(\GawinTask.dueDate)]
        )
        descriptor.fetchLimit = 1
        guard let task = (try? context.fetch(descriptor))?.first else { return nil }
        return TaskSnapshot(id: task.supabaseId ?? "", title: task.title, priorityRaw: task.priority.rawValue, projectName: task.project?.name)
    }
}

struct TaskSnapshot {
    let id: String
    let title: String
    let priorityRaw: Int
    let projectName: String?
}
