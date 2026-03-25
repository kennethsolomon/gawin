import Foundation
import SwiftData

@Observable @MainActor
final class SupabaseSyncService {
    private let modelContext: ModelContext
    private let baseURL: String
    private let apiKey: String
    private let accessToken: String
    private let userId: String
    private let session = URLSession.shared

    var isSyncing = false
    var lastSyncDate: Date?
    var lastError: String?

    init(modelContext: ModelContext, userId: String = "", accessToken: String = "") {
        self.modelContext = modelContext
        let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        self.baseURL     = "\(url)/rest/v1"
        self.apiKey      = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_KEY") as? String ?? ""
        self.userId      = userId.isEmpty ? (KeychainService.load(forKey: KeychainService.userIdKey) ?? "") : userId
        self.accessToken = accessToken.isEmpty ? (KeychainService.load(forKey: KeychainService.accessTokenKey) ?? "") : accessToken
    }

    // MARK: - Full Sync

    func syncAll() async {
        guard !isSyncing, !userId.isEmpty else { return }
        isSyncing = true
        lastError = nil

        do {
            try await pushProjects()
            try await pushLabels()
            try await pushTasks()
            try await pushSubtasks()
            try await pullProjects()
            try await pullLabels()
            try await pullTasks()
            try await pullSubtasks()
            lastSyncDate = .now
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
            try await pushProjects()
            try await pushLabels()
            try await pushTasks()
            try await pushSubtasks()
            lastSyncDate = .now
        } catch {
            lastError = error.localizedDescription
        }

        isSyncing = false
    }

    func pullAll() async {
        guard !isSyncing, !userId.isEmpty else { return }
        isSyncing = true
        lastError = nil

        do {
            try await pullProjects()
            try await pullLabels()
            try await pullTasks()
            try await pullSubtasks()
            lastSyncDate = .now
        } catch {
            lastError = error.localizedDescription
        }

        isSyncing = false
    }

    func deleteRemoteTask(supabaseId: String) async {
        guard !userId.isEmpty else { return }
        try? await deleteWhere(table: "task_labels", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "subtasks", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "reminders", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "recurring_rules", column: "task_id", value: supabaseId)
        try? await deleteWhere(table: "tasks", column: "id", value: supabaseId)
    }

    // MARK: - Push Projects

