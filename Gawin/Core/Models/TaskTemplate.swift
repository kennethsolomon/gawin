import Foundation
import SwiftData

@Model
final class TaskTemplate {
    var name: String
    var taskTitle: String
    var taskDescription: String
    var priorityRaw: Int
    var projectName: String?
    var labelNames: [String]
    var createdAt: Date

    var priority: Priority {
        Priority(rawValue: priorityRaw) ?? .none
    }

    init(
        name: String,
        taskTitle: String,
        taskDescription: String = "",
        priority: Priority = .none,
        projectName: String? = nil,
        labelNames: [String] = []
    ) {
        self.name = name
        self.taskTitle = taskTitle
        self.taskDescription = taskDescription
        self.priorityRaw = priority.rawValue
        self.projectName = projectName
        self.labelNames = labelNames
        self.createdAt = .now
    }
}
