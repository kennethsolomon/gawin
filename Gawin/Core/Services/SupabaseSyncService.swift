import Foundation
import SwiftData

@Observable @MainActor
final class SupabaseSyncService {
    private let modelContext: ModelContext
    private let baseURL: String
    private let mcpBaseURL: String
    private let apiKey: String
    private let userId: String
    private let session = URLSession.shared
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

    init(modelContext: ModelContext, userId: String = "", accessToken: String = "") {
        self.modelContext = modelContext
        let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        self.baseURL    = "\(url)/rest/v1"
        self.mcpBaseURL = "https://gawin-production.up.railway.app"
        self.apiKey  = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_KEY") as? String ?? ""
        self.userId  = userId.isEmpty ? (KeychainService.load(forKey: KeychainService.userIdKey) ?? "") : userId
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

        // Fetch server time for cursor
        if let url = URL(string: "\(mcpBaseURL)/sync/time") {
            let (data, _) = try await session.data(for: URLRequest(url: url))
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
        try await pullHabitsLWW(since: since)
        try await pullCheckInsLWW(since: since)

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
        try await pushPendingHabits()
        try await pushPendingCheckIns()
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

    private func pushPendingRecurringRules() async throws {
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
                if let sid = rule.supabaseId { try await upsert(table: "recurring_rules", id: sid, body: body) }
                else { rule.supabaseId = try await insert(table: "recurring_rules", body: body) }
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

    private func pushTombstones() async throws {
        // Tasks with deletedAt set — push tombstone then hard-delete locally
        let taskDescriptor = FetchDescriptor<GawinTask>(predicate: #Predicate { $0.deletedAt != nil })
        let tasks = try modelContext.fetch(taskDescriptor)
        for task in tasks {
            if let sid = task.supabaseId {
                let tombstone: [String: Any] = ["deleted_at": iso8601(task.deletedAt!)]
                try await upsert(table: "tasks", id: sid, body: tombstone)
            }
            modelContext.delete(task)
        }

        let projectDescriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.deletedAt != nil })
        let projects = try modelContext.fetch(projectDescriptor)
        for project in projects {
            if let sid = project.supabaseId {
                try await upsert(table: "projects", id: sid, body: ["deleted_at": iso8601(project.deletedAt!)])
            }
            modelContext.delete(project)
        }

        let labelDescriptor = FetchDescriptor<TaskLabel>(predicate: #Predicate { $0.deletedAt != nil })
        let labels = try modelContext.fetch(labelDescriptor)
        for label in labels {
            if let sid = label.supabaseId {
                try await upsert(table: "labels", id: sid, body: ["deleted_at": iso8601(label.deletedAt!)])
            }
            modelContext.delete(label)
        }

        let subtaskDescriptor = FetchDescriptor<Subtask>(predicate: #Predicate { $0.deletedAt != nil })
        let subtasks = try modelContext.fetch(subtaskDescriptor)
        for subtask in subtasks {
            if let sid = subtask.supabaseId {
                try await upsert(table: "subtasks", id: sid, body: ["deleted_at": iso8601(subtask.deletedAt!)])
            }
            modelContext.delete(subtask)
        }

        let reminderDescriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.deletedAt != nil })
        let reminders = try modelContext.fetch(reminderDescriptor)
        for reminder in reminders {
            if let sid = reminder.supabaseId {
                try await upsert(table: "reminders", id: sid, body: ["deleted_at": iso8601(reminder.deletedAt!)])
            }
            modelContext.delete(reminder)
        }

        let ruleDescriptor = FetchDescriptor<RecurringRule>(predicate: #Predicate { $0.deletedAt != nil })
        let rules = try modelContext.fetch(ruleDescriptor)
        for rule in rules {
            if let sid = rule.supabaseId {
                try await upsert(table: "recurring_rules", id: sid, body: ["deleted_at": iso8601(rule.deletedAt!)])
            }
            modelContext.delete(rule)
        }

        let habitDescriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.deletedAt != nil })
        let habits = try modelContext.fetch(habitDescriptor)
        for habit in habits {
            if let sid = habit.supabaseId {
                try await upsert(table: "habits", id: sid, body: ["deleted_at": iso8601(habit.deletedAt!)])
            }
            modelContext.delete(habit)
        }

        let checkInDescriptor = FetchDescriptor<HabitCheckIn>(predicate: #Predicate { $0.deletedAt != nil })
        let checkIns = try modelContext.fetch(checkInDescriptor)
        for checkIn in checkIns {
            if let sid = checkIn.supabaseId {
                try await upsert(table: "habit_check_ins", id: sid, body: ["deleted_at": iso8601(checkIn.deletedAt!)])
            }
            modelContext.delete(checkIn)
        }

        try modelContext.save()
    }

    // MARK: - Habits Sync

    private func pullHabitsLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "habits", since: since)
        let local = try modelContext.fetch(FetchDescriptor<Habit>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { h in h.supabaseId.map { ($0, h) } })

        for record in remote {
            guard let sid = record["id"] as? String else { continue }
            let remoteDeletedAt = (record["deleted_at"] as? String).flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) }

