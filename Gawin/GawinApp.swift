import SwiftData
import SwiftUI
import UserNotifications

extension Notification.Name {
    static let showAddTask = Notification.Name("showAddTask")
    static let showSearch = Notification.Name("showSearch")
    static let habitsTabActive = Notification.Name("habitsTabActive")
    static let habitsTabInactive = Notification.Name("habitsTabInactive")
}

@main
struct GawinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    let container: ModelContainer
    @State private var authManager = AuthStateManager()
    @State private var networkMonitor = NetworkMonitor.shared
    @State private var showSyncToast = false
    @State private var syncService: SupabaseSyncService?
    @State private var undoToastManager = UndoToastManager()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        container = SharedModelContainer.makeContainer()
        seedDataIfNeeded()
        ensurePriorityFilters()
        repairInboxTasks()
        deduplicateProjectsAndLabels()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if authManager.isAuthenticated {
                    ZStack(alignment: .top) {
                        TabRootView()
                            .onAppear {
                                updateBadge()
                                startSync()
                            }
                            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                                updateBadge()
                                startSync()
                            }
                            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                                syncService?.stopPeriodicSync()
                            }
                            .onChange(of: networkMonitor.isConnected) { _, isConnected in
                                if isConnected { triggerSync() }
                            }
                            .onOpenURL { url in handleURL(url) }

                        // Sync toast
                        if showSyncToast {
                            syncToastView
                                .transition(.move(edge: .top).combined(with: .opacity))
                                .zIndex(100)
                        }

                        // Undo toast
                        if undoToastManager.isShowing {
                            UndoToastView(manager: undoToastManager)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                .zIndex(99)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: undoToastManager.isShowing)
                        }
                    }
                } else {
                    LoginView()
                }
            }
            .environment(authManager)
            .environment(undoToastManager)
            .task { await authManager.restoreSession() }
            .fullScreenCover(isPresented: .init(
                get: { !hasCompletedOnboarding },
                set: { _ in hasCompletedOnboarding = true }
            )) {
                OnboardingView(isPresented: .init(
                    get: { !hasCompletedOnboarding },
                    set: { _ in hasCompletedOnboarding = true }
                ))
            }
        }
        .modelContainer(container)
    }

    // MARK: - Sync Toast

    private var syncToastView: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.caption)
            Text("Updated from cloud")
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
        .padding(.top, 8)
    }

    private func showSyncToastBriefly() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            showSyncToast = true
        }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.easeOut(duration: 0.3)) {
                showSyncToast = false
            }
        }
    }

    // MARK: - Sync

    @MainActor
    private func startSync() {
        syncService?.stopPeriodicSync()
        let service = makeSyncService()
        syncService = service

        // Initial sync
        Task {
            await service.syncAll()
            if service.appliedRemoteChanges > 0 {
                showSyncToastBriefly()
            }
            updateBadge()
        }

        // Start 15-second periodic polling
        service.startPeriodicSync()
    }

    @MainActor
    private func triggerSync() {
        guard authManager.isAuthenticated else { return }
        let service = syncService ?? makeSyncService()
        Task {
            await service.syncAll()
            if service.appliedRemoteChanges > 0 {
                showSyncToastBriefly()
            }
            updateBadge()
        }
    }

    @MainActor
    private func makeSyncService() -> SupabaseSyncService {
        SupabaseSyncService(
            modelContext: container.mainContext,
            userId: authManager.userId,
            accessToken: authManager.accessToken
        )
    }

    @MainActor
    private func handleURL(_ url: URL) {
        guard url.scheme == "gawin" else { return }

        switch url.host {
        case "add":
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let title = components?.queryItems?.first(where: { $0.name == "title" })?.value, !title.isEmpty {
                let task = GawinTask(title: title)
                container.mainContext.insert(task)
                try? container.mainContext.save()
            }
            NotificationCenter.default.post(name: .showAddTask, object: nil)
        default:
            break
        }
    }

    @MainActor
    private func updateBadge() {
        let service = TaskCompletionService(modelContext: container.mainContext)
        service.updateBadgeCount()
    }

    @MainActor
    private func seedDataIfNeeded() {
        let context = container.mainContext
        var descriptor = FetchDescriptor<Project>()
        descriptor.fetchLimit = 1
        let hasData = (try? context.fetch(descriptor).count) ?? 0

        guard hasData == 0 else { return }

        let work = Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        work.isFavorite = true
        let personal = Project(name: "Personal", colorHex: "#5B9BD5", icon: "person")
        personal.isFavorite = true
        let health = Project(name: "Health & Fitness", colorHex: "#E06C75", icon: "heart")

        context.insert(work)
        context.insert(personal)
        context.insert(health)

        // Labels
        let urgentLabel = TaskLabel(name: "urgent", colorHex: "#E06C75", isFavorite: true)
        let errand = TaskLabel(name: "errand", colorHex: "#D19A66")
        let meeting = TaskLabel(name: "meeting", colorHex: "#3D6B5E")
        let home = TaskLabel(name: "home", colorHex: "#7BA898")
        let focus = TaskLabel(name: "focus", colorHex: "#C678DD")

        context.insert(urgentLabel)
        context.insert(errand)
        context.insert(meeting)
        context.insert(home)
        context.insert(focus)

        // Priority filters (locked, !!1-4 mapping)
        let lowFilter = Filter(name: "Low", criteriaJSON: "{\"priorityRawValue\":1}", isLocked: true, sortOrder: 0)
        let medFilter = Filter(name: "Medium", criteriaJSON: "{\"priorityRawValue\":2}", isLocked: true, sortOrder: 1)
        let highFilter = Filter(name: "High", criteriaJSON: "{\"priorityRawValue\":3}", isLocked: true, sortOrder: 2)
        let urgentFilter = Filter(name: "Urgent", criteriaJSON: "{\"priorityRawValue\":4}", isLocked: true, sortOrder: 3)
        context.insert(lowFilter)
        context.insert(medFilter)
        context.insert(highFilter)
        context.insert(urgentFilter)

        let noDueDateFilter = Filter(name: "No Due Date", criteriaJSON: "{\"dueDateRange\":\"noDueDate\"}", isLocked: true, sortOrder: 4)
        context.insert(noDueDateFilter)

        try? context.save()
    }

    @MainActor
    private func ensurePriorityFilters() {
        let context = container.mainContext
        let existing = (try? context.fetch(FetchDescriptor<Filter>())) ?? []
        let lockedNames = Set(existing.filter { $0.isLocked == true }.map(\.name))

        let priorities: [(String, Int, Int)] = [
            ("Low", 1, 0), ("Medium", 2, 1), ("High", 3, 2), ("Urgent", 4, 3),
        ]

        for (name, rawValue, order) in priorities {
            guard !lockedNames.contains(name) else { continue }
            let filter = Filter(
                name: name,
                criteriaJSON: "{\"priorityRawValue\":\(rawValue)}",
                isLocked: true,
                sortOrder: order
            )
            context.insert(filter)
        }

        if !lockedNames.contains("No Due Date") {
            let filter = Filter(
                name: "No Due Date",
                criteriaJSON: "{\"dueDateRange\":\"noDueDate\"}",
                isLocked: true,
                sortOrder: 4
            )
            context.insert(filter)
        }

        try? context.save()
    }

    /// Removes duplicate Projects and TaskLabels created when a new device seeds defaults before
    /// the first sync completes. Keeps the record that has a supabaseId; deletes the unsynced copy.
    @MainActor
    private func deduplicateProjectsAndLabels() {
        let context = container.mainContext

        let projects = (try? context.fetch(FetchDescriptor<Project>())) ?? []
        var seenProjects: [String: Project] = [:]
        for project in projects where project.deletedAt == nil {
            let key = project.name.lowercased()
            if let existing = seenProjects[key] {
                // Keep the one with supabaseId; migrate tasks then delete the unsynced duplicate
                let (survivor, duplicate): (Project, Project) = project.supabaseId != nil && existing.supabaseId == nil
                    ? (project, existing)
                    : existing.supabaseId != nil && project.supabaseId == nil
                        ? (existing, project)
                        : (project, project) // both have supabaseId — skip
                guard survivor !== duplicate else { continue }
                for task in duplicate.tasks {
                    task.project = survivor
                    task.syncStatus = .pending
                    task.updatedAt = .now
                }
                context.delete(duplicate)
                seenProjects[key] = survivor
            } else {
                seenProjects[key] = project
            }
        }

        let labels = (try? context.fetch(FetchDescriptor<TaskLabel>())) ?? []
        var seenLabels: [String: TaskLabel] = [:]
        for label in labels where label.deletedAt == nil {
            let key = label.name.lowercased()
            if let existing = seenLabels[key] {
                let (survivor, duplicate): (TaskLabel, TaskLabel) = label.supabaseId != nil && existing.supabaseId == nil
                    ? (label, existing)
                    : existing.supabaseId != nil && label.supabaseId == nil
                        ? (existing, label)
                        : (label, label) // both have supabaseId — skip
                guard survivor !== duplicate else { continue }
                // Migrate task associations: add missing ones to survivor, SwiftData nullify removes duplicate from tasks on delete
                let survivorTaskIds = Set(survivor.tasks.map { $0.persistentModelID })
                for task in duplicate.tasks where !survivorTaskIds.contains(task.persistentModelID) {
                    survivor.tasks.append(task)
                    task.syncStatus = .pending
                    task.updatedAt = .now
                }
                context.delete(duplicate)
                seenLabels[key] = survivor
            } else {
                seenLabels[key] = label
            }
        }

        try? context.save()
    }

    /// Repairs tasks incorrectly linked to the "Inbox" project record, then soft-deletes that record.
    /// The "Inbox" concept is modelled via isInbox:Bool — no Project record is needed.
    @MainActor
    private func repairInboxTasks() {
        let context = container.mainContext
        let projects = (try? context.fetch(FetchDescriptor<Project>())) ?? []
        guard let inboxProject = projects.first(where: { $0.name == "Inbox" }) else { return }

        let tasks = (try? context.fetch(FetchDescriptor<GawinTask>())) ?? []
        for task in tasks where task.project?.name == "Inbox" {
            task.project = nil
            task.isInbox = true
            task.syncStatus = .pending
        }

        inboxProject.deletedAt = .now
        inboxProject.syncStatus = .pending
        try? context.save()
    }
}
