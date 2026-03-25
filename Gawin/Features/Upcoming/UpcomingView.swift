import SwiftData
import SwiftUI

struct UpcomingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil },
        sort: \GawinTask.dueDate
    )
    private var allDueTasks: [GawinTask]

    @State private var selectedDate: Date = Date.now.startOfDay
    @State private var completionService: TaskCompletionService?
    @State private var editMode: EditMode = .inactive

    private var overdueTasks: [GawinTask] {
        allDueTasks.filter { $0.isOverdue }
    }

    private var dateGroups: [(date: Date, projectGroups: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])])] {
        let calendar = Calendar.current
        let now = Date.now.startOfDay
        var groups: [(date: Date, projectGroups: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])])] = []

        for dayOffset in 0..<90 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let dayEnd = date.endOfDay
            let dayTasks = allDueTasks.filter { task in
                guard let dueDate = task.dueDate else { return false }
                return dueDate >= date && dueDate <= dayEnd
            }
            if !dayTasks.isEmpty {
                var byProject: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])] = []
                let grouped = Dictionary(grouping: dayTasks) { $0.project?.name ?? "Inbox" }
                for (name, tasks) in grouped.sorted(by: { $0.key < $1.key }) {
                    let color = tasks.first?.project?.colorHex ?? "#7BA898"
                    let icon = tasks.first?.project?.icon ?? "tray"
                    byProject.append((projectName: name, projectColor: color, projectIcon: icon, tasks: tasks))
                }
                groups.append((date: date, projectGroups: byProject))
            }
        }
        return groups
    }

    var body: some View {
        VStack(spacing: 0) {
            CompactWeekCalendarView(selectedDate: $selectedDate)
                .background(Color(.systemBackground))

            Divider()

            if overdueTasks.isEmpty && dateGroups.isEmpty {
                EmptyStateView(
                    icon: "calendar",
                    title: "Nothing upcoming",
                    subtitle: "Scheduled tasks will appear here"
                )
            } else {
                ScrollViewReader { proxy in
                    List {
                        if !overdueTasks.isEmpty {
                            Section {
                                ForEach(overdueTasks) { task in
                                    NavigationLink {
                                        TaskDetailView(task: task)
                                    } label: {
                                        TaskRowView(task: task) { completionService?.completeTask(task) }
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            deleteTask(task)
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
                                .onMove { source, destination in
                                    moveTasks(overdueTasks, from: source, to: destination)
                                }
                            } header: {
                                SectionHeaderView(title: "Overdue", icon: "exclamationmark.circle", tint: .red)
                            }
                        }

                        ForEach(dateGroups, id: \.date) { group in
                            Section {
                                ForEach(group.projectGroups, id: \.projectName) { projectGroup in
                                    HStack(spacing: 6) {
                                        Image(systemName: projectGroup.projectIcon)
                                            .font(.caption)
                                            .foregroundStyle(Color(hex: projectGroup.projectColor))
                                        Text(projectGroup.projectName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.secondary)
                                    }
                                    .listRowSeparator(.hidden)

                                    ForEach(projectGroup.tasks) { task in
                                        NavigationLink {
                                            TaskDetailView(task: task)
                                        } label: {
                                            TaskRowView(task: task) { completionService?.completeTask(task) }
                                        }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                deleteTask(task)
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
                                    .onMove { source, destination in
                                        moveTasks(projectGroup.tasks, from: source, to: destination)
                                    }
                                }
                            } header: {
                                SectionHeaderView(title: group.date.sectionHeader)
                            }
                            .id(group.date)
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await syncFromRemote() }
                    .environment(\.editMode, $editMode)
                    .onChange(of: selectedDate) { _, newDate in
                        withAnimation {
                            proxy.scrollTo(newDate, anchor: .top)
                        }
                    }
                }
            }
        }
        .navigationTitle("Upcoming")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(editMode == .active ? "Done" : "Edit") {
                    withAnimation {
                        editMode = editMode == .active ? .inactive : .active
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ProfileView()
                } label: {
                    Image(systemName: "person.circle")
                }
            }
        }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    private func deleteTask(_ task: GawinTask) {
        let remoteId = task.supabaseId
        modelContext.delete(task)
        try? modelContext.save()
        Task {
            if let remoteId {
                let syncService = SupabaseSyncService(modelContext: modelContext, userId: auth.userId, accessToken: auth.accessToken)
                await syncService.deleteRemoteTask(supabaseId: remoteId)
            }
        }
    }

    private func syncFromRemote() async {
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.syncAll()
    }

    private func moveTasks(_ tasks: [GawinTask], from source: IndexSet, to destination: Int) {
        var ordered = tasks
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, task) in ordered.enumerated() {
            task.sortOrder = index
        }
        try? modelContext.save()
    }
}

#Preview {
    NavigationStack {
        UpcomingView()
    }
    .modelContainer(PreviewContainer.sample)
}
