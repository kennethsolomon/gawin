import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil },
        sort: \GawinTask.dueDate
    )
    private var allDueTasks: [GawinTask]

    @State private var completionService: TaskCompletionService?

    private var filteredTasks: [GawinTask] {
        FocusFilterState.shared.filterTasks(Array(allDueTasks))
    }

    private var overdueTasks: [GawinTask] {
        filteredTasks.filter { $0.isOverdue }
    }

    private var todayTasks: [GawinTask] {
        filteredTasks.filter { $0.isDueToday }
    }

    private var todayGrouped: [(project: Project?, tasks: [GawinTask])] {
        var dict: [String: (project: Project?, tasks: [GawinTask])] = [:]
        for task in todayTasks {
            let key = task.project?.name ?? "__none__"
            if dict[key] == nil {
                dict[key] = (project: task.project, tasks: [])
            }
            dict[key]!.tasks.append(task)
        }
        return dict.values.sorted { ($0.project?.name ?? "zzz") < ($1.project?.name ?? "zzz") }
    }

    var body: some View {
        Group {
            if overdueTasks.isEmpty && todayTasks.isEmpty {
                EmptyStateView(
                    icon: "sun.max",
                    title: "All clear for today",
                    subtitle: "No tasks scheduled — enjoy your day"
                )
            } else {
                taskList
            }
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ProfileView()
                } label: {
                    Image(systemName: "person.circle")
                        .accessibilityLabel("Profile")
                }
            }
        }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    private var taskList: some View {
        List {
            if !overdueTasks.isEmpty {
                Section {
                    ForEach(overdueTasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) { completionService?.completeTask(task) }
                        }
                            .swipeActions(edge: .leading) {
                                Button {
                                    task.dueDate = Date.now.startOfDay
                                    try? modelContext.save()
                                } label: {
                                    SwiftUI.Label("Today", systemImage: "arrow.right")
                                }
                                .tint(.blue)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button { completionService?.completeTask(task) } label: {
                                    SwiftUI.Label("Done", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                    }
                } header: {
                    HStack {
                        SectionHeaderView(title: "Overdue", icon: "exclamationmark.circle", tint: .red)
                        Spacer()
                        Button("Mark All Done") {
                            completeAllOverdue()
                        }
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityLabel("Mark all overdue tasks as done")
                    }
                }
            }

            ForEach(todayGrouped, id: \.project?.name) { group in
                Section {
                    ForEach(group.tasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) { completionService?.completeTask(task) }
                        }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button { completionService?.completeTask(task) } label: {
                                    SwiftUI.Label("Done", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                    }
                } header: {
                    if let project = group.project {
                        SectionHeaderView(title: project.name, icon: project.icon, tint: Color(hex: project.colorHex))
                    } else {
                        SectionHeaderView(title: "No Project")
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await pushToRemote() }
    }

    private func completeAllOverdue() {
        for task in overdueTasks {
            completionService?.completeTask(task)
        }
    }

    private func pushToRemote() async {
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.pushAll()
    }
}

#Preview {
    NavigationStack {
        TodayView()
    }
    .modelContainer(PreviewContainer.sample)
}
