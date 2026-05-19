import XCTest
import SwiftData
@testable import Gawin

@MainActor
final class AppIntentsTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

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

    // MARK: - Helpers

    private func makeTask(
        title: String = "Test",
        isCompleted: Bool = false,
        isInbox: Bool = true,
        dueDate: Date? = nil,
        deletedAt: Date? = nil
    ) -> GawinTask {
        let t = GawinTask(title: title, dueDate: dueDate, isInbox: isInbox)
        t.isCompleted = isCompleted
        t.deletedAt = deletedAt
        context.insert(t)
        return t
    }

    // MARK: - IntentTaskFilter.activeFetchDescriptor

    func testActiveFetchDescriptor_excludesCompletedAndDeleted() throws {
        let active = makeTask(title: "Active")
        makeTask(title: "Done", isCompleted: true)
        makeTask(title: "Deleted", deletedAt: .now)
        try context.save()

        let results = try context.fetch(IntentTaskFilter.activeFetchDescriptor())
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].title, active.title)
    }

    // MARK: - IntentTaskFilter.activeTasks

    func testActiveTasks_excludesCompleted() {
        let active = makeTask(title: "Active")
        let done = makeTask(title: "Done", isCompleted: true)
        let result = IntentTaskFilter.activeTasks(from: [active, done])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].title, "Active")
    }

    func testActiveTasks_excludesSoftDeleted() {
        let active = makeTask(title: "Active")
        let deleted = makeTask(title: "Deleted", deletedAt: .now)
        let result = IntentTaskFilter.activeTasks(from: [active, deleted])
        XCTAssertEqual(result.count, 1)
    }

    func testActiveTasks_empty() {
        XCTAssertTrue(IntentTaskFilter.activeTasks(from: []).isEmpty)
    }

    // MARK: - IntentTaskFilter.inboxTasks

    func testInboxTasks_returnsOnlyInboxIncomplete() {
        let inbox = makeTask(title: "Inbox", isInbox: true)
        let nonInbox = makeTask(title: "Non-inbox", isInbox: false)
        let done = makeTask(title: "Done inbox", isCompleted: true, isInbox: true)
        let result = IntentTaskFilter.inboxTasks(from: [inbox, nonInbox, done])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].title, "Inbox")
    }

    func testInboxTasks_empty() {
        XCTAssertTrue(IntentTaskFilter.inboxTasks(from: []).isEmpty)
    }

    // MARK: - IntentTaskFilter.overdueTasks

    func testOverdueTasks_pastDueIncomplete_included() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let overdue = makeTask(title: "Overdue", dueDate: yesterday)
        let result = IntentTaskFilter.overdueTasks(from: [overdue])
        XCTAssertEqual(result.count, 1)
    }

    func testOverdueTasks_pastDueCompleted_excluded() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let done = makeTask(title: "Done", isCompleted: true, dueDate: yesterday)
        let result = IntentTaskFilter.overdueTasks(from: [done])
        XCTAssertTrue(result.isEmpty)
    }

    func testOverdueTasks_futureDue_excluded() {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        let future = makeTask(title: "Future", dueDate: tomorrow)
        let result = IntentTaskFilter.overdueTasks(from: [future])
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - IntentTaskFilter.todayTasks

    func testTodayTasks_dueTodayIncomplete_included() {
        let today = Date.now
        let task = makeTask(title: "Today task", dueDate: today)
        let result = IntentTaskFilter.todayTasks(from: [task])
        XCTAssertEqual(result.count, 1)
    }

    func testTodayTasks_dueTodayCompleted_excluded() {
        let today = Date.now
        let done = makeTask(title: "Done today", isCompleted: true, dueDate: today)
        let result = IntentTaskFilter.todayTasks(from: [done])
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - IntentTaskFilter.matchTask

    func testMatchTask_partialMatch_found() {
        let task = makeTask(title: "Buy groceries")
        let result = IntentTaskFilter.matchTask(named: "groceries", in: [task])
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.title, "Buy groceries")
    }

    func testMatchTask_caseInsensitive() {
        let task = makeTask(title: "Buy Groceries")
        let result = IntentTaskFilter.matchTask(named: "buy GROCERIES", in: [task])
        XCTAssertNotNil(result)
    }

    func testMatchTask_completedTask_notMatched() {
        let done = makeTask(title: "Buy groceries", isCompleted: true)
        let result = IntentTaskFilter.matchTask(named: "groceries", in: [done])
        XCTAssertNil(result)
    }

    func testMatchTask_noMatch_returnsNil() {
        let task = makeTask(title: "Buy groceries")
        let result = IntentTaskFilter.matchTask(named: "dentist", in: [task])
        XCTAssertNil(result)
    }

    func testMatchTask_empty_returnsNil() {
        XCTAssertNil(IntentTaskFilter.matchTask(named: "anything", in: []))
    }

    // MARK: - TaskInputParser integration

    func testParser_parsesSmartTokens() {
        let parser = TaskInputParser()
        let parsed = parser.parse("Buy milk #Personal !!2 @shopping")
        XCTAssertEqual(parsed.title, "Buy milk")
        XCTAssertEqual(parsed.projectName, "Personal")
        XCTAssertEqual(parsed.priority, .medium)
        XCTAssertTrue(parsed.labelNames.contains("shopping"))
    }

    func testParser_plainTitle_preserved() {
        let parser = TaskInputParser()
        let parsed = parser.parse("Call dentist")
        XCTAssertEqual(parsed.title, "Call dentist")
        XCTAssertNil(parsed.projectName)
        XCTAssertEqual(parsed.priority, .none)
    }

    // MARK: - PendingActionService

    func test_pendingActionService_isInitiallyEmpty() {
        PendingActionService.shared.reset()
        XCTAssertFalse(PendingActionService.shared.pendingAddTask)
    }

    func test_pendingActionService_setAndConsume() {
        PendingActionService.shared.reset()
        PendingActionService.shared.requestAddTask()
        XCTAssertTrue(PendingActionService.shared.pendingAddTask)

        let firstConsume = PendingActionService.shared.consumePendingAddTask()
        XCTAssertTrue(firstConsume)
        XCTAssertFalse(PendingActionService.shared.pendingAddTask)

        let secondConsume = PendingActionService.shared.consumePendingAddTask()
        XCTAssertFalse(secondConsume)
    }

    // MARK: - QuickAddTaskIntent wiring

    func test_quickAddTaskIntent_setsPendingFlag() async throws {
        PendingActionService.shared.reset()
        _ = try await QuickAddTaskIntent().perform()
        XCTAssertTrue(PendingActionService.shared.pendingAddTask)
        PendingActionService.shared.reset()
    }

    func test_quickAddTaskIntent_postsShowAddTaskNotification() async throws {
        PendingActionService.shared.reset()
        let expectation = XCTNSNotificationExpectation(
            name: .showAddTask,
            object: nil,
            notificationCenter: .default
        )
        _ = try await QuickAddTaskIntent().perform()
        await fulfillment(of: [expectation], timeout: 1.0)
        PendingActionService.shared.reset()
    }
}
