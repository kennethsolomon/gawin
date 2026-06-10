import SwiftData
import SwiftUI

struct InboxView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Environment(UndoToastManager.self) private var undoToastManager
    @Query(
        filter: #Predicate<GawinTask> { $0.isInbox && !$0.isCompleted && $0.deletedAt == nil },
        sort: \GawinTask.sortOrder
    )
    private var tasks: [GawinTask]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.sortOrder) private var allProjects: [Project]

    @AppStorage("inboxSortOption") private var sortOption: TaskSortOption = .manual

    @State private var completionService: TaskCompletionService?
    @State private var editMode: EditMode = .inactive
    @State private var selectedTasks: Set<PersistentIdentifier> = []
    @State private var showMoveSheet = false
    @State private var showScanSheet = false
    @State private var selectedTask: GawinTask?

    private var sortedTasks: [GawinTask] {
        sortOption == .manual ? tasks : tasks.sorted(by: sortOption.comparator)
    }

    var body: some View {
        Group {
            if tasks.isEmpty {
                EmptyStateView(
                    icon: "tray",
                    title: "Inbox is empty",
                    subtitle: "Quickly capture tasks — organize them later",
                    actionTitle: "Add task",
                    action: { NotificationCenter.default.post(name: .showAddTask, object: nil) }
                )
            } else {
                List(selection: $selectedTasks) {
                    ForEach(sortedTasks) { task in
                        Button {
                            selectedTask = task
                        } label: {
                            TaskRowView(task: task) {
                                completionService?.completeTask(task)
                                undoToastManager.show(type: .completed, taskTitle: task.title) {
                                    completionService?.uncompleteTask(task)
                                }
                            }
                        }
                        .tint(.primary)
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
                    .onMove { from, to in
                        guard sortOption == .manual else { return }
                        var ordered = Array(tasks)
                        ordered.move(fromOffsets: from, toOffset: to)
                        for (index, task) in ordered.enumerated() {
                            task.sortOrder = index
                        }
                        try? modelContext.save()
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
                .refreshable { await pushToRemote() }
                .navigationDestination(item: $selectedTask) { task in
                    TaskDetailView(task: task)
                }
            }
        }
        .navigationTitle("Inbox")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !tasks.isEmpty {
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
                    Button {
                        showScanSheet = true
                    } label: {
                        Image(systemName: "camera.viewfinder")
                    }
                    if !tasks.isEmpty {
                        SortMenuButton(sortOption: $sortOption, allowManual: true)
                    }
                    NavigationLink {
                        ProfileView()
                    } label: {
                        Image(systemName: "person.circle")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if editMode == .active {
                HStack {
                    Button {
                        completeSelected()
                    } label: {
                        SwiftUI.Label("Complete", systemImage: "checkmark.circle")
                    }
                    .disabled(selectedTasks.isEmpty)

                    Spacer()

                    Button {
                        showMoveSheet = true
                    } label: {
                        SwiftUI.Label("Move", systemImage: "folder")
                    }
                    .disabled(selectedTasks.isEmpty)

                    Spacer()

                    Button(role: .destructive) {
                        deleteSelected()
                    } label: {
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
        .sheet(isPresented: $showMoveSheet) {
            moveToProjectSheet
        }
        .sheet(isPresented: $showScanSheet) {
            ScanListSheet(onAdd: addScannedTasks)
        }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    // MARK: - Bulk Actions

    private func selectedTaskObjects() -> [GawinTask] {
        sortedTasks.filter { selectedTasks.contains($0.persistentModelID) }
    }

    private func completeSelected() {
        for task in selectedTaskObjects() {
            completionService?.completeTask(task)
        }
        selectedTasks.removeAll()
        editMode = .inactive
    }

    private func deleteSelected() {
        for task in selectedTaskObjects() {
            deleteTask(task)
        }
        selectedTasks.removeAll()
        editMode = .inactive
    }

    private var moveToProjectSheet: some View {
        NavigationStack {
            List {
                Button {
                    moveSelected(to: nil)
                } label: {
                    SwiftUI.Label("Inbox", systemImage: "tray")
                }

                ForEach(allProjects.filter { $0.name != "Inbox" }) { project in
                    Button {
                        moveSelected(to: project)
                    } label: {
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

    // MARK: - Single Delete

    private func deleteTask(_ task: GawinTask) {
        // Tombstone: soft-delete locally, push will send tombstone then hard-delete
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

    private func addScannedTasks(_ titles: [String]) {
        for title in titles {
            let task = GawinTask(title: title, isInbox: true)
            modelContext.insert(task)
        }
        try? modelContext.save()
    }
}

#Preview {
    NavigationStack {
        InboxView()
    }
    .modelContainer(PreviewContainer.sample)
}
