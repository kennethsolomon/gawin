import SwiftData
import SwiftUI

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(NavigationContextService.self) private var navigationContext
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
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    completionService?.deleteTask(task)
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
        .onAppear { navigationContext.currentProject = project }
        .onDisappear {
            // Only clear if this view still owns the context — prevents
            // clobbering when a deeper push (e.g. TaskDetailView) fires
            // .onDisappear here AFTER its own .onAppear.
            if navigationContext.currentProject === project {
                navigationContext.currentProject = nil
            }
        }
    }
}

#Preview {
    NavigationStack {
        ProjectDetailView(
            project: Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        )
    }
    .modelContainer(PreviewContainer.sample)
    .environment(NavigationContextService())
}
