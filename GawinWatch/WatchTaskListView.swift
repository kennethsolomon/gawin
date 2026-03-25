import SwiftData
import SwiftUI

struct WatchTaskListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.deletedAt == nil },
        sort: \GawinTask.dueDate
    )
    private var tasks: [GawinTask]

    private var todayTasks: [GawinTask] {
        tasks.filter { $0.isDueToday }
    }

    private var overdueTasks: [GawinTask] {
        tasks.filter { $0.isOverdue }
    }

    private var inboxTasks: [GawinTask] {
        tasks.filter { $0.isInbox && $0.dueDate == nil }
    }

    var body: some View {
        NavigationStack {
            List {
                if !overdueTasks.isEmpty {
                    Section("Overdue") {
                        ForEach(overdueTasks.prefix(5)) { task in
                            WatchTaskRow(task: task) {
                                completeTask(task)
                            }
                        }
                    }
                }

                if !todayTasks.isEmpty {
                    Section("Today") {
                        ForEach(todayTasks.prefix(10)) { task in
                            WatchTaskRow(task: task) {
                                completeTask(task)
                            }
                        }
                    }
                }

                if !inboxTasks.isEmpty {
                    Section("Inbox") {
                        ForEach(inboxTasks.prefix(5)) { task in
                            WatchTaskRow(task: task) {
                                completeTask(task)
                            }
                        }
                    }
                }

                if overdueTasks.isEmpty && todayTasks.isEmpty && inboxTasks.isEmpty {
                    Text("All clear!")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Gawin")
        }
    }

    private func completeTask(_ task: GawinTask) {
        withAnimation {
            task.isCompleted = true
            task.completedAt = .now
            task.syncStatus = .pending
            task.updatedAt = .now
        }
    }
}

struct WatchTaskRow: View {
    let task: GawinTask
    let onComplete: () -> Void

    var body: some View {
        Button(action: onComplete) {
            HStack(spacing: 8) {
                Image(systemName: "circle")
                    .font(.body)
                    .foregroundStyle(task.priority.color)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.body)
                        .lineLimit(2)

                    if let dueDate = task.dueDate {
                        Text(dueDate.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption2)
                            .foregroundStyle(task.isOverdue ? .red : .secondary)
                    }

                    if let project = task.project {
                        Text(project.name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}
