import Foundation
import SwiftData

@Observable @MainActor
final class SupabaseSyncService {
    private let modelContext: ModelContext
    private let baseURL: String
    private let mcpBaseURL: String
    private let mcpSecret: String
    private let apiKey: String
    private let userId: String
    private let session: URLSession
    private let authService = SupabaseAuthService()
    private static let refreshBuffer: TimeInterval = 60 // proactively refresh if <60s until expiry

    var isSyncing = false
    var lastSyncDate: Date?
    var lastError: String?
    var appliedRemoteChanges = 0

    // Debounce
    private var syncDebounceTask: Task<Void, Never>?

    // Periodic polling
    private var periodicTask: Task<Void, Never>?

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let clockSkewBuffer: TimeInterval = -120 // 2 minutes

    init(modelContext: ModelContext, userId: String = "", accessToken: String = "",
         session: URLSession = .shared, baseURL: String? = nil) {
        self.modelContext = modelContext
        let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        self.baseURL    = baseURL ?? "\(url)/rest/v1"
        self.mcpBaseURL = "https://gawin-production.up.railway.app"
        self.mcpSecret  = Bundle.main.object(forInfoDictionaryKey: "GAWIN_MCP_SECRET") as? String ?? ""
        self.apiKey  = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_KEY") as? String ?? ""
        self.userId  = userId.isEmpty ? (KeychainService.load(forKey: KeychainService.userIdKey) ?? "") : userId
        self.session = session
        // accessToken is read from Keychain on every request so it stays fresh after token refresh
    }

    // MARK: - Sync Cursor (UserDefaults, server-provided timestamp)

    private static let lastSyncKey = "gawin_last_sync_date"

    private func loadLastSync() -> Date? {
        guard let str = UserDefaults.standard.string(forKey: Self.lastSyncKey) else { return nil }
        return Self.isoFormatter.date(from: str) ?? Self.isoFormatterBasic.date(from: str)
    }

    private func saveLastSync(_ date: Date) {
        UserDefaults.standard.set(Self.isoFormatter.string(from: date), forKey: Self.lastSyncKey)
        lastSyncDate = date
    }

    // MARK: - Full Sync (Pull-Before-Push)

    func syncAll() async {
        guard !isSyncing, !userId.isEmpty else { return }
        isSyncing = true
        lastError = nil
        appliedRemoteChanges = 0

        do {
            // 1. Pull remote changes FIRST (establishes remote state)
            let serverTime = try await pullRemote()

            // 2. Push local pending changes (after remote state is known)
            try await pushPending()

            // 3. Push tombstones (soft-deleted local records)
            try await pushTombstones()

            // 4. Use SERVER timestamp as next sync cursor (avoids clock skew)
            if let serverTime {
                saveLastSync(serverTime)
            } else {
                saveLastSync(.now)
            }
        } catch {
            lastError = error.localizedDescription
        }

        isSyncing = false
    }

    func pushAll() async {
        guard !isSyncing, !userId.isEmpty else { return }
        isSyncing = true
        lastError = nil

        do {
            try await pushPending()
            try await pushTombstones()
        } catch {
            lastError = error.localizedDescription
        }

        isSyncing = false
    }

    func pullAll() async {
        guard !isSyncing, !userId.isEmpty else { return }
        isSyncing = true
        lastError = nil
        appliedRemoteChanges = 0

        do {
            let serverTime = try await pullRemote()
            if let serverTime { saveLastSync(serverTime) }
        } catch {
            lastError = error.localizedDescription
        }

        isSyncing = false
    }

    // MARK: - Debounced Sync

