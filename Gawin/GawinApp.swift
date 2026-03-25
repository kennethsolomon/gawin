import SwiftData
import SwiftUI
import UserNotifications

extension Notification.Name {
    static let showAddTask = Notification.Name("showAddTask")
    static let showSearch = Notification.Name("showSearch")
}

@main
struct GawinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    let container: ModelContainer
    @State private var authManager = AuthStateManager()
    @State private var networkMonitor = NetworkMonitor.shared

    init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        container = SharedModelContainer.makeContainer()
        seedDataIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if authManager.isAuthenticated {
                    TabRootView()
                        .onAppear {
                            updateBadge()
                            triggerSync()
                        }
                        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                            updateBadge()
                            triggerSync()
                        }
                        .onChange(of: networkMonitor.isConnected) { _, isConnected in
                            if isConnected { triggerSync() }
                        }
                        .onOpenURL { url in handleURL(url) }
                } else {
                    LoginView()
                }
            }
            .environment(authManager)
            .task { await authManager.restoreSession() }
        }
        .modelContainer(container)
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
    private func triggerSync() {
        guard authManager.isAuthenticated else { return }
        let syncService = SupabaseSyncService(
            modelContext: container.mainContext,
            userId: authManager.userId,
            accessToken: authManager.accessToken
        )
        Task { await syncService.syncAll() }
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

        // Seed projects
        let inbox = Project(name: "Inbox", colorHex: "#7BA898", icon: "tray")
        let work = Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        work.isFavorite = true
        let personal = Project(name: "Personal", colorHex: "#5B9BD5", icon: "person")
        personal.isFavorite = true
        let health = Project(name: "Health & Fitness", colorHex: "#E06C75", icon: "heart")

        context.insert(inbox)
        context.insert(work)
        context.insert(personal)
        context.insert(health)

        // Seed labels
        let urgent = TaskLabel(name: "urgent", colorHex: "#E06C75", isFavorite: true)
        let errand = TaskLabel(name: "errand", colorHex: "#D19A66")
        let meeting = TaskLabel(name: "meeting", colorHex: "#3D6B5E")
        let home = TaskLabel(name: "home", colorHex: "#7BA898")
        let focus = TaskLabel(name: "focus", colorHex: "#C678DD")

        context.insert(urgent)
        context.insert(errand)
        context.insert(meeting)
        context.insert(home)
        context.insert(focus)

        // Seed filters
        let highPriority = Filter(name: "High Priority", criteriaJSON: "{\"priorityRawValue\":3}", isFavorite: true)
        let overdueFilter = Filter(name: "Overdue", criteriaJSON: "{\"dueDateRange\":\"overdue\"}", isFavorite: true)
        context.insert(highPriority)
        context.insert(overdueFilter)

        try? context.save()
    }
}
