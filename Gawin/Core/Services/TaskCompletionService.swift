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

        // Capture identifiers before delete — the model becomes a zombie after delete+save
        let remoteId = task.supabaseId
        let taskId = task.persistentModelID

        // Defer delete to next run loop so SwiftUI finishes the swipe animation
        // before @Query re-evaluates and triggers a ForEach diff
        DispatchQueue.main.async { [modelContext] in
            // Re-fetch to ensure the model is still valid
            guard let toDelete = modelContext.model(for: taskId) as? GawinTask else { return }
            modelContext.delete(toDelete)
            try? modelContext.save()

            self.updateBadgeCount()

            if let remoteId {
                let syncService = SupabaseSyncService(modelContext: modelContext)
                Task { await syncService.deleteRemoteTask(supabaseId: remoteId) }
            }
        }
    }

    // MARK: - Recurrence

    private func spawnNextRecurrence(for task: GawinTask) {
        guard let rule = task.recurringRule,
              let dueDate = task.dueDate,
              let nextDate = recurrenceEngine.nextOccurrence(rule: rule, after: dueDate) else { return }

        let newTask = GawinTask(
            title: task.title,
            taskDescription: task.taskDescription,
            dueDate: nextDate,
            priority: task.priority,
            isInbox: task.isInbox
        )
        newTask.project = task.project
        newTask.labels = task.labels

        let newRule = RecurringRule(
            frequency: rule.frequency,
            interval: rule.interval,
            daysOfWeek: rule.daysOfWeek,
            endDate: rule.endDate
        )
        newTask.recurringRule = newRule
        modelContext.insert(newRule)
        modelContext.insert(newTask)
    }

    // MARK: - Badge Count

    func updateBadgeCount() {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!

        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate<GawinTask> { task in
                !task.isCompleted && task.dueDate != nil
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
