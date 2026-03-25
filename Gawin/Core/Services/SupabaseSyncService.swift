import Foundation
import SwiftData

@Observable @MainActor
final class SupabaseSyncService {
    private let modelContext: ModelContext
    private let baseURL: String
    private let apiKey: String
    private let session = URLSession.shared

    var isSyncing = false
    var lastSyncDate: Date?
    var lastError: String?

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        self.baseURL = "https://hejumcjrxmoovscpnhge.supabase.co/rest/v1"
        self.apiKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImhlanVtY2pyeG1vb3ZzY3BuaGdlIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3NDM5NTEzMywiZXhwIjoyMDg5OTcxMTMzfQ.71e11pm82YqDImHd27pQ9RPrW6h2gTRh_YptJLXJJYg"
    }

    // MARK: - Full Sync

    func syncAll() async {
        guard !isSyncing else { return }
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
        guard !isSyncing else { return }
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

    // MARK: - Push Projects

    private func pushProjects() async throws {
        let descriptor = FetchDescriptor<Project>()
        let projects = try modelContext.fetch(descriptor)

        for project in projects {
            let body: [String: Any] = [
                "name": project.name,
                "color_hex": project.colorHex,
                "icon": project.icon,
                "is_favorite": project.isFavorite,
                "sort_order": project.sortOrder,
            ]

            if let supabaseId = project.supabaseId {
                try await upsert(table: "projects", id: supabaseId, body: body)
            } else {
                let id = try await insert(table: "projects", body: body)
                project.supabaseId = id
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Labels

    private func pushLabels() async throws {
        let descriptor = FetchDescriptor<TaskLabel>()
        let labels = try modelContext.fetch(descriptor)

        for label in labels {
            let body: [String: Any] = [
                "name": label.name,
                "color_hex": label.colorHex,
                "is_favorite": label.isFavorite,
            ]

            if let supabaseId = label.supabaseId {
                try await upsert(table: "labels", id: supabaseId, body: body)
            } else {
                let id = try await insert(table: "labels", body: body)
                label.supabaseId = id
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Tasks

    private func pushTasks() async throws {
        let descriptor = FetchDescriptor<GawinTask>()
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
            ]

            if let dueDate = task.dueDate {
                body["due_date"] = iso8601(dueDate)
            } else {
                body["due_date"] = NSNull()
            }

            if let completedAt = task.completedAt {
                body["completed_at"] = iso8601(completedAt)
            } else {
                body["completed_at"] = NSNull()
            }

            if let projectSupabaseId = task.project?.supabaseId {
                body["project_id"] = projectSupabaseId
            } else {
                body["project_id"] = NSNull()
            }

            if let supabaseId = task.supabaseId {
                try await upsert(table: "tasks", id: supabaseId, body: body)
            } else {
                let id = try await insert(table: "tasks", body: body)
                task.supabaseId = id
            }

            // Push task-label associations
            if let taskId = task.supabaseId {
                try await deleteWhere(table: "task_labels", column: "task_id", value: taskId)
                for label in task.labels where label.supabaseId != nil {
                    let junction: [String: Any] = [
                        "task_id": taskId,
                        "label_id": label.supabaseId!,
                    ]
                    _ = try await insert(table: "task_labels", body: junction)
                }
            }
        }
        try modelContext.save()
    }

    // MARK: - Push Subtasks

    private func pushSubtasks() async throws {
        let descriptor = FetchDescriptor<Subtask>()
        let subtasks = try modelContext.fetch(descriptor)

        for subtask in subtasks {
            guard let taskSupabaseId = subtask.task?.supabaseId else { continue }

            let body: [String: Any] = [
                "title": subtask.title,
                "is_completed": subtask.isCompleted,
                "sort_order": subtask.sortOrder,
                "task_id": taskSupabaseId,
            ]

            if let supabaseId = subtask.supabaseId {
                try await upsert(table: "subtasks", id: supabaseId, body: body)
            } else {
                let id = try await insert(table: "subtasks", body: body)
                subtask.supabaseId = id
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Projects

    private func pullProjects() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "projects")
        let descriptor = FetchDescriptor<Project>()
        let local = try modelContext.fetch(descriptor)
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { p in
            p.supabaseId.map { ($0, p) }
        })

        for row in remote {
            guard let id = row["id"] as? String else { continue }

            if let existing = localById[id] {
                existing.name = row["name"] as? String ?? existing.name
                existing.colorHex = row["color_hex"] as? String ?? existing.colorHex
                existing.icon = row["icon"] as? String ?? existing.icon
                existing.isFavorite = row["is_favorite"] as? Bool ?? existing.isFavorite
                existing.sortOrder = row["sort_order"] as? Int ?? existing.sortOrder
            } else {
                let project = Project(
                    name: row["name"] as? String ?? "Untitled",
                    colorHex: row["color_hex"] as? String ?? "#7BA898",
                    icon: row["icon"] as? String ?? "folder",
                    isFavorite: row["is_favorite"] as? Bool ?? false
                )
                project.sortOrder = row["sort_order"] as? Int ?? 0
                project.supabaseId = id
                modelContext.insert(project)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Labels

    private func pullLabels() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "labels")
        let descriptor = FetchDescriptor<TaskLabel>()
        let local = try modelContext.fetch(descriptor)
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { l in
            l.supabaseId.map { ($0, l) }
        })

        for row in remote {
            guard let id = row["id"] as? String else { continue }

            if let existing = localById[id] {
                existing.name = row["name"] as? String ?? existing.name
                existing.colorHex = row["color_hex"] as? String ?? existing.colorHex
                existing.isFavorite = row["is_favorite"] as? Bool ?? existing.isFavorite
            } else {
                let label = TaskLabel(
                    name: row["name"] as? String ?? "Untitled",
                    colorHex: row["color_hex"] as? String ?? "#34C759",
                    isFavorite: row["is_favorite"] as? Bool ?? false
                )
                label.supabaseId = id
                modelContext.insert(label)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Tasks

    private func pullTasks() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "tasks")
        let descriptor = FetchDescriptor<GawinTask>()
        let local = try modelContext.fetch(descriptor)
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { t in
            t.supabaseId.map { ($0, t) }
        })

        let projectDescriptor = FetchDescriptor<Project>()
        let projects = try modelContext.fetch(projectDescriptor)
        let projectById = Dictionary(uniqueKeysWithValues: projects.compactMap { p in
            p.supabaseId.map { ($0, p) }
        })

        for row in remote {
            guard let id = row["id"] as? String else { continue }

            let title = row["title"] as? String ?? "Untitled"
            let description = row["description"] as? String ?? ""
            let priorityRaw = row["priority"] as? Int ?? 0
            let priority = Priority(rawValue: priorityRaw) ?? .none
            let isCompleted = row["is_completed"] as? Bool ?? false
            let isInbox = row["is_inbox"] as? Bool ?? true
            let sortOrder = row["sort_order"] as? Int ?? 0
            let dueDate = parseDate(row["due_date"])
            let completedAt = parseDate(row["completed_at"])
            let createdAt = parseDate(row["created_at"]) ?? .now
            let projectId = row["project_id"] as? String

            if let existing = localById[id] {
                existing.title = title
                existing.taskDescription = description
                existing.priority = priority
                existing.isCompleted = isCompleted
                existing.isInbox = isInbox
                existing.sortOrder = sortOrder
                existing.dueDate = dueDate
                existing.completedAt = completedAt
                if let pid = projectId { existing.project = projectById[pid] }
            } else {
                let task = GawinTask(
                    title: title,
                    taskDescription: description,
                    dueDate: dueDate,
                    priority: priority,
                    isInbox: isInbox
                )
                task.isCompleted = isCompleted
                task.completedAt = completedAt
                task.sortOrder = sortOrder
                task.supabaseId = id
                task.createdAt = createdAt
                if let pid = projectId { task.project = projectById[pid] }
                modelContext.insert(task)
            }
        }
        try modelContext.save()
    }

    // MARK: - Pull Subtasks

    private func pullSubtasks() async throws {
        let remote: [[String: Any]] = try await fetchAll(table: "subtasks")
        let descriptor = FetchDescriptor<Subtask>()
        let local = try modelContext.fetch(descriptor)
        let localById = Dictionary(uniqueKeysWithValues: local.compactMap { s in
            s.supabaseId.map { ($0, s) }
        })

        let taskDescriptor = FetchDescriptor<GawinTask>()
        let tasks = try modelContext.fetch(taskDescriptor)
        let taskById = Dictionary(uniqueKeysWithValues: tasks.compactMap { t in
            t.supabaseId.map { ($0, t) }
        })

        for row in remote {
            guard let id = row["id"] as? String else { continue }
            guard let taskId = row["task_id"] as? String, let parentTask = taskById[taskId] else { continue }

            let title = row["title"] as? String ?? "Untitled"
            let isCompleted = row["is_completed"] as? Bool ?? false
            let sortOrder = row["sort_order"] as? Int ?? 0

            if let existing = localById[id] {
                existing.title = title
                existing.isCompleted = isCompleted
                existing.sortOrder = sortOrder
                existing.task = parentTask
            } else {
                let subtask = Subtask(title: title, sortOrder: sortOrder)
                subtask.isCompleted = isCompleted
                subtask.supabaseId = id
                subtask.task = parentTask
                modelContext.insert(subtask)
            }
        }
        try modelContext.save()
    }

    // MARK: - HTTP Helpers

    private func request(path: String, method: String, body: Data? = nil, headers: [String: String] = [:]) async throws -> Data {
        guard let url = URL(string: "\(baseURL)/\(path)") else {
            throw SyncError.invalidURL
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")

        for (key, value) in headers {
            req.setValue(value, forHTTPHeaderField: key)
        }

        if let body { req.httpBody = body }

        let (data, response) = try await session.data(for: req)

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw SyncError.serverError(httpResponse.statusCode, message)
        }

        return data
    }

    private func insert(table: String, body: [String: Any]) async throws -> String {
        let jsonData = try JSONSerialization.data(withJSONObject: body)
        let data = try await request(path: table, method: "POST", body: jsonData)
        let results = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        guard let id = results.first?["id"] as? String else {
            throw SyncError.missingId
        }
        return id
    }

    private func upsert(table: String, id: String, body: [String: Any]) async throws {
        let jsonData = try JSONSerialization.data(withJSONObject: body)
        let path = "\(table)?id=eq.\(id)"
        _ = try await request(path: path, method: "PATCH", body: jsonData)
    }

    private func fetchAll(table: String) async throws -> [[String: Any]] {
        let data = try await request(path: table, method: "GET")
        return try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
    }

    private func deleteWhere(table: String, column: String, value: String) async throws {
        let path = "\(table)?\(column)=eq.\(value)"
        _ = try await request(path: path, method: "DELETE")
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
        case .invalidURL: return "Invalid Supabase URL"
        case .missingId: return "Server response missing ID"
        case .serverError(let code, let message): return "Server error \(code): \(message)"
        }
    }
}
