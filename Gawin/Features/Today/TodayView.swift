import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Environment(UndoToastManager.self) private var undoToastManager
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil && $0.deletedAt == nil },
        sort: \GawinTask.dueDate
    )
    private var allDueTasks: [GawinTask]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.sortOrder) private var allProjects: [Project]

    @AppStorage("todaySortOption") private var sortOption: TaskSortOption = .priority

    @State private var completionService: TaskCompletionService?
    @State private var selectedTasks: Set<PersistentIdentifier> = []
    @State private var editMode: EditMode = .inactive
    @State private var showMoveSheet = false

    private var filteredTasks: [GawinTask] {
        let base = FocusFilterState.shared.filterTasks(Array(allDueTasks))
        return base.sorted(by: sortOption.comparator)
    }

    // Overdue bypasses FocusFilter — missed tasks are too important to hide behind a Focus mode.
    private var overdueTasks: [GawinTask] {
        Array(allDueTasks).filter { $0.isOverdue }.sorted(by: sortOption.comparator)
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
                    subtitle: "No tasks scheduled — enjoy your day",
                    actionTitle: "Add task",
                    action: { NotificationCenter.default.post(name: .showAddTask, object: nil) }
                )
            } else {
                taskList
            }
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                let hasTasks = !overdueTasks.isEmpty || !todayTasks.isEmpty
                if hasTasks {
                    Button(editMode == .active ? "Done" : "Select") {
                        withAnimation {
                            if editMode == .active {
                                editMode = .inactive
                                selectedTasks.removeAll()
                            } else {
                                editMode = .active
                            }
                        }
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                    let hasTasks = !overdueTasks.isEmpty || !todayTasks.isEmpty
                    if hasTasks {
                        SortMenuButton(sortOption: $sortOption)
                    }
                    NavigationLink {
                        ProfileView()
                    } label: {
                        Image(systemName: "person.circle")
                            .accessibilityLabel("Profile")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if editMode == .active {
                HStack {
                    Button { completeSelected() } label: {
                        SwiftUI.Label("Complete", systemImage: "checkmark.circle")
                    }
                    .disabled(selectedTasks.isEmpty)
                    Spacer()
                    Button { showMoveSheet = true } label: {
                        SwiftUI.Label("Move", systemImage: "folder")
                    }
                    .disabled(selectedTasks.isEmpty)
                    Spacer()
                    Button(role: .destructive) { deleteSelected() } label: {
                        SwiftUI.Label("Delete", systemImage: "trash")
                    }
                    .disabled(selectedTasks.isEmpty)
                    Spacer()
                    Text("\(selectedTasks.count) selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .background(.ultraThinMaterial)
            }
        }
        .sheet(isPresented: $showMoveSheet) { moveToProjectSheet }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    private var taskList: some View {
        List(selection: $selectedTasks) {
            if !overdueTasks.isEmpty {
                Section {
                    ForEach(overdueTasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) {
                                completionService?.completeTask(task)
                                undoToastManager.show(type: .completed, taskTitle: task.title) {
                                    completionService?.uncompleteTask(task)
                                }
                            }
                        }
                            .swipeActions(edge: .leading) {
                                Button {
                                    task.dueDate = Date.now.startOfDay
                                    task.syncStatus = .pending
                                    task.updatedAt = .now
                                    try? modelContext.save()
                                } label: {
                                    SwiftUI.Label("Today", systemImage: "arrow.right")
                                }
                                .tint(.blue)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button {
                                    completionService?.completeTask(task)
                                    undoToastManager.show(type: .completed, taskTitle: task.title) {
                                        completionService?.uncompleteTask(task)
                                    }
                                } label: {
                                    SwiftUI.Label("Done", systemImage: "checkmark")
                                }
                                .tint(.green)
                                Button(role: .destructive) {
                                    deleteTask(task)
                                    undoToastManager.show(type: .deleted, taskTitle: task.title) {
                                        task.deletedAt = nil
                                        task.syncStatus = .pending
                                        task.updatedAt = .now
                                        try? modelContext.save()
                                    }
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    completionService?.completeTask(task)
                                    undoToastManager.show(type: .completed, taskTitle: task.title) {
                                        completionService?.uncompleteTask(task)
                                    }
                                } label: {
                                    SwiftUI.Label("Complete", systemImage: "checkmark.circle")
                                }
                                Button(role: .destructive) {
                                    deleteTask(task)
                                    undoToastManager.show(type: .deleted, taskTitle: task.title) {
                                        task.deletedAt = nil
                                        task.syncStatus = .pending
                                        task.updatedAt = .now
                                        try? modelContext.save()
                                    }
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    HStack {
                        SectionHeaderView(title: "Overdue", icon: "exclamationmark.circle", tint: .red)
                        Spacer()
                        Button {
                            completeAllOverdue()
                        } label: {
                            Text("Mark All Done")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.red.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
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
                            TaskRowView(task: task) {
                                completionService?.completeTask(task)
                                undoToastManager.show(type: .completed, taskTitle: task.title) {
                                    completionService?.uncompleteTask(task)
                                }
                            }
                        }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button {
                                    completionService?.completeTask(task)
                                    undoToastManager.show(type: .completed, taskTitle: task.title) {
                                        completionService?.uncompleteTask(task)
                                    }
                                } label: {
                                    SwiftUI.Label("Done", systemImage: "checkmark")
                                }
                                .tint(.green)
                                Button(role: .destructive) {
                                    deleteTask(task)
                                    undoToastManager.show(type: .deleted, taskTitle: task.title) {
                                        task.deletedAt = nil
                                        task.syncStatus = .pending
                                        task.updatedAt = .now
                                        try? modelContext.save()
                                    }
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    completionService?.completeTask(task)
                                    undoToastManager.show(type: .completed, taskTitle: task.title) {
                                        completionService?.uncompleteTask(task)
                                    }
                                } label: {
                                    SwiftUI.Label("Complete", systemImage: "checkmark.circle")
                                }
                                Button(role: .destructive) {
                                    deleteTask(task)
                                    undoToastManager.show(type: .deleted, taskTitle: task.title) {
                                        task.deletedAt = nil
                                        task.syncStatus = .pending
                                        task.updatedAt = .now
                                        try? modelContext.save()
                                    }
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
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
        .environment(\.editMode, $editMode)
        .refreshable { await pushToRemote() }
    }

    // MARK: - Bulk Actions

    private func selectedTaskObjects() -> [GawinTask] {
        let all = overdueTasks + todayTasks
        return all.filter { selectedTasks.contains($0.persistentModelID) }
    }

    private func completeSelected() {
        for task in selectedTaskObjects() { completionService?.completeTask(task) }
        selectedTasks.removeAll()
        editMode = .inactive
    }

    private func deleteTask(_ task: GawinTask) {
        task.deletedAt = .now
        task.updatedAt = .now
        task.syncStatus = .pending
    }

    private func deleteSelected() {
        for task in selectedTaskObjects() {
            task.deletedAt = .now
            task.updatedAt = .now
            task.syncStatus = .pending
        }
        selectedTasks.removeAll()
        editMode = .inactive
    }

    private func moveSelected(to project: Project?) {
        for task in selectedTaskObjects() {
            task.project = project
            task.isInbox = project == nil
            task.syncStatus = .pending
        }
        selectedTasks.removeAll()
        editMode = .inactive
        showMoveSheet = false
    }

    private var moveToProjectSheet: some View {
        NavigationStack {
            List {
                Button { moveSelected(to: nil) } label: {
                    SwiftUI.Label("Inbox", systemImage: "tray")
                }
                ForEach(allProjects.filter { $0.name != "Inbox" }) { project in
                    Button { moveSelected(to: project) } label: {
                        SwiftUI.Label(project.name, systemImage: project.icon)
                    }
                }
            }
            .navigationTitle("Move to...")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showMoveSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Other Actions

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
