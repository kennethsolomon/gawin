import XCTest
import SwiftData
@testable import Gawin

@MainActor
final class LocalDataWipeServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() async throws {
        container = try ModelContainer(
            for: SharedModelContainer.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = ModelContext(container)
    }

    override func tearDown() {
        container = nil
        context = nil
    }

    func test_wipeAll_removesAllSyncedEntities() throws {
        let project = Project(name: "Test", colorHex: "#000")
        let label = TaskLabel(name: "test", colorHex: "#000")
        let task = GawinTask(title: "Test task")
        task.project = project
        let subtask = Subtask(title: "Sub")
        subtask.task = task
        let reminder = Reminder(date: .now, type: .atTime)
        reminder.task = task
        let rule = RecurringRule(frequency: .daily, interval: 1)
        rule.task = task

        context.insert(project)
        context.insert(label)
        context.insert(task)
        context.insert(subtask)
        context.insert(reminder)
        context.insert(rule)
        try context.save()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<GawinTask>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Project>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TaskLabel>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Subtask>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Reminder>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RecurringRule>()), 1)

        LocalDataWipeService.wipeAll(context: context)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<GawinTask>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Project>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TaskLabel>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Subtask>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Reminder>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RecurringRule>()), 0)
    }

    func test_wipeAll_removesNonSyncedEntities() throws {
        let filter = Filter(name: "x", criteriaJSON: "{}", sortOrder: 0)
        let template = TaskTemplate(name: "tpl", taskTitle: "t")
        context.insert(filter)
        context.insert(template)
        try context.save()

        LocalDataWipeService.wipeAll(context: context)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Filter>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TaskTemplate>()), 0)
    }

    func test_wipeAll_hardDeletes_doesNotLeaveTombstones() throws {
        let task = GawinTask(title: "soft-deleted already")
        task.deletedAt = .now
        context.insert(task)
        try context.save()

        LocalDataWipeService.wipeAll(context: context)

        let all = try context.fetch(FetchDescriptor<GawinTask>())
        XCTAssertTrue(all.isEmpty, "Wipe must hard-delete, not soft-delete — found \(all.count) rows")
    }

    func test_wipeAll_emptyDatabase_doesNotThrow() {
        XCTAssertNoThrow(LocalDataWipeService.wipeAll(context: context))
    }
}