    func scheduleDebouncedSync() {
        syncDebounceTask?.cancel()
        syncDebounceTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await syncAll()
        }
    }

    // MARK: - Periodic Polling (15s with lightweight check)

    func startPeriodicSync(interval: TimeInterval = 15) {
        stopPeriodicSync()
        periodicTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                let hasChanges = await checkForChanges()
                guard !Task.isCancelled else { return }
                if hasChanges {
                    await syncAll()
                }
            }
        }
    }

    func stopPeriodicSync() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    func checkForChanges() async -> Bool {
        guard !userId.isEmpty else { return false }
        // Without an MCP secret the server will 401. Returning false here makes the
        // periodic poller a no-op for misconfigured builds — sync still happens on
        // event triggers (foreground, task create/complete) which call syncAll directly.
        guard !mcpSecret.isEmpty else { return false }
        do {
            var urlStr = "\(mcpBaseURL)/sync/check"
            if let lastSync = loadLastSync() {
                let buffered = lastSync.addingTimeInterval(Self.clockSkewBuffer)
                let since = Self.isoFormatter.string(from: buffered)
                    .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                urlStr += "?since=\(since)"
            }
            guard let url = URL(string: urlStr) else { return true }
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            req.setValue("Bearer \(mcpSecret)", forHTTPHeaderField: "Authorization")
            let (data, _) = try await session.data(for: req)
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return true }
            return (json["hasChanges"] as? Bool) ?? true
        } catch {
            return true // On error, assume changes exist
        }
    }

    // MARK: - Pull Remote (with clock-skew buffer + LWW)

    private func pullRemote() async throws -> Date? {
        var serverTime: Date?

        // Fetch server time for cursor. Skip when no MCP secret is configured —
        // pullRemote falls back to client-side `now` as the cursor.
        if !mcpSecret.isEmpty, let url = URL(string: "\(mcpBaseURL)/sync/time") {
            var req = URLRequest(url: url)
            req.setValue("Bearer \(mcpSecret)", forHTTPHeaderField: "Authorization")
            let (data, _) = try await session.data(for: req)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let timeStr = json["serverTime"] as? String {
                serverTime = Self.isoFormatter.date(from: timeStr) ?? Self.isoFormatterBasic.date(from: timeStr)
            }
        }

        // Pull each table with buffered since cursor
        let since = loadLastSync().map { $0.addingTimeInterval(Self.clockSkewBuffer) }

        try await pullProjectsLWW(since: since)
        try await pullLabelsLWW(since: since)
        try await pullTasksLWW(since: since)
        try await pullSubtasksLWW(since: since)
        try await pullRemindersLWW(since: since)
        try await pullRecurringRulesLWW(since: since)

        try await repairOrphanedTaskProjects()

        return serverTime
    }

    // MARK: - Pull Projects (LWW)

    private func pullProjectsLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "projects", since: since)
        let local = try modelContext.fetch(FetchDescriptor<Project>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { p in p.supabaseId.map { ($0, p) } })
        // Secondary lookup: unsynced local records matched by name (handles seed-vs-remote duplicates)
        let localByName = Dictionary(
            local.filter { $0.supabaseId == nil && $0.deletedAt == nil }
                 .map { ($0.name.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])

            if let existing = localById[id] {
                // Tombstone: remote deleted
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                // Skip if local has pending changes
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                // LWW: remote wins if strictly newer
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }
                existing.name       = row["name"]        as? String ?? existing.name
                existing.colorHex   = row["color_hex"]   as? String ?? existing.colorHex
                existing.icon       = row["icon"]        as? String ?? existing.icon
                existing.isFavorite = row["is_favorite"] as? Bool   ?? existing.isFavorite
                existing.sortOrder  = row["sort_order"]  as? Int    ?? existing.sortOrder
                existing.updatedAt  = remoteUpdatedAt
                existing.syncStatus = .synced
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue } // Don't insert tombstones
                let remoteName = row["name"] as? String ?? "Untitled"
                // Merge into an unsynced local record with the same name instead of inserting a duplicate
                if let unsynced = localByName[remoteName.lowercased()] {
                    unsynced.name       = remoteName
                    unsynced.colorHex   = row["color_hex"]   as? String ?? unsynced.colorHex
                    unsynced.icon       = row["icon"]        as? String ?? unsynced.icon
                    unsynced.isFavorite = row["is_favorite"] as? Bool   ?? unsynced.isFavorite
                    unsynced.sortOrder  = row["sort_order"]  as? Int    ?? unsynced.sortOrder
                    unsynced.supabaseId = id
                    unsynced.updatedAt  = remoteUpdatedAt
                    unsynced.syncStatus = .synced
                } else {
                    let project = Project(
                        name:       remoteName,
                        colorHex:   row["color_hex"]   as? String ?? "#7BA898",
                        icon:       row["icon"]        as? String ?? "folder",
                        isFavorite: row["is_favorite"] as? Bool   ?? false
                    )
                    project.sortOrder  = row["sort_order"] as? Int ?? 0
                    project.supabaseId = id
                    project.updatedAt  = remoteUpdatedAt
                    project.syncStatus = .synced
                    modelContext.insert(project)
                }
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Labels (LWW)

    private func pullLabelsLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "labels", since: since)
        let local = try modelContext.fetch(FetchDescriptor<TaskLabel>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { l in l.supabaseId.map { ($0, l) } })
        // Secondary lookup: unsynced local records matched by name (handles seed-vs-remote duplicates)
        let localByName = Dictionary(
            local.filter { $0.supabaseId == nil && $0.deletedAt == nil }
                 .map { ($0.name.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])

            if let existing = localById[id] {
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }
                existing.name       = row["name"]        as? String ?? existing.name
                existing.colorHex   = row["color_hex"]   as? String ?? existing.colorHex
                existing.isFavorite = row["is_favorite"] as? Bool   ?? existing.isFavorite
                existing.updatedAt  = remoteUpdatedAt
                existing.syncStatus = .synced
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue }
                let remoteName = row["name"] as? String ?? "Untitled"
                // Merge into an unsynced local record with the same name instead of inserting a duplicate
                if let unsynced = localByName[remoteName.lowercased()] {
                    unsynced.name       = remoteName
                    unsynced.colorHex   = row["color_hex"]   as? String ?? unsynced.colorHex
                    unsynced.isFavorite = row["is_favorite"] as? Bool   ?? unsynced.isFavorite
                    unsynced.supabaseId = id
                    unsynced.updatedAt  = remoteUpdatedAt
                    unsynced.syncStatus = .synced
                } else {
                    let label = TaskLabel(
                        name:       remoteName,
                        colorHex:   row["color_hex"]   as? String ?? "#34C759",
                        isFavorite: row["is_favorite"] as? Bool   ?? false
                    )
                    label.supabaseId = id
                    label.updatedAt  = remoteUpdatedAt
                    label.syncStatus = .synced
                    modelContext.insert(label)
                }
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Tasks (LWW)

    private func pullTasksLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "tasks", since: since)
        let local = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { t in t.supabaseId.map { ($0, t) } })
        let projects = try modelContext.fetch(FetchDescriptor<Project>())
        let projectById = Dictionary(uniqueKeysWithValues: projects.compactMap { p in p.supabaseId.map { ($0, p) } })
        let allLabels = try modelContext.fetch(FetchDescriptor<TaskLabel>())
        let labelBySupabaseId = Dictionary(uniqueKeysWithValues: allLabels.compactMap { l in l.supabaseId.map { ($0, l) } })

        // Batch-fetch all task_labels in one request (avoids N+1)
        let remoteTaskIds = remote.compactMap { $0["id"] as? String }
        let taskLabelMap = try await fetchTaskLabelsBatch(taskIds: remoteTaskIds)

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])
            let remoteLabelIds  = taskLabelMap[id] ?? []

            if let existing = localById[id] {
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }

                existing.title           = row["title"]        as? String ?? existing.title
                existing.taskDescription = row["description"]  as? String ?? existing.taskDescription
                existing.priority        = Priority(rawValue: row["priority"] as? Int ?? 0) ?? existing.priority
                existing.isCompleted     = row["is_completed"] as? Bool ?? existing.isCompleted
                existing.isInbox         = row["is_inbox"]     as? Bool ?? existing.isInbox
                existing.sortOrder       = row["sort_order"]   as? Int  ?? existing.sortOrder
                existing.dueDate         = parseDate(row["due_date"])
                existing.completedAt     = parseDate(row["completed_at"])
                existing.updatedAt       = remoteUpdatedAt
                existing.syncStatus      = .synced
                if let pid = row["project_id"] as? String { existing.project = projectById[pid] }
                applyTaskLabels(task: existing, remoteLabelIds: remoteLabelIds, labelBySupabaseId: labelBySupabaseId)
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue }
                let title    = row["title"]        as? String ?? "Untitled"
                let desc     = row["description"]  as? String ?? ""
                let priority = Priority(rawValue: row["priority"] as? Int ?? 0) ?? .none
                let isInbox  = row["is_inbox"]     as? Bool ?? true
                let task = GawinTask(title: title, taskDescription: desc, dueDate: parseDate(row["due_date"]), priority: priority, isInbox: isInbox)
                task.isCompleted = row["is_completed"] as? Bool ?? false
                task.completedAt = parseDate(row["completed_at"])
                task.sortOrder   = row["sort_order"]   as? Int ?? 0
                task.supabaseId  = id
                task.createdAt   = parseDate(row["created_at"]) ?? .now
                task.updatedAt   = remoteUpdatedAt
                task.syncStatus  = .synced
                if let pid = row["project_id"] as? String { task.project = projectById[pid] }
                modelContext.insert(task)
                applyTaskLabels(task: task, remoteLabelIds: remoteLabelIds, labelBySupabaseId: labelBySupabaseId)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    /// Single batch fetch of all task_label rows for the given task IDs.
    /// Returns [taskId: Set<labelId>].
    private func fetchTaskLabelsBatch(taskIds: [String]) async throws -> [String: Set<String>] {
        guard !taskIds.isEmpty else { return [:] }
        let encoded = taskIds
            .compactMap { $0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) }
            .joined(separator: ",")
        let data = try await request(path: "task_labels?task_id=in.(\(encoded))&deleted_at=is.null", method: "GET")
        let rows = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        var result: [String: Set<String>] = [:]
        for row in rows {
            guard let taskId = row["task_id"] as? String,
                  let labelId = row["label_id"] as? String else { continue }
            result[taskId, default: []].insert(labelId)
        }
        return result
    }

    /// Applies remote label IDs to a task using the pre-fetched label map.
    private func applyTaskLabels(task: GawinTask, remoteLabelIds: Set<String>, labelBySupabaseId: [String: TaskLabel]) {
        let localIds = Set(task.labels.compactMap { $0.supabaseId })
        for labelId in remoteLabelIds where !localIds.contains(labelId) {
            if let label = labelBySupabaseId[labelId] {
                task.labels.append(label)
                appliedRemoteChanges += 1
            }
        }
        task.labels.removeAll { label in
            guard let sid = label.supabaseId else { return false }
            return !remoteLabelIds.contains(sid)
        }
    }

    // MARK: - Repair Orphaned Task-Project Relationships

    /// Detects tasks that lost their project link locally (e.g. after project tombstone + restore)
    /// and batch-fetches their remote project_id to re-link them.
    private func repairOrphanedTaskProjects() async throws {
        let allTasks = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let orphaned = allTasks.filter { $0.project == nil && !$0.isInbox && $0.deletedAt == nil && $0.supabaseId != nil }
        guard !orphaned.isEmpty else { return }

        let orphanedIds = orphaned.compactMap { $0.supabaseId!.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) }
        let idFilter = orphanedIds.joined(separator: ",")
        let data = try await request(path: "tasks?id=in.(\(idFilter))&select=id,project_id&deleted_at=is.null", method: "GET")
        let rows = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []

        let projects = try modelContext.fetch(FetchDescriptor<Project>())
        let projectById = Dictionary(uniqueKeysWithValues: projects.compactMap { p in p.supabaseId.map { ($0, p) } })
        let orphanedById = Dictionary(uniqueKeysWithValues: orphaned.compactMap { t in t.supabaseId.map { ($0, t) } })

        for row in rows {
            guard let id = row["id"] as? String,
                  let pid = row["project_id"] as? String,
                  let project = projectById[pid],
                  let task = orphanedById[id] else { continue }
            task.project = project
            task.isInbox = false
            appliedRemoteChanges += 1
        }
        if !orphaned.isEmpty { try modelContext.save() }
    }

    // MARK: - Pull Subtasks (LWW)

    private func pullSubtasksLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "subtasks", since: since)
        let local = try modelContext.fetch(FetchDescriptor<Subtask>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { s in s.supabaseId.map { ($0, s) } })
        let tasks = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let taskById = Dictionary(uniqueKeysWithValues: tasks.compactMap { t in t.supabaseId.map { ($0, t) } })

        for row in remote {
            guard let id = row["id"] as? String,
                  let taskId = row["task_id"] as? String,
                  let parentTask = taskById[taskId] else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])

            if let existing = localById[id] {
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }
                existing.title       = row["title"]        as? String ?? existing.title
                existing.isCompleted = row["is_completed"] as? Bool   ?? existing.isCompleted
                existing.sortOrder   = row["sort_order"]   as? Int    ?? existing.sortOrder
                existing.task        = parentTask
                existing.updatedAt   = remoteUpdatedAt
                existing.syncStatus  = .synced
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue }
                let subtask = Subtask(title: row["title"] as? String ?? "Untitled", sortOrder: row["sort_order"] as? Int ?? 0)
                subtask.isCompleted = row["is_completed"] as? Bool ?? false
                subtask.supabaseId  = id
                subtask.task        = parentTask
                subtask.updatedAt   = remoteUpdatedAt
                subtask.syncStatus  = .synced
                modelContext.insert(subtask)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Reminders (LWW)

    private func pullRemindersLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "reminders", since: since)
        let local = try modelContext.fetch(FetchDescriptor<Reminder>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { r in r.supabaseId.map { ($0, r) } })
        let tasks = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let taskById = Dictionary(uniqueKeysWithValues: tasks.compactMap { t in t.supabaseId.map { ($0, t) } })

        for row in remote {
            guard let id = row["id"] as? String,
                  let taskId = row["task_id"] as? String,
                  let parentTask = taskById[taskId] else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])

            if let existing = localById[id] {
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }
                existing.date       = parseDate(row["date"]) ?? existing.date
                existing.type       = ReminderType(rawValue: row["type"] as? String ?? "") ?? existing.type
                existing.task       = parentTask
                existing.updatedAt  = remoteUpdatedAt
                existing.syncStatus = .synced
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue }
                let reminder = Reminder(
                    date: parseDate(row["date"]) ?? .now,
                    type: ReminderType(rawValue: row["type"] as? String ?? "") ?? .atTime
                )
                reminder.supabaseId  = id
                reminder.task        = parentTask
                reminder.updatedAt   = remoteUpdatedAt
                reminder.syncStatus  = .synced
                modelContext.insert(reminder)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull RecurringRules (LWW)

    private func pullRecurringRulesLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "recurring_rules", since: since)
        let local = try modelContext.fetch(FetchDescriptor<RecurringRule>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { r in r.supabaseId.map { ($0, r) } })
        let tasks = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let taskById = Dictionary(uniqueKeysWithValues: tasks.compactMap { t in t.supabaseId.map { ($0, t) } })

        for row in remote {
            guard let id = row["id"] as? String,
                  let taskId = row["task_id"] as? String,
                  let parentTask = taskById[taskId] else { continue }
            let remoteUpdatedAt = parseDate(row["updated_at"]) ?? .distantPast
            let remoteDeletedAt = parseDate(row["deleted_at"])
            let daysOfWeek = (row["days_of_week"] as? [Any])?.compactMap { $0 as? Int } ?? []

            if let existing = localById[id] {
                if let remoteDeletedAt, remoteDeletedAt >= (existing.updatedAt ?? .distantPast) {
                    modelContext.delete(existing)
                    appliedRemoteChanges += 1
                    continue
                }
                if existing.syncStatusRaw == SyncStatus.pending.rawValue { continue }
                guard remoteUpdatedAt > (existing.updatedAt ?? .distantPast) else { continue }
                existing.frequency   = RecurrenceFrequency(rawValue: row["frequency"] as? String ?? "") ?? existing.frequency
                existing.interval    = row["interval"] as? Int ?? existing.interval
                existing.daysOfWeek  = daysOfWeek
                existing.endDate     = parseDate(row["end_date"])
                existing.task        = parentTask
                existing.updatedAt   = remoteUpdatedAt
                existing.syncStatus  = .synced
                appliedRemoteChanges += 1
            } else {
                if remoteDeletedAt != nil { continue }
                let rule = RecurringRule(
                    frequency:   RecurrenceFrequency(rawValue: row["frequency"] as? String ?? "") ?? .daily,
                    interval:    row["interval"] as? Int ?? 1,
                    daysOfWeek:  daysOfWeek,
                    endDate:     parseDate(row["end_date"])
                )
                rule.supabaseId  = id
                rule.task        = parentTask
                rule.updatedAt   = remoteUpdatedAt
                rule.syncStatus  = .synced
                modelContext.insert(rule)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Pending

    private func pushPending() async throws {
        try await pushPendingProjects()
        try await pushPendingLabels()
        try await pushPendingTasks()
        try await pushPendingSubtasks()
        try await pushPendingReminders()
        try await pushPendingRecurringRules()
    }

    private func pushPendingProjects() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let projects = try modelContext.fetch(descriptor)
        for project in projects {
            let body: [String: Any] = [
                "name": project.name, "color_hex": project.colorHex, "icon": project.icon,
                "is_favorite": project.isFavorite, "sort_order": project.sortOrder, "user_id": userId,
            ]
            do {
                if let sid = project.supabaseId { try await upsert(table: "projects", id: sid, body: body) }
                else { project.supabaseId = try await insert(table: "projects", body: body) }
                project.syncStatus = .synced
                project.updatedAt  = .now
            } catch {
                project.syncStatus = .failed
                lastError = "Project '\(project.name)': \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    private func pushPendingLabels() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let labels = try modelContext.fetch(descriptor)
        for label in labels {
            let body: [String: Any] = [
                "name": label.name, "color_hex": label.colorHex, "is_favorite": label.isFavorite, "user_id": userId,
            ]
            do {
                if let sid = label.supabaseId { try await upsert(table: "labels", id: sid, body: body) }
                else { label.supabaseId = try await insert(table: "labels", body: body) }
                label.syncStatus = .synced
                label.updatedAt  = .now
            } catch {
                label.syncStatus = .failed
                lastError = "Label '\(label.name)': \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    private func pushPendingTasks() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let tasks = try modelContext.fetch(descriptor)
        for task in tasks {
            var body: [String: Any] = [
                "title": task.title, "description": task.taskDescription,
                "priority": task.priority.rawValue, "is_completed": task.isCompleted,
                "is_inbox": task.isInbox, "sort_order": task.sortOrder,
                "created_at": iso8601(task.createdAt), "user_id": userId,
            ]
            body["due_date"]     = task.dueDate.map { iso8601($0) } ?? NSNull()
            body["completed_at"] = task.completedAt.map { iso8601($0) } ?? NSNull()
            body["project_id"]   = task.project?.supabaseId ?? NSNull()

            do {
                if let sid = task.supabaseId { try await upsert(table: "tasks", id: sid, body: body) }
                else { task.supabaseId = try await insert(table: "tasks", body: body) }
                task.syncStatus = .synced
                task.updatedAt  = .now

                if let taskId = task.supabaseId {
                    try await deleteWhere(table: "task_labels", column: "task_id", value: taskId)
                    for label in task.labels where label.supabaseId != nil {
                        _ = try await insert(table: "task_labels", body: ["task_id": taskId, "label_id": label.supabaseId!])
                    }
                }
            } catch {
                task.syncStatus = .failed
                lastError = "Task '\(task.title)': \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    private func pushPendingSubtasks() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<Subtask>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let subtasks = try modelContext.fetch(descriptor)
        for subtask in subtasks {
            guard let taskSid = subtask.task?.supabaseId else { continue }
            let body: [String: Any] = [
                "title": subtask.title, "is_completed": subtask.isCompleted,
                "sort_order": subtask.sortOrder, "task_id": taskSid, "user_id": userId,
            ]
            do {
                if let sid = subtask.supabaseId { try await upsert(table: "subtasks", id: sid, body: body) }
                else { subtask.supabaseId = try await insert(table: "subtasks", body: body) }
                subtask.syncStatus = .synced
                subtask.updatedAt  = .now
            } catch {
                subtask.syncStatus = .failed
                lastError = "Subtask '\(subtask.title)': \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    private func pushPendingReminders() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let reminders = try modelContext.fetch(descriptor)
        for reminder in reminders {
            guard let taskSid = reminder.task?.supabaseId else { continue }
            let body: [String: Any] = [
                "date": iso8601(reminder.date), "type": reminder.type.rawValue,
                "task_id": taskSid, "user_id": userId,
            ]
            do {
                if let sid = reminder.supabaseId { try await upsert(table: "reminders", id: sid, body: body) }
                else { reminder.supabaseId = try await insert(table: "reminders", body: body) }
                reminder.syncStatus = .synced
                reminder.updatedAt  = .now
            } catch {
                reminder.syncStatus = .failed
                lastError = "Reminder: \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    internal func pushPendingRecurringRules() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let rules = try modelContext.fetch(descriptor)
        for rule in rules {
            guard let taskSid = rule.task?.supabaseId else { continue }
            var body: [String: Any] = [
                "frequency": rule.frequency.rawValue, "interval": rule.interval,
                "days_of_week": rule.daysOfWeek, "task_id": taskSid, "user_id": userId,
            ]
            body["end_date"] = rule.endDate.map { iso8601($0) } ?? NSNull()
            do {
                if let sid = rule.supabaseId {
                    try await upsert(table: "recurring_rules", id: sid, body: body)
                } else {
                    // recurring_rules.task_id is UNIQUE remotely, and tombstones only ever
                    // soft-delete (the row keeps its task_id forever). A blind insert here
                    // collides with any prior row for this task — including stale soft
                    // -deleted ones — as a permanent 409/23505. Upsert on the natural key
                    // (task_id) instead: merges into / resurrects that row rather than
                    // erroring, and clearing deleted_at re-activates a resurrected one.
                    var resurrectingBody = body
                    resurrectingBody["deleted_at"] = NSNull()
                    rule.supabaseId = try await upsertOnConflict(table: "recurring_rules", conflictColumn: "task_id", body: resurrectingBody)
                }
                rule.syncStatus = .synced
                rule.updatedAt  = .now
            } catch {
                rule.syncStatus = .failed
                lastError = "RecurringRule: \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Tombstones (soft-deleted records)

    internal func pushTombstones() async throws {
        // For each soft-deleted entity: skip if never synced (no supabaseId) — keep
        // the local record to avoid silently destroying never-pushed data. Otherwise
        // push the tombstone then hard-delete locally. The `try await` aborts the
        // iteration on remote failure, leaving the local row intact for retry.
        let taskDescriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { $0.deletedAt != nil })
        let tasks = try modelContext.fetch(taskDescriptor)
        for task in tasks {
            guard let sid = task.supabaseId else { continue }
            let tombstone: [String: Any] = ["deleted_at": iso8601(task.deletedAt!)]
            try await upsert(table: "tasks", id: sid, body: tombstone)
            modelContext.delete(task)
        }

        let projectDescriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.deletedAt != nil })
        let projects = try modelContext.fetch(projectDescriptor)
        for project in projects {
            guard let sid = project.supabaseId else { continue }
            try await upsert(table: "projects", id: sid, body: ["deleted_at": iso8601(project.deletedAt!)])
            modelContext.delete(project)
        }

        let labelDescriptor = FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.deletedAt != nil })
        let labels = try modelContext.fetch(labelDescriptor)
        for label in labels {
            guard let sid = label.supabaseId else { continue }
            try await upsert(table: "labels", id: sid, body: ["deleted_at": iso8601(label.deletedAt!)])
            modelContext.delete(label)
        }

        let subtaskDescriptor = FetchDescriptor<Subtask>(predicate: #Predicate { $0.deletedAt != nil })
        let subtasks = try modelContext.fetch(subtaskDescriptor)
        for subtask in subtasks {
            guard let sid = subtask.supabaseId else { continue }
            try await upsert(table: "subtasks", id: sid, body: ["deleted_at": iso8601(subtask.deletedAt!)])
            modelContext.delete(subtask)
        }

        let reminderDescriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.deletedAt != nil })
        let reminders = try modelContext.fetch(reminderDescriptor)
        for reminder in reminders {
            guard let sid = reminder.supabaseId else { continue }
            try await upsert(table: "reminders", id: sid, body: ["deleted_at": iso8601(reminder.deletedAt!)])
            modelContext.delete(reminder)
        }

        let ruleDescriptor = FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.deletedAt != nil })
        let rules = try modelContext.fetch(ruleDescriptor)
        for rule in rules {
            guard let sid = rule.supabaseId else { continue }
            try await upsert(table: "recurring_rules", id: sid, body: ["deleted_at": iso8601(rule.deletedAt!)])
            modelContext.delete(rule)
        }

        try modelContext.save()
    }

    // MARK: - Retry Failed

    func retryFailed() {
        let failed = SyncStatus.failed.rawValue
        let pending = SyncStatus.pending.rawValue
        if let items = try? modelContext.fetch(FetchDescriptor<GawinTask>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<Subtask>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<Reminder>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        try? modelContext.save()
    }

    // MARK: - HTTP Helpers

    private func request(path: String, method: String, body: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        guard let url = URL(string: "\(baseURL)/\(path)") else { throw SyncError.invalidURL }

        // Proactive refresh: if token is close to expiry, refresh before sending
        await refreshTokenIfNeeded()

        var req = buildRequest(url: url, method: method, body: body, headers: headers)
        let (data, response) = try await session.data(for: req)

        // Reactive refresh: on 401, refresh once and retry
        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            let refreshed = await forceRefreshToken()
            if refreshed {
                req = buildRequest(url: url, method: method, body: body, headers: headers)
                let (retryData, retryResponse) = try await session.data(for: req)
                if let retryHttp = retryResponse as? HTTPURLResponse, !(200...299).contains(retryHttp.statusCode) {
                    throw SyncError.serverError(retryHttp.statusCode, String(data: retryData, encoding: .utf8) ?? "Unknown")
                }
                return retryData
            }
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SyncError.serverError(http.statusCode, String(data: data, encoding: .utf8) ?? "Unknown")
        }
        return data
    }

    private func buildRequest(url: URL, method: String, body: Data?, headers: [String: String]) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        let token = KeychainService.load(forKey: KeychainService.accessTokenKey) ?? ""
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        if let body { req.httpBody = body }
        return req
    }

    // MARK: - Token Refresh

    private func refreshTokenIfNeeded() async {
        let expiresAtStr = KeychainService.load(forKey: KeychainService.expiresAtKey) ?? ""
        // If no expiry is stored (legacy session from before this fix), refresh once to populate it.
        guard let expiresAt = AuthStateManager.expiresAtFormatter.date(from: expiresAtStr) else {
            _ = await forceRefreshToken()
            return
        }
        if expiresAt.timeIntervalSinceNow < Self.refreshBuffer {
            _ = await forceRefreshToken()
        }
    }

    @discardableResult
    private func forceRefreshToken() async -> Bool {
        guard let refresh = KeychainService.load(forKey: KeychainService.refreshTokenKey),
              !refresh.isEmpty else { return false }
        do {
            let newSession = try await authService.refreshToken(refresh)
            KeychainService.save(newSession.accessToken,  forKey: KeychainService.accessTokenKey)
            KeychainService.save(newSession.refreshToken, forKey: KeychainService.refreshTokenKey)
            KeychainService.save(AuthStateManager.expiresAtFormatter.string(from: newSession.expiresAt),
                                 forKey: KeychainService.expiresAtKey)
            return true
        } catch {
            return false
        }
    }

    private func insert(table: String, body: [String: Any]) async throws -> String {
        let data = try await request(path: table, method: "POST", body: try JSONSerialization.data(withJSONObject: body))
        guard let id = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first?["id"] as? String else {
            throw SyncError.missingId
        }
        return id
    }

    /// Inserts `body`, merging into the existing row when `conflictColumn` already
    /// has a match (PostgREST `on_conflict` + `resolution=merge-duplicates`). Use
    /// for tables with a UNIQUE constraint on a natural key other than `id`, where
    /// a plain insert would otherwise throw 409 on a pre-existing (or soft-deleted)
    /// row. Returns the resulting row's id so it can be linked locally.
    private func upsertOnConflict(table: String, conflictColumn: String, body: [String: Any]) async throws -> String {
        let encodedColumn = conflictColumn.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? conflictColumn
        let data = try await request(
            path: "\(table)?on_conflict=\(encodedColumn)", method: "POST",
            body: try JSONSerialization.data(withJSONObject: body),
            headers: ["Prefer": "resolution=merge-duplicates,return=representation"]
        )
        guard let id = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first?["id"] as? String else {
            throw SyncError.missingId
        }
        return id
    }

    private func upsert(table: String, id: String, body: [String: Any]) async throws {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? id
        _ = try await request(path: "\(table)?id=eq.\(encodedId)", method: "PATCH", body: try JSONSerialization.data(withJSONObject: body))
    }

    private func fetchSince(table: String, since: Date?) async throws -> [[String: Any]] {
        let encodedUserId = userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? userId
        var path = "\(table)?user_id=eq.\(encodedUserId)&order=updated_at.asc"
        if let since {
            let encodedDate = Self.isoFormatter.string(from: since)
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            path += "&updated_at=gte.\(encodedDate)"
        }
        let data = try await request(path: path, method: "GET")
        return (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
    }

    private func deleteWhere(table: String, column: String, value: String) async throws {
        let encodedValue = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
        _ = try await request(path: "\(table)?\(column)=eq.\(encodedValue)", method: "DELETE")
    }

    // MARK: - Date Helpers

    private func iso8601(_ date: Date) -> String {
        Self.isoFormatter.string(from: date)
    }

    private func parseDate(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        return Self.isoFormatter.date(from: string) ?? Self.isoFormatterBasic.date(from: string)
    }
}

enum SyncError: LocalizedError {
    case invalidURL
    case missingId
    case serverError(Int, String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:                     return "Invalid Supabase URL"
        case .missingId:                      return "Server response missing ID"
        case .serverError(let code, let msg): return "Server error \(code): \(msg)"
        }
    }
}
