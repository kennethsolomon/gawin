import SwiftData
import SwiftUI

struct OverdueTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil && $0.deletedAt == nil },
        sort: \GawinTask.dueDate
    )
    private var dueTasks: [GawinTask]

    @State private var completionService: TaskCompletionService?

    private var overdueTasks: [GawinTask] {
        dueTasks.filter { $0.isOverdue }
    }

    var body: some View {
        Group {
            if overdueTasks.isEmpty {
                EmptyStateView(
                    icon: "checkmark.circle",
                    title: "No overdue tasks",
                    subtitle: "You're all caught up"
                )
            } else {
                List {
                    ForEach(overdueTasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) { completionService?.completeTask(task) }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                task.deletedAt = .now
                                task.updatedAt = .now
                                task.syncStatus = .pending
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                completionService?.completeTask(task)
                            } label: {
                                SwiftUI.Label("Done", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Overdue")
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}
