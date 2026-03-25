import SwiftData
import SwiftUI

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var completionService: TaskCompletionService?

    private var activeTasks: [GawinTask] {
        project.tasks
            .filter { !$0.isCompleted }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        Group {
            if activeTasks.isEmpty {
                EmptyStateView(
                    icon: project.icon,
                    title: "No tasks",
                    subtitle: "Add tasks to \(project.name)"
                )
            } else {
                List {
                    ForEach(activeTasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) { completionService?.completeTask(task) }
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
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { completionService?.completeTask(task) } label: {
                                    SwiftUI.Label("Done", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                    }
                    .onMove { from, to in
                        var ordered = activeTasks
                        ordered.move(fromOffsets: from, toOffset: to)
                        for (index, task) in ordered.enumerated() {
                            task.sortOrder = index
                        }
                        try? modelContext.save()
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(project.name)
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}

#Preview {
    NavigationStack {
        ProjectDetailView(
            project: Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        )
    }
    .modelContainer(PreviewContainer.sample)
}