            if let existing = localById[sid] {
                let remoteUpdated = (record["updated_at"] as? String).flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) }
                guard let ru = remoteUpdated, let lu = existing.updatedAt, ru > lu else {
                    if remoteDeletedAt != nil { existing.deletedAt = remoteDeletedAt; existing.syncStatus = .synced }
                    continue
                }
                applyHabitFields(record, to: existing)
                existing.syncStatus = .synced
                appliedRemoteChanges += 1
            } else if remoteDeletedAt == nil {
                let h = Habit(name: record["name"] as? String ?? "")
                applyHabitFields(record, to: h)
                h.supabaseId = sid
                h.syncStatus = .synced
                modelContext.insert(h)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    private func applyHabitFields(_ record: [String: Any], to habit: Habit) {
        habit.name = record["name"] as? String ?? habit.name
        habit.frequencyRaw = record["frequency"] as? String ?? habit.frequencyRaw
        habit.colorHex = record["color_hex"] as? String ?? habit.colorHex
        habit.icon = record["icon"] as? String ?? habit.icon
        habit.cueNote = record["cue_note"] as? String
        habit.rewardNote = record["reward_note"] as? String
        habit.targetCount = record["target_count"] as? Int ?? habit.targetCount
        if let rtStr = record["reminder_time"] as? String {
            habit.reminderTime = Self.isoFormatter.date(from: rtStr) ?? Self.isoFormatterBasic.date(from: rtStr)
        } else {
            habit.reminderTime = nil
        }
        habit.updatedAt = (record["updated_at"] as? String)
            .flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) } ?? .now
    }

    private func pullCheckInsLWW(since: Date?) async throws {
        let remote = try await fetchSince(table: "habit_check_ins", since: since)
        let localAll = try modelContext.fetch(FetchDescriptor<HabitCheckIn>())
        let localById = Dictionary(uniqueKeysWithValues: localAll.compactMap { c in c.supabaseId.map { ($0, c) } })
        let habits = try modelContext.fetch(FetchDescriptor<Habit>())
        let habitsBySid = Dictionary(uniqueKeysWithValues: habits.compactMap { h in h.supabaseId.map { ($0, h) } })

        for record in remote {
            guard let sid = record["id"] as? String,
                  let habitSid = record["habit_id"] as? String,
                  let habit = habitsBySid[habitSid] else { continue }
            let remoteDeletedAt = (record["deleted_at"] as? String).flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) }

            if let existing = localById[sid] {
                if remoteDeletedAt != nil { existing.deletedAt = remoteDeletedAt; existing.syncStatus = .synced; continue }
                let remoteUpdated = (record["updated_at"] as? String).flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) }
                guard let ru = remoteUpdated, let lu = existing.updatedAt, ru > lu else { continue }
                applyCheckInFields(record, to: existing)
                existing.syncStatus = .synced
                appliedRemoteChanges += 1
            } else if remoteDeletedAt == nil {
                let c = HabitCheckIn(date: (record["date"] as? String).flatMap { parseDate($0) } ?? .now)
                applyCheckInFields(record, to: c)
                c.supabaseId = sid
                c.habit = habit
                c.syncStatus = .synced
                modelContext.insert(c)
                appliedRemoteChanges += 1
            }
        }
        try modelContext.save()
    }

    private func applyCheckInFields(_ record: [String: Any], to checkIn: HabitCheckIn) {
        if let dateStr = record["date"] as? String, let d = parseDate(dateStr) { checkIn.date = d }
        checkIn.completedCount = record["completed_count"] as? Int ?? checkIn.completedCount
        checkIn.notes = record["notes"] as? String
        checkIn.updatedAt = (record["updated_at"] as? String)
            .flatMap { Self.isoFormatter.date(from: $0) ?? Self.isoFormatterBasic.date(from: $0) } ?? .now
    }

    private func parseDate(_ str: String) -> Date? {
        // ISO date string "YYYY-MM-DD" → start of day in local calendar
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        return formatter.date(from: str) ?? Self.isoFormatter.date(from: str) ?? Self.isoFormatterBasic.date(from: str)
    }

    private func pushPendingHabits() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let habits = try modelContext.fetch(descriptor)
        for habit in habits {
            var body: [String: Any] = [
                "name": habit.name, "frequency": habit.frequencyRaw,
                "color_hex": habit.colorHex, "icon": habit.icon,
                "target_count": habit.targetCount, "user_id": userId,
                "updated_at": iso8601(.now),
            ]
            body["cue_note"] = habit.cueNote ?? NSNull()
            body["reward_note"] = habit.rewardNote ?? NSNull()
            body["reminder_time"] = habit.reminderTime.map { iso8601($0) } ?? NSNull()
            do {
                if let sid = habit.supabaseId { try await upsert(table: "habits", id: sid, body: body) }
                else { habit.supabaseId = try await insert(table: "habits", body: body) }
                habit.syncStatus = .synced
                habit.updatedAt = .now
            } catch {
                habit.syncStatus = .failed
                lastError = "Habit: \(error.localizedDescription)"
            }
        }
        try modelContext.save()
    }

    private func pushPendingCheckIns() async throws {
        let pending = SyncStatus.pending.rawValue
        let descriptor = FetchDescriptor<HabitCheckIn>(predicate: #Predicate { $0.syncStatusRaw == pending && $0.deletedAt == nil })
        let checkIns = try modelContext.fetch(descriptor)
        for checkIn in checkIns {
            guard let habitSid = checkIn.habit?.supabaseId else { continue }
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd"
            dateFormatter.timeZone = TimeZone.current
            var body: [String: Any] = [
                "habit_id": habitSid, "user_id": userId,
                "date": dateFormatter.string(from: checkIn.date),
                "completed_count": checkIn.completedCount,
                "updated_at": iso8601(.now),
            ]
            body["notes"] = checkIn.notes ?? NSNull()
            do {
                if let sid = checkIn.supabaseId { try await upsert(table: "habit_check_ins", id: sid, body: body) }
                else { checkIn.supabaseId = try await insert(table: "habit_check_ins", body: body) }
                checkIn.syncStatus = .synced
                checkIn.updatedAt = .now
            } catch {
                checkIn.syncStatus = .failed
                lastError = "CheckIn: \(error.localizedDescription)"
            }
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
        if let items = try? modelContext.fetch(FetchDescriptor<Habit>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        if let items = try? modelContext.fetch(FetchDescriptor<HabitCheckIn>(predicate: #Predicate { $0.syncStatusRaw == failed })) {
            items.forEach { $0.syncStatusRaw = pending }
        }
        try? modelContext.save()
    }

    // MARK: - Delete (Tombstone-based)

    func deleteRemoteTask(supabaseId: String) async {
        guard !userId.isEmpty else { return }
        try? await deleteWhere(table: "task_labels", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "subtasks", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "reminders", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "recurring_rules", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "tasks", column: "id", value: supabaseId)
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
