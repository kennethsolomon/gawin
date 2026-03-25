import Foundation
import SwiftData

enum WidgetDataProvider {
    static let appGroupID = "group.com.gawin.app"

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
        let container = makeContainer()
        let context = container.mainContext
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: .now)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil && task.dueDate! >= startOfDay && task.dueDate! < endOfDay
            },
            sortBy: [SortDescriptor(\GawinTask.dueDate)]
        )

        let tasks = (try? context.fetch(descriptor)) ?? []
        return tasks.prefix(5).map { TaskSnapshot(title: $0.title, priorityRaw: $0.priority.rawValue, projectName: $0.project?.name) }
    }

    @MainActor
    static func fetchOverdueCount() -> Int {
        let container = makeContainer()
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
        let container = makeContainer()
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
            let snapshot = TaskSnapshot(title: task.title, priorityRaw: task.priority.rawValue, projectName: task.project?.name)
            groups[day, default: []].append(snapshot)
        }

        return groups.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    @MainActor
    static func fetchTotalActiveCount() -> Int {
        let container = makeContainer()
        let context = container.mainContext
        var descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { !$0.isCompleted }
        )
        descriptor.propertiesToFetch = []
        return (try? context.fetchCount(descriptor)) ?? 0
    }
}

struct TaskSnapshot {
    let title: String
    let priorityRaw: Int
    let projectName: String?
}
