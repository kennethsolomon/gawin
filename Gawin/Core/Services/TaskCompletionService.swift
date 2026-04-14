import SwiftData
import SwiftUI
import UserNotifications

@Observable
@MainActor
final class TaskCompletionService {
    private let modelContext: ModelContext
    private let recurrenceEngine = RecurrenceEngine()

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    // MARK: - Complete

    func completeTask(_ task: GawinTask) {
        HapticManager.taskCompleted()

        withAnimation(.snappy(duration: 0.35)) {
            task.isCompleted = true
            task.completedAt = .now
            task.syncStatus  = .pending
            task.updatedAt   = .now
            logActivity(task: task, action: "Completed")

            spawnNextRecurrence(for: task)
            try? modelContext.save()
        }

        updateBadgeCount()
        triggerSync()
    }

    // MARK: - Uncomplete

    func uncompleteTask(_ task: GawinTask) {
        withAnimation {
            task.isCompleted = false
            task.completedAt = nil
            task.syncStatus  = .pending
            task.updatedAt   = .now
            logActivity(task: task, action: "Reopened")
            try? modelContext.save()
        }

        updateBadgeCount()
        triggerSync()
    }

    // MARK: - Toggle

    func toggleCompletion(_ task: GawinTask) {
        if task.isCompleted {
            uncompleteTask(task)
        } else {
            completeTask(task)
        }
    }

    // MARK: - Delete

    func deleteTask(_ task: GawinTask) {
        HapticManager.taskDeleted()
        logActivity(task: task, action: "Deleted")
        task.deletedAt = .now
        task.updatedAt = .now
        task.syncStatus = .pending
        updateBadgeCount()
    }

    private func logActivity(task: GawinTask, action: String, detail: String = "") {
        let log = ActivityLog(action: action, detail: detail)
        task.activityLogs.append(log)
        modelContext.insert(log)
    }

    // MARK: - Recurrence

    private func spawnNextRecurrence(for task: GawinTask) {
        let spawnRule = task.nextSpawnRule ?? task.recurringRule
        guard let spawnRule,
              let dueDate = task.dueDate,
              let nextDate = recurrenceEngine.nextOccurrence(rule: spawnRule, after: dueDate) else { return }

        let newTask = GawinTask(
            title: task.title,
            taskDescription: task.taskDescription,
            dueDate: nextDate,
            priority: task.priority,
            isInbox: task.isInbox
        )
        newTask.project = task.project
        newTask.labels = task.labels

        // Clone subtasks where isRecurring != false (nil = carry forward by default)
        for sub in task.subtasks where sub.isRecurring != false {
            let clone = Subtask(title: sub.title, sortOrder: sub.sortOrder)
            clone.isRecurring = sub.isRecurring
            newTask.subtasks.append(clone)
            modelContext.insert(clone)
        }

        let newRule = RecurringRule(
            frequency: spawnRule.frequency,
            interval: spawnRule.interval,
            daysOfWeek: spawnRule.daysOfWeek,
            endDate: spawnRule.endDate
        )
        newTask.recurringRule = newRule
        modelContext.insert(newRule)
        modelContext.insert(newTask)

        // Consume nextSpawnRule once — clear after use
        task.nextSpawnRule = nil
    }

    // MARK: - Badge Count

    func updateBadgeCount() {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!

        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil && task.deletedAt == nil
            }
        )

        let tasks = (try? modelContext.fetch(descriptor)) ?? []
        let count = tasks.filter { ($0.dueDate ?? .distantFuture) < tomorrow }.count

        UNUserNotificationCenter.current().setBadgeCount(count)
    }

    func requestBadgePermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.badge]) { _, _ in }
    }

    private func triggerSync() {
        let syncService = SupabaseSyncService(modelContext: modelContext)
        Task { await syncService.pushAll() }
    }

}
