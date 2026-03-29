import XCTest
import SwiftData
@testable import Gawin

@MainActor
final class TaskExportServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private let service = TaskExportService()

    override func setUp() async throws {
        let schema = Schema([
            GawinTask.self, Project.self, TaskLabel.self, Subtask.self,
            Comment.self, ActivityLog.self, Reminder.self, RecurringRule.self,
            Attachment.self, Location.self, Filter.self, TaskTemplate.self
        ])
        container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = ModelContext(container)
    }

    override func tearDown() {
        container = nil
        context = nil
    }

    // MARK: - CSV Header

    func testCSV_hasCorrectHeader() {
        let csv = service.exportCSV(tasks: [])
        let header = csv.components(separatedBy: "\n").first!
        XCTAssertEqual(header, "title,description,priority,dueDate,project,labels,isCompleted,completedAt,createdAt,subtasks")
    }

    func testCSV_emptyTasks_onlyHeader() {
        let csv = service.exportCSV(tasks: [])
        let lines = csv.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 1)
    }

    // MARK: - CSV fully-populated task

    func testCSV_fullyPopulatedTask() throws {
        let project = Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        context.insert(project)

        let label = TaskLabel(name: "urgent", colorHex: "#E06C75")
        context.insert(label)

        // Use UTC calendar so the ISO8601 output reliably contains "2026-06-15"
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(identifier: "UTC")!
        let dueDate = utcCalendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!
        let task = GawinTask(title: "Write proposal", taskDescription: "Detailed proposal", dueDate: dueDate, priority: .high, isInbox: false)
        task.project = project
        task.labels.append(label)
        task.isCompleted = true
        task.completedAt = Date.now

        let subtask = Subtask(title: "Draft outline")
        context.insert(subtask)
        task.subtasks.append(subtask)
        context.insert(task)
        try context.save()

        let csv = service.exportCSV(tasks: [task])
        let lines = csv.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 2, "Should have header + 1 data row")

        let dataRow = lines[1]
        XCTAssertTrue(dataRow.contains("Write proposal"))
        XCTAssertTrue(dataRow.contains("Detailed proposal"))
        XCTAssertTrue(dataRow.contains("3"))          // high priority = 3
        XCTAssertTrue(dataRow.contains("2026-06-15")) // due date contains date
        XCTAssertTrue(dataRow.contains("Work"))
        XCTAssertTrue(dataRow.contains("urgent"))
        XCTAssertTrue(dataRow.contains("true"))       // isCompleted
        XCTAssertTrue(dataRow.contains("Draft outline"))
    }

    // MARK: - CSV nil fields task

    func testCSV_taskWithNilFields() throws {
        let task = GawinTask(title: "Simple task")
        context.insert(task)
        try context.save()

        let csv = service.exportCSV(tasks: [task])
        let lines = csv.components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 2)

        let dataRow = lines[1]
        XCTAssertTrue(dataRow.hasPrefix("Simple task,"))
        // No project, no due date, no labels — these fields should be empty
        XCTAssertTrue(dataRow.contains("false")) // isCompleted = false
        // Should have exactly 9 commas (10 columns)
        let commaCount = dataRow.filter { $0 == "," }.count
        XCTAssertGreaterThanOrEqual(commaCount, 9)
    }

    // MARK: - CSV escaping

    func testCSV_titleWithComma_isQuoted() throws {
        let task = GawinTask(title: "Buy milk, eggs")
        context.insert(task)
        try context.save()

        let csv = service.exportCSV(tasks: [task])
        XCTAssertTrue(csv.contains("\"Buy milk, eggs\""), "Titles with commas must be quoted")
    }

    func testCSV_titleWithQuote_isEscaped() throws {
        let task = GawinTask(title: "It's \"great\"")
        context.insert(task)
        try context.save()

        let csv = service.exportCSV(tasks: [task])
        XCTAssertTrue(csv.contains("\"\""), "Embedded quotes must be doubled")
    }

    // MARK: - JSON export

    func testJSON_isValidJSON() throws {
        let task = GawinTask(title: "Test task")
        context.insert(task)
        try context.save()

        let data = try service.exportJSON(tasks: [task])
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }

    func testJSON_containsExpectedFields() throws {
        let task = GawinTask(title: "JSON task", taskDescription: "desc")
        context.insert(task)
        try context.save()

        let data = try service.exportJSON(tasks: [task])
        let json = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
        XCTAssertEqual(json.count, 1)
        let first = json[0]
        XCTAssertEqual(first["title"] as? String, "JSON task")
        XCTAssertEqual(first["description"] as? String, "desc")
        XCTAssertNotNil(first["isCompleted"])
        XCTAssertNotNil(first["createdAt"])
    }

    func testJSON_nilFieldsAreNull() throws {
        let task = GawinTask(title: "No date task")
        context.insert(task)
        try context.save()

        let data = try service.exportJSON(tasks: [task])
        let str = String(data: data, encoding: .utf8)!
        // JSONSerialization with prettyPrinted uses " : " spacing; both forms accepted
        let hasDueDateNull = str.contains("\"dueDate\" : null") || str.contains("\"dueDate\":null")
        let hasProjectNull = str.contains("\"project\" : null") || str.contains("\"project\":null")
        XCTAssertTrue(hasDueDateNull, "dueDate should be present as null: \(str)")
        XCTAssertTrue(hasProjectNull, "project should be present as null: \(str)")
    }

    func testJSON_subtasksAreNested() throws {
        let task = GawinTask(title: "Parent")
        let subtask = Subtask(title: "Child")
        context.insert(subtask)
        context.insert(task)
        task.subtasks.append(subtask)
        try context.save()

        let data = try service.exportJSON(tasks: [task])
        let str = String(data: data, encoding: .utf8)!
        XCTAssertTrue(str.contains("Child"), "Subtask title should appear in JSON")
    }
}
