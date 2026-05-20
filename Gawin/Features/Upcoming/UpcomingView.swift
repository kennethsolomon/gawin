import SwiftData
import SwiftUI

struct UpcomingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Environment(UndoToastManager.self) private var undoToastManager
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil && $0.deletedAt == nil },
        sort: \GawinTask.dueDate
    )
    private var allDueTasks: [GawinTask]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.sortOrder) private var allProjects: [Project]

    @AppStorage("upcomingSortOption") private var sortOption: TaskSortOption = .priority

    @State private var selectedDate: Date = Date.now.startOfDay
    @State private var completionService: TaskCompletionService?
    @State private var editMode: EditMode = .inactive
    @State private var selectedTasks: Set<PersistentIdentifier> = []
    @State private var showMoveSheet = false
    @State private var taskToReschedule: GawinTask?
    @State private var rescheduleDate: Date = .now

    // Overdue bypasses FocusFilter — missed tasks are too important to hide behind a Focus mode.
    private var overdueTasks: [GawinTask] {
        allDueTasks.filter { $0.isOverdue }
    }

    private var dateGroups: [(date: Date, projectGroups: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])])] {
        let calendar = Calendar.current
        let now = Date.now.startOfDay
        let focusFiltered = FocusFilterState.shared.filterTasks(Array(allDueTasks))
        var groups: [(date: Date, projectGroups: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])])] = []

        // Include past 180 days + future 90 days for full calendar coverage
        for dayOffset in -180..<90 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let dayEnd = date.endOfDay
            let dayTasks = focusFiltered.filter { task in
                guard let dueDate = task.dueDate else { return false }
                return dueDate >= date && dueDate <= dayEnd
            }
            if !dayTasks.isEmpty {
                var byProject: [(projectName: String, projectColor: String, projectIcon: String, tasks: [GawinTask])] = []
                let grouped = Dictionary(grouping: dayTasks) { $0.project?.name ?? "Inbox" }
                for (name, tasks) in grouped.sorted(by: { $0.key < $1.key }) {
                    let color = tasks.first?.project?.colorHex ?? "#7BA898"
                    let icon = tasks.first?.project?.icon ?? "tray"
                    byProject.append((projectName: name, projectColor: color, projectIcon: icon, tasks: tasks.sorted(by: sortOption.comparator)))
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
                    subtitle: "Scheduled tasks will appear here",
                    actionTitle: "Add task",
                    action: { NotificationCenter.default.post(name: .showAddTask, object: nil) }
                )
            } else {
                ScrollViewReader { proxy in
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
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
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
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        Button {
                                            completionService?.completeTask(task)
                                            undoToastManager.show(type: .completed, taskTitle: task.title) {
                                                completionService?.uncompleteTask(task)
                                            }
                                        } label: {
                                            SwiftUI.Label("Done", systemImage: "checkmark")
                                        }
                                        .tint(.green)
                                    }
                                    .contextMenu { rescheduleMenu(for: task) }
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
                                            TaskRowView(task: task) {
                                                completionService?.completeTask(task)
                                                undoToastManager.show(type: .completed, taskTitle: task.title) {
                                                    completionService?.uncompleteTask(task)
                                                }
                                            }
                                        }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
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
                                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                            Button {
                                                completionService?.completeTask(task)
                                                undoToastManager.show(type: .completed, taskTitle: task.title) {
                                                    completionService?.uncompleteTask(task)
                                                }
                                            } label: {
                                                SwiftUI.Label("Done", systemImage: "checkmark")
                                            }
                                            .tint(.green)
                                        }
                                        .contextMenu { rescheduleMenu(for: task) }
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
                    .refreshable { await pushToRemote() }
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
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                    SortMenuButton(sortOption: $sortOption)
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
        .sheet(item: $taskToReschedule) { task in
            NavigationStack {
                DatePicker("Reschedule", selection: $rescheduleDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                    .navigationTitle("Reschedule")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { taskToReschedule = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                task.dueDate = rescheduleDate.startOfDay
                                task.syncStatus = .pending
                                task.updatedAt = .now
                                try? modelContext.save()
                                taskToReschedule = nil
                            }
                            .fontWeight(.semibold)
                        }
                    }
            }
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private func rescheduleMenu(for task: GawinTask) -> some View {
        Button {
            task.dueDate = Date.now.startOfDay
            task.syncStatus = .pending
            task.updatedAt = .now
            try? modelContext.save()
        } label: {
            SwiftUI.Label("Today", systemImage: "sun.max")
        }
        Button {
            task.dueDate = Calendar.current.date(byAdding: .day, value: 1, to: Date.now.startOfDay) ?? Date.now.startOfDay
            task.syncStatus = .pending
            task.updatedAt = .now
            try? modelContext.save()
        } label: {
            SwiftUI.Label("Tomorrow", systemImage: "sunrise")
        }
        Button {
            task.dueDate = Date.nextWeek
            task.syncStatus = .pending
            task.updatedAt = .now
            try? modelContext.save()
        } label: {
            SwiftUI.Label("Next Week", systemImage: "calendar.badge.clock")
        }
        Button {
            taskToReschedule = task
            rescheduleDate = task.dueDate ?? .now
        } label: {
            SwiftUI.Label("Pick Date...", systemImage: "calendar")
        }
        Divider()
        Button {
            task.dueDate = nil
            task.syncStatus = .pending
            task.updatedAt = .now
            try? modelContext.save()
        } label: {
            SwiftUI.Label("Remove Date", systemImage: "xmark")
        }
        Divider()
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

    // MARK: - Bulk Actions

    private func selectedTaskObjects() -> [GawinTask] {
        let all = overdueTasks + dateGroups.flatMap { $0.projectGroups.flatMap { $0.tasks } }
        return all.filter { selectedTasks.contains($0.persistentModelID) }
    }

    private func completeSelected() {
        for task in selectedTaskObjects() { completionService?.completeTask(task) }
        selectedTasks.removeAll()
        editMode = .inactive
    }

    private func deleteSelected() {
        for task in selectedTaskObjects() { deleteTask(task) }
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

    private func deleteTask(_ task: GawinTask) {
        task.deletedAt = .now
        task.updatedAt = .now
        task.syncStatus = .pending
    }

    private func pushToRemote() async {
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.pushAll()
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
