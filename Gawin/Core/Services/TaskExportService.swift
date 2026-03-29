import Foundation
import SwiftData

struct TaskExportService {
    // MARK: - CSV

    func exportCSV(tasks: [GawinTask]) -> String {
        let header = "title,description,priority,dueDate,project,labels,isCompleted,completedAt,createdAt,subtasks"
        let rows = tasks.map { csvRow($0) }
        return ([header] + rows).joined(separator: "\n")
    }

    private func csvRow(_ task: GawinTask) -> String {
        let priority = task.priority.rawValue
        let dueDate = task.dueDate.map { iso8601($0) } ?? ""
        let project = task.project?.name ?? ""
        let labels = task.labels.map { $0.name }.joined(separator: "|")
        let completedAt = task.completedAt.map { iso8601($0) } ?? ""
        let subtasks = task.subtasks.map { $0.title }.joined(separator: "|")

        return [
            csvEscape(task.title),
            csvEscape(task.taskDescription),
            "\(priority)",
            dueDate,
            csvEscape(project),
            csvEscape(labels),
            task.isCompleted ? "true" : "false",
            completedAt,
            iso8601(task.createdAt),
            csvEscape(subtasks),
        ].joined(separator: ",")
    }

    private func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    // MARK: - JSON

    func exportJSON(tasks: [GawinTask]) throws -> Data {
        let dicts = tasks.map { jsonDict($0) }
        return try JSONSerialization.data(withJSONObject: dicts, options: [.prettyPrinted, .sortedKeys])
    }

    private func jsonDict(_ task: GawinTask) -> [String: Any] {
        var dict: [String: Any] = [
            "title": task.title,
            "description": task.taskDescription,
            "priority": task.priority.rawValue,
            "isCompleted": task.isCompleted,
            "isInbox": task.isInbox,
            "createdAt": iso8601(task.createdAt),
            "subtasks": task.subtasks.map { ["title": $0.title, "isCompleted": $0.isCompleted] },
            "labels": task.labels.map { $0.name },
        ]
        dict["dueDate"] = task.dueDate.map { iso8601($0) } ?? NSNull()
        dict["completedAt"] = task.completedAt.map { iso8601($0) } ?? NSNull()
        dict["project"] = task.project?.name ?? NSNull()
        return dict
    }

    // MARK: - Write to temp files for sharing

    func writeCSVFile(tasks: [GawinTask]) throws -> URL {
        let csv = exportCSV(tasks: tasks)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("gawin-tasks.csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func writeJSONFile(tasks: [GawinTask]) throws -> URL {
        let data = try exportJSON(tasks: tasks)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("gawin-tasks.json")
        try data.write(to: url, options: .atomic)
        return url
    }

    private func iso8601(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
