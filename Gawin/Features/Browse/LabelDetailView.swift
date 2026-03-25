import SwiftData
import SwiftUI

struct LabelDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let label: TaskLabel

    @State private var completionService: TaskCompletionService?

    private var activeTasks: [GawinTask] {
        label.tasks
            .filter { !$0.isCompleted && $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        Group {
            if activeTasks.isEmpty {
                EmptyStateView(
                    icon: "tag",
                    title: "No tasks",
                    subtitle: "Tasks with the \"\(label.name)\" label will appear here"
                )
            } else {
                List {
                    ForEach(activeTasks) { task in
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
        .navigationTitle(label.name)
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}
