import SwiftData
import SwiftUI

struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColorHex") private var accentColorHex = ""
    @AppStorage("iCloudSyncEnabled") private var iCloudSyncEnabled = false
    @AppStorage("lastSyncErrorMessage") private var lastSyncErrorMessage = ""
    @State private var showRestartAlert = false
    @State private var showSignOutConfirm = false
    @State private var isSyncing = false
    @State private var lastSyncDate: Date?
    @State private var pendingCount = 0
    @State private var failedCount = 0

    private static let accentColors: [(name: String, hex: String)] = [
        ("Default", ""),
        ("Mint", "#3D9970"),
        ("Blue", "#007AFF"),
        ("Purple", "#AF52DE"),
        ("Pink", "#FF2D55"),
        ("Orange", "#FF9500"),
        ("Red", "#FF3B30"),
        ("Teal", "#5AC8FA"),
        ("Indigo", "#5856D6"),
    ]

    var body: some View {
        Form {
            // MARK: Account Section
            Section("Account") {
                HStack {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(auth.userEmail.isEmpty ? "Signed in" : auth.userEmail)
                            .font(.subheadline.weight(.medium))
                        Text("Gawin Account")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
            .confirmationDialog("Sign out of Gawin?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) { Task { await auth.signOut() } }
                Button("Cancel", role: .cancel) { }
            }

            Section("Appearance") {
                Picker("Theme", selection: $appearanceMode) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Accent Color")
                        .font(.subheadline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(Self.accentColors, id: \.hex) { item in
                            Button {
                                accentColorHex = item.hex
                            } label: {
                                Circle()
                                    .fill(item.hex.isEmpty ? Color.accentColor : Color(hex: item.hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if accentColorHex == item.hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(item.name) accent color")
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Sync") {
                HStack {
                    Image(systemName: syncStatusIcon)
                        .foregroundStyle(syncStatusColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(syncStatusText)
                            .font(.subheadline)
                        if let lastSync = lastSyncDate {
                            Text("Last synced \(lastSync.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if isSyncing {
                        ProgressView()
                    }
                }

                if pendingCount > 0 {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.orange)
                        Text("\(pendingCount) pending")
                            .font(.subheadline)
                    }
                }

                if failedCount > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                            Text("\(failedCount) failed")
                                .font(.subheadline)
                        }
                        if !lastSyncErrorMessage.isEmpty {
                            Text(lastSyncErrorMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Button {
                    Task { await syncNow() }
                } label: {
                    SwiftUI.Label("Sync Now", systemImage: "arrow.clockwise")
                }
                .disabled(isSyncing)

                if failedCount > 0 {
                    Button {
                        retryFailed()
                        Task { await syncNow() }
                    } label: {
                        SwiftUI.Label("Retry Failed", systemImage: "arrow.counterclockwise")
                            .foregroundStyle(.orange)
                    }
                    .disabled(isSyncing)
                }

                Button {
                    Task { await pullFromCloud() }
                } label: {
                    SwiftUI.Label("Pull from Cloud", systemImage: "icloud.and.arrow.down")
                }
                .disabled(isSyncing)
            }

            siriBackTapSection
            shortcutsSection
            dateKeywordsSection
            recurringKeywordsSection
            tipsSection
        }
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task { refreshSyncCounts() }
        .alert("Restart Required", isPresented: $showRestartAlert) {
            Button("OK") {}
        } message: {
            Text("Please close and reopen Gawin for the sync change to take effect.")
        }
    }

    // MARK: - Sync

    private var syncStatusIcon: String {
        if isSyncing { return "arrow.triangle.2.circlepath" }
        if failedCount > 0 { return "xmark.icloud" }
        if pendingCount > 0 { return "icloud.and.arrow.up" }
        return "checkmark.icloud"
    }

    private var syncStatusColor: Color {
        if failedCount > 0 { return .red }
        if pendingCount > 0 { return .orange }
        return .green
    }

    private var syncStatusText: String {
        if isSyncing { return "Syncing..." }
        if failedCount > 0 { return "Sync issues" }
        if pendingCount > 0 { return "Changes pending" }
        return "All synced"
    }

    private func refreshSyncCounts() {
        let pending = SyncStatus.pending.rawValue
        let failed = SyncStatus.failed.rawValue

        let tasksPending = FetchDescriptor<GawinTask>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let tasksFailed = FetchDescriptor<GawinTask>(predicate: #Predicate { $0.syncStatusRaw == failed })
        let projectsPending = FetchDescriptor<Project>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let projectsFailed = FetchDescriptor<Project>(predicate: #Predicate { $0.syncStatusRaw == failed })
        let labelsPending = FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let labelsFailed = FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.syncStatusRaw == failed })
        let subtasksPending = FetchDescriptor<Subtask>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let subtasksFailed = FetchDescriptor<Subtask>(predicate: #Predicate { $0.syncStatusRaw == failed })
        let remindersPending = FetchDescriptor<Reminder>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let remindersFailed = FetchDescriptor<Reminder>(predicate: #Predicate { $0.syncStatusRaw == failed })
        let rulesPending = FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.syncStatusRaw == pending })
        let rulesFailed = FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.syncStatusRaw == failed })

        pendingCount = (try? modelContext.fetchCount(tasksPending)) ?? 0
        pendingCount += (try? modelContext.fetchCount(projectsPending)) ?? 0
        pendingCount += (try? modelContext.fetchCount(labelsPending)) ?? 0
        pendingCount += (try? modelContext.fetchCount(subtasksPending)) ?? 0
        pendingCount += (try? modelContext.fetchCount(remindersPending)) ?? 0
        pendingCount += (try? modelContext.fetchCount(rulesPending)) ?? 0
        failedCount = (try? modelContext.fetchCount(tasksFailed)) ?? 0
        failedCount += (try? modelContext.fetchCount(projectsFailed)) ?? 0
        failedCount += (try? modelContext.fetchCount(labelsFailed)) ?? 0
        failedCount += (try? modelContext.fetchCount(subtasksFailed)) ?? 0
        failedCount += (try? modelContext.fetchCount(remindersFailed)) ?? 0
        failedCount += (try? modelContext.fetchCount(rulesFailed)) ?? 0
    }

    private func retryFailed() {
        let failed = SyncStatus.failed.rawValue
        let pendingRaw = SyncStatus.pending.rawValue

        if let tasks = try? modelContext.fetch(FetchDescriptor<GawinTask>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for task in tasks { task.syncStatusRaw = pendingRaw }
        }
        if let projects = try? modelContext.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for project in projects { project.syncStatusRaw = pendingRaw }
        }
        if let labels = try? modelContext.fetch(FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for label in labels { label.syncStatusRaw = pendingRaw }
        }
        if let subtasks = try? modelContext.fetch(FetchDescriptor<Subtask>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for subtask in subtasks { subtask.syncStatusRaw = pendingRaw }
        }
        if let reminders = try? modelContext.fetch(FetchDescriptor<Reminder>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for reminder in reminders { reminder.syncStatusRaw = pendingRaw }
        }
        if let rules = try? modelContext.fetch(FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            for rule in rules { rule.syncStatusRaw = pendingRaw }
        }
        try? modelContext.save()
        refreshSyncCounts()
    }

    private func syncNow() async {
        isSyncing = true
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.pushAll()
        lastSyncDate = .now
        refreshSyncCounts()
        lastSyncErrorMessage = failedCount > 0 ? (syncService.lastError ?? "") : ""
        isSyncing = false
    }

    private func pullFromCloud() async {
        isSyncing = true
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.pullAll()
        lastSyncDate = .now
        refreshSyncCounts()
        lastSyncErrorMessage = failedCount > 0 ? (syncService.lastError ?? "") : ""
        isSyncing = false
    }

    // MARK: - Help Sections

    private var siriBackTapSection: some View {
        Section("Siri & Back Tap") {
            Text("Trigger Gawin shortcuts hands-free — triple-tap the back of your iPhone or say a Siri command.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("Set up Back Tap")
                    .font(.subheadline.weight(.semibold))
                backTapStep(number: 1, text: "Open the Settings app.")
                backTapStep(number: 2, text: "Accessibility → Touch → Back Tap.")
                backTapStep(number: 3, text: "Tap Double Tap or Triple Tap.")
                backTapStep(number: 4, text: "Choose Shortcut → \"Quick Add\" (or \"Add Task\" for dictated text).")
            }
            .padding(.vertical, 4)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                SwiftUI.Label("Open Settings", systemImage: "gear")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Available Shortcuts")
                    .font(.subheadline.weight(.semibold))
                shortcutItem(icon: "bolt.circle", title: "Quick Add", description: "Open the Add Task sheet")
                shortcutItem(icon: "plus.circle", title: "Add Task", description: "Save a task from dictated text")
                shortcutItem(icon: "sun.max", title: "Today's Tasks", description: "Read tasks due today")
                shortcutItem(icon: "tray", title: "Inbox", description: "List inbox tasks")
                shortcutItem(icon: "exclamationmark.circle", title: "Overdue", description: "List overdue tasks")
                shortcutItem(icon: "checkmark.circle", title: "Complete Task", description: "Mark a task done by name")
                shortcutItem(icon: "chart.bar", title: "Summary", description: "Get a task count summary")
            }
            .padding(.vertical, 4)
        }
    }

    private func backTapStep(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number).")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, alignment: .leading)
            Text(text)
                .font(.subheadline)
        }
    }

    private func shortcutItem(icon: String, title: String, description: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium))
                Text(description).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var shortcutsSection: some View {
        Section("Text Shortcuts") {
            shortcutRow(shortcut: "#ProjectName", description: "Assign to a project")
            shortcutRow(shortcut: "@LabelName", description: "Add a label")
            shortcutRow(shortcut: "!!1", description: "Low priority")
            shortcutRow(shortcut: "!!2", description: "Medium priority")
            shortcutRow(shortcut: "!!3", description: "High priority")
            shortcutRow(shortcut: "!!4", description: "Urgent priority")
        }
    }

    private var dateKeywordsSection: some View {
        Section("Date Keywords") {
            shortcutRow(shortcut: "today", description: "Due today")
            shortcutRow(shortcut: "tomorrow", description: "Due tomorrow")
            shortcutRow(shortcut: "next week", description: "Due next Monday")
            shortcutRow(shortcut: "this weekend", description: "Due this Saturday")
            shortcutRow(shortcut: "next monday", description: "Due next Monday (any day)")
            shortcutRow(shortcut: "march 15", description: "Due March 15")
            shortcutRow(shortcut: "march 15, 2029", description: "Due March 15, 2029")
        }
    }

    private var recurringKeywordsSection: some View {
        Section("Recurring Keywords") {
            shortcutRow(shortcut: "everyday / daily", description: "Repeats every day")
            shortcutRow(shortcut: "weekly", description: "Repeats every week")
            shortcutRow(shortcut: "monthly", description: "Repeats every month")
            shortcutRow(shortcut: "yearly", description: "Repeats every year")
            shortcutRow(shortcut: "every monday", description: "Repeats weekly on Monday")
            shortcutRow(shortcut: "every weekday", description: "Repeats Mon through Fri")
            shortcutRow(shortcut: "every weekend", description: "Repeats Sat and Sun")
            shortcutRow(shortcut: "every mon wed fri", description: "Repeats on those days")
        }
    }

    private var tipsSection: some View {
        Section("Tips") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Detected keywords are highlighted in the task name as you type.")
                Text("Tap a highlighted keyword to convert it back to normal text.")
                Text("Delete a highlighted keyword to remove it entirely.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func shortcutRow(shortcut: String, description: String) -> some View {
        HStack {
            Text(shortcut)
                .font(.subheadline.monospaced())
                .foregroundStyle(Color.accentColor)
            Spacer()
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView()
    }
}
