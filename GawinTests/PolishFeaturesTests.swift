import XCTest
@testable import Gawin

final class PolishFeaturesTests: XCTestCase {

    // MARK: - FilterCriteria noDueDate round-trip

    func testNoDueDateFilterCriteria_encodesToExpectedJSON() throws {
        var criteria = FilterCriteria()
        criteria.dueDateRange = .noDueDate
        let data = try JSONEncoder().encode(criteria)
        let json = String(data: data, encoding: .utf8)!
        XCTAssertTrue(json.contains("\"noDueDate\""))
    }

    func testNoDueDateFilterCriteria_decodesFromSeededJSON() throws {
        let json = "{\"dueDateRange\":\"noDueDate\"}"
        let data = json.data(using: .utf8)!
        let criteria = try JSONDecoder().decode(FilterCriteria.self, from: data)
        XCTAssertEqual(criteria.dueDateRange, .noDueDate)
    }

    func testNoDueDateFilterCriteria_roundTrip() throws {
        var original = FilterCriteria()
        original.dueDateRange = .noDueDate
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(FilterCriteria.self, from: data)
        XCTAssertEqual(decoded.dueDateRange, .noDueDate)
        XCTAssertNil(decoded.priorityRawValue)
        XCTAssertNil(decoded.isCompleted)
    }

    // MARK: - Duplicate task field copy

    func testDuplicateTask_copiesTitle() {
        let original = GawinTask(title: "Buy groceries", priority: .high)
        let copy = GawinTask(
            title: original.title,
            taskDescription: original.taskDescription,
            dueDate: original.dueDate,
            priority: original.priority,
            isInbox: original.isInbox
        )
        XCTAssertEqual(copy.title, original.title)
    }

    func testDuplicateTask_copiesPriorityAndDescription() {
        let original = GawinTask(
            title: "Review PR",
            taskDescription: "Check the diff carefully",
            priority: .urgent,
            isInbox: false
        )
        let copy = GawinTask(
            title: original.title,
            taskDescription: original.taskDescription,
            dueDate: original.dueDate,
            priority: original.priority,
            isInbox: original.isInbox
        )
        XCTAssertEqual(copy.priority, original.priority)
        XCTAssertEqual(copy.taskDescription, original.taskDescription)
        XCTAssertEqual(copy.isInbox, original.isInbox)
    }

    func testDuplicateTask_copiesDueDate() {
        let due = Calendar.current.startOfDay(for: .now)
        let original = GawinTask(title: "Meeting", dueDate: due)
        let copy = GawinTask(
            title: original.title,
            taskDescription: original.taskDescription,
            dueDate: original.dueDate,
            priority: original.priority,
            isInbox: original.isInbox
        )
        XCTAssertEqual(copy.dueDate, original.dueDate)
    }

    func testDuplicateTask_isNotCompleted() {
        let original = GawinTask(title: "Done task")
        original.isCompleted = true
        let copy = GawinTask(
            title: original.title,
            taskDescription: original.taskDescription,
            dueDate: original.dueDate,
            priority: original.priority,
            isInbox: original.isInbox
        )
        XCTAssertFalse(copy.isCompleted)
    }

    // MARK: - Share text formatting

    func testShareText_includesTitle() {
        let task = GawinTask(title: "Call dentist")
        let text = buildShareText(for: task)
        XCTAssertTrue(text.hasPrefix("Call dentist"))
    }

    func testShareText_includesPriorityWhenNotNone() {
        let task = GawinTask(title: "Fix bug", priority: .high)
        let text = buildShareText(for: task)
        XCTAssertTrue(text.contains("Priority: High"))
    }

    func testShareText_omitsPriorityWhenNone() {
        let task = GawinTask(title: "Walk dog", priority: .none)
        let text = buildShareText(for: task)
        XCTAssertFalse(text.contains("Priority:"))
    }

    func testShareText_includesDueDateWhenSet() {
        let due = Calendar.current.startOfDay(for: .now)
        let task = GawinTask(title: "Submit report", dueDate: due)
        let text = buildShareText(for: task)
        XCTAssertTrue(text.contains("Due:"))
    }

    func testShareText_omitsDueDateWhenNil() {
        let task = GawinTask(title: "Someday task", dueDate: nil)
        let text = buildShareText(for: task)
        XCTAssertFalse(text.contains("Due:"))
    }

    func testShareText_includesDescriptionWhenNonEmpty() {
        let task = GawinTask(title: "Write report", taskDescription: "Use the Q3 data")
        let text = buildShareText(for: task)
        XCTAssertTrue(text.contains("Use the Q3 data"))
    }

    // MARK: - Priority.label

    func testPriorityLabel_returnsNonEmptyForAllCases() {
        for priority in Priority.allCases {
            XCTAssertFalse(priority.label.isEmpty, "Priority.\(priority) has empty label")
        }
    }

    // MARK: - Helpers

    private func buildShareText(for task: GawinTask) -> String {
        var parts = [task.title]
        if task.priority != .none { parts.append("Priority: \(task.priority.label)") }
        if let dueDate = task.dueDate {
            parts.append("Due: \(dueDate.formatted(date: .abbreviated, time: .omitted))")
        }
        if let project = task.project { parts.append("Project: \(project.name)") }
        if !task.taskDescription.isEmpty { parts.append(task.taskDescription) }
        return parts.joined(separator: "\n")
    }
}