    private func pushProjects() async throws {
        let descriptor = FetchDescriptor<Project>(
            predicate: #Predicate { $0.syncStatusRaw == "pending" }
        )
        let projects = try modelContext.fetch(descriptor)
        for project in projects {
            let body: [String: Any] = [
                "name": project.name,
                "color_hex": project.colorHex,
                "icon": project.icon,
                "is_favorite": project.isFavorite,
                "sort_order": project.sortOrder,
                "user_id": userId,
            ]
            do {
                if let supabaseId = project.supabaseId {
                    try await upsert(table: "projects", id: supabaseId, body: body)
                } else {
                    let id = try await insert(table: "projects", body: body)
                    project.supabaseId = id
                }
                project.syncStatus = .synced
                project.updatedAt  = .now
            } catch {
                project.syncStatus = .failed
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Labels

    private func pushLabels() async throws {
        let descriptor = FetchDescriptor<TaskLabel>(
            predicate: #Predicate { $0.syncStatusRaw == "pending" }
        )
        let labels = try modelContext.fetch(descriptor)
        for label in labels {
            let body: [String: Any] = [
                "name": label.name,
                "color_hex": label.colorHex,
                "is_favorite": label.isFavorite,
                "user_id": userId,
            ]
            do {
                if let supabaseId = label.supabaseId {
                    try await upsert(table: "labels", id: supabaseId, body: body)
                } else {
                    let id = try await insert(table: "labels", body: body)
                    label.supabaseId = id
                }
                label.syncStatus = .synced
                label.updatedAt  = .now
            } catch {
                label.syncStatus = .failed
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Tasks

    private func pushTasks() async throws {
        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate { $0.syncStatusRaw == "pending" }
        )
        let tasks = try modelContext.fetch(descriptor)
        for task in tasks {
            var body: [String: Any] = [
                "title": task.title,
                "description": task.taskDescription,
                "priority": task.priority.rawValue,
                "is_completed": task.isCompleted,
                "is_inbox": task.isInbox,
                "sort_order": task.sortOrder,
                "created_at": iso8601(task.createdAt),
                "user_id": userId,
            ]
            body["due_date"]     = task.dueDate.map { iso8601($0) } ?? NSNull()
            body["completed_at"] = task.completedAt.map { iso8601($0) } ?? NSNull()
            body["project_id"]   = task.project?.supabaseId ?? NSNull()

            do {
                if let supabaseId = task.supabaseId {
                    try await upsert(table: "tasks", id: supabaseId, body: body)
                } else {
                    let id = try await insert(table: "tasks", body: body)
                    task.supabaseId = id
                }
                task.syncStatus = .synced
                task.updatedAt  = .now

                // Push task-label associations
                if let taskId = task.supabaseId {
                    try await deleteWhere(table: "task_labels", column: "task_id", value: taskId)
                    for label in task.labels where label.supabaseId != nil {
                        _ = try? await insert(table: "task_labels", body: [
                            "task_id":  taskId,
                            "label_id": label.supabaseId!,
                        ])
                    }
                }
            } catch {
                task.syncStatus = .failed
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Subtasks

    private func pushSubtasks() async throws {
        let descriptor = FetchDescriptor<Subtask>(
            predicate: #Predicate { $0.syncStatusRaw == "pending" }
        )
        let subtasks = try modelContext.fetch(descriptor)
        for subtask in subtasks {
            guard let taskSupabaseId = subtask.task?.supabaseId else { continue }
            let body: [String: Any] = [
                "title": subtask.title,
                "is_completed": subtask.isCompleted,
                "sort_order": subtask.sortOrder,
                "task_id": taskSupabaseId,
                "user_id": userId,
            ]
            do {
                if let supabaseId = subtask.supabaseId {
                    try await upsert(table: "subtasks", id: supabaseId, body: body)
                } else {
                    let id = try await insert(table: "subtasks", body: body)
                    subtask.supabaseId = id
                }
                subtask.syncStatus = .synced
                subtask.updatedAt  = .now
            } catch {
                subtask.syncStatus = .failed
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Projects

    private func pullProjects() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "projects")
        let local = try modelContext.fetch(FetchDescriptor<Project>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { p in p.supabaseId.map { ($0, p) } })

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            if let existing = localById[id] {
                // Conflict resolution: skip if local changes are pending
                guard existing.syncStatusRaw != SyncStatus.pending.rawValue else { continue }
                existing.name       = row["name"]        as? String ?? existing.name
                existing.colorHex   = row["color_hex"]   as? String ?? existing.colorHex
                existing.icon       = row["icon"]        as? String ?? existing.icon
                existing.isFavorite = row["is_favorite"] as? Bool   ?? existing.isFavorite
                existing.sortOrder  = row["sort_order"]  as? Int    ?? existing.sortOrder
                existing.syncStatus = .synced
            } else {
                let project = Project(
                    name:       row["name"]        as? String ?? "Untitled",
                    colorHex:   row["color_hex"]   as? String ?? "#7BA898",
                    icon:       row["icon"]        as? String ?? "folder",
                    isFavorite: row["is_favorite"] as? Bool   ?? false
                )
                project.sortOrder   = row["sort_order"] as? Int ?? 0
                project.supabaseId  = id
                project.syncStatus  = .synced
                modelContext.insert(project)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Labels

    private func pullLabels() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "labels")
        let local = try modelContext.fetch(FetchDescriptor<TaskLabel>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { l in l.supabaseId.map { ($0, l) } })

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            if let existing = localById[id] {
                guard existing.syncStatusRaw != SyncStatus.pending.rawValue else { continue }
                existing.name       = row["name"]        as? String ?? existing.name
                existing.colorHex   = row["color_hex"]   as? String ?? existing.colorHex
                existing.isFavorite = row["is_favorite"] as? Bool   ?? existing.isFavorite
                existing.syncStatus = .synced
            } else {
                let label = TaskLabel(
                    name:       row["name"]        as? String ?? "Untitled",
                    colorHex:   row["color_hex"]   as? String ?? "#34C759",
                    isFavorite: row["is_favorite"] as? Bool   ?? false
                )
                label.supabaseId  = id
                label.syncStatus  = .synced
                modelContext.insert(label)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Tasks

    private func pullTasks() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "tasks")
        let local = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { t in t.supabaseId.map { ($0, t) } })

        let projects   = try modelContext.fetch(FetchDescriptor<Project>())
        let projectById = Dictionary(uniqueKeysWithValues: projects.compactMap { p in p.supabaseId.map { ($0, p) } })

        for row in remote {
            guard let id = row["id"] as? String else { continue }

            let title       = row["title"]        as? String ?? "Untitled"
            let description = row["description"]  as? String ?? ""
            let priority    = Priority(rawValue: row["priority"] as? Int ?? 0) ?? .none
            let isCompleted = row["is_completed"] as? Bool ?? false
            let isInbox     = row["is_inbox"]     as? Bool ?? true
            let sortOrder   = row["sort_order"]   as? Int  ?? 0
            let dueDate     = parseDate(row["due_date"])
            let completedAt = parseDate(row["completed_at"])
            let createdAt   = parseDate(row["created_at"]) ?? .now
            let projectId   = row["project_id"]   as? String

            if let existing = localById[id] {
                guard existing.syncStatusRaw != SyncStatus.pending.rawValue else { continue }
                existing.title           = title
                existing.taskDescription = description
                existing.priority        = priority
                existing.isCompleted     = isCompleted
                existing.isInbox         = isInbox
                existing.sortOrder       = sortOrder
                existing.dueDate         = dueDate
                existing.completedAt     = completedAt
                existing.syncStatus      = .synced
                if let pid = projectId { existing.project = projectById[pid] }
            } else {
                let task = GawinTask(title: title, taskDescription: description, dueDate: dueDate, priority: priority, isInbox: isInbox)
                task.isCompleted     = isCompleted
                task.completedAt     = completedAt
                task.sortOrder       = sortOrder
                task.supabaseId      = id
                task.createdAt       = createdAt
                task.syncStatus      = .synced
                if let pid = projectId { task.project = projectById[pid] }
                modelContext.insert(task)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Subtasks

    private func pullSubtasks() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "subtasks")
        let local  = try modelContext.fetch(FetchDescriptor<Subtask>())
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { s in s.supabaseId.map { ($0, s) } })

        let tasks  = try modelContext.fetch(FetchDescriptor<GawinTask>())
        let taskById = Dictionary(uniqueKeysWithValues: tasks.compactMap { t in t.supabaseId.map { ($0, t) } })

        for row in remote {
            guard let id = row["id"] as? String,
                  let taskId = row["task_id"] as? String,
                  let parentTask = taskById[taskId] else { continue }

            let title       = row["title"]        as? String ?? "Untitled"
            let isCompleted = row["is_completed"] as? Bool   ?? false
            let sortOrder   = row["sort_order"]   as? Int    ?? 0

            if let existing = localById[id] {
                guard existing.syncStatusRaw != SyncStatus.pending.rawValue else { continue }
                existing.title       = title
                existing.isCompleted = isCompleted
                existing.sortOrder   = sortOrder
                existing.task        = parentTask
                existing.syncStatus  = .synced
            } else {
                let subtask = Subtask(title: title, sortOrder: sortOrder)
                subtask.isCompleted = isCompleted
                subtask.supabaseId  = id
                subtask.task        = parentTask
                subtask.syncStatus  = .synced
                modelContext.insert(subtask)
            }
        }
        try modelContext.save()
    }

    // MARK: - HTTP Helpers

    private func request(path: String, method: String, body: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        guard let url = URL(string: "\(baseURL)/\(path)") else { throw SyncError.invalidURL }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        // Use user JWT when available, fall back to apiKey for anonymous access
        let bearer = accessToken.isEmpty ? apiKey : accessToken
        req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        if let body { req.httpBody = body }

        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw SyncError.serverError(http.statusCode, message)
        }
        return data
    }

    private func insert(table: String, body: [String: Any]) async throws -> String {
        let data = try await request(path: table, method: "POST", body: try JSONSerialization.data(withJSONObject: body))
        guard let id = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first?["id"] as? String else {
            throw SyncError.missingId
        }
        return id
    }

    private func upsert(table: String, id: String, body: [String: Any]) async throws {
        _ = try await request(path: "\(table)?id=eq.\(id)", method: "PATCH", body: try JSONSerialization.data(withJSONObject: body))
    }

    private func fetchAll(table: String) async throws -> [[String: Any]] {
        // Filter by user_id so we only pull our own records
        let path = userId.isEmpty ? table : "\(table)?user_id=eq.\(userId)"
        let data = try await request(path: path, method: "GET")
        return (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
    }

    private func deleteWhere(table: String, column: String, value: String) async throws {
        _ = try await request(path: "\(table)?\(column)=eq.\(value)", method: "DELETE")
    }

    // MARK: - Date Helpers

    private func iso8601(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func parseDate(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)
    }
}

enum SyncError: LocalizedError {
    case invalidURL
    case missingId
    case serverError(Int, String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:                       return "Invalid Supabase URL"
        case .missingId:                        return "Server response missing ID"
        case .serverError(let code, let msg):   return "Server error \(code): \(msg)"
        }
    }
}
