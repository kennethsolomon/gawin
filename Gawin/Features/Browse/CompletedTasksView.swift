import SwiftData
import SwiftUI

struct CompletedTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<GawinTask> { $0.isCompleted },
        sort: \GawinTask.completedAt, order: .reverse
    )
    private var completedTasks: [GawinTask]

    @State private var completionService: TaskCompletionService?

    private var grouped: [(title: String, tasks: [GawinTask])] {
        let calendar = Calendar.current
        let now = Date.now

        var today: [GawinTask] = []
        var yesterday: [GawinTask] = []
        var thisWeek: [GawinTask] = []
        var older: [GawinTask] = []

        for task in completedTasks {
            guard let date = task.completedAt else {
                older.append(task)
                continue
            }
            if calendar.isDateInToday(date) {
                today.append(task)
            } else if calendar.isDateInYesterday(date) {
                yesterday.append(task)
            } else if let weekAgo = calendar.date(byAdding: .day, value: -7, to: now), date >= weekAgo {
                thisWeek.append(task)
            } else {
                older.append(task)
            }
        }

        var result: [(String, [GawinTask])] = []
        if !today.isEmpty { result.append(("Today", today)) }
        if !yesterday.isEmpty { result.append(("Yesterday", yesterday)) }
        if !thisWeek.isEmpty { result.append(("This Week", thisWeek)) }
        if !older.isEmpty { result.append(("Older", older)) }
        return result
    }

    var body: some View {
        Group {
            if completedTasks.isEmpty {
                EmptyStateView(
                    icon: "checkmark.circle",
                    title: "No completed tasks",
                    subtitle: "Completed tasks will appear here"
                )
            } else {
                List {
                    ForEach(grouped, id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.tasks) { task in
                                NavigationLink {
                                    TaskDetailView(task: task)
                                } label: {
                                    TaskRowView(task: task) {
                                        completionService?.uncompleteTask(task)
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button {
                                        completionService?.uncompleteTask(task)
                                    } label: {
                                        SwiftUI.Label("Undo", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.blue)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        let remoteId = task.supabaseId
                                        modelContext.delete(task)
                                        try? modelContext.save()
                                        if let remoteId {
                                            Task {
                                                let syncService = SupabaseSyncService(modelContext: modelContext)
                                                await syncService.deleteRemoteTask(supabaseId: remoteId)
                                            }
                                        }
                                    } label: {
                                        SwiftUI.Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Completed")
        .navigationBarTitleDisplayMode(.inline)
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}

#Preview {
    NavigationStack {
        CompletedTasksView()
    }
    .modelContainer(PreviewContainer.sample)
}
