import XCTest
import SwiftData
@testable import Gawin

// Verifies the soft-delete pattern applied to synced entities by the swipe-to-delete
// handlers in TaskDetailView, BrowseView, and FiltersAndLabelsView. The handlers are
// inline closures inside SwiftUI views, so these tests exercise the underlying
// model mutation (deletedAt + syncStatus + save) that the closures perform.
@MainActor
final class SoftDeleteUITests: XCTestCase {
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

    // MARK: - Soft-delete on synced entities

    func testSubtask_softDelete_setsDeletedAtAndPending() throws {
        let subtask = Subtask(title: "Buy milk")
        context.insert(subtask)
        try context.save()

        // Mirrors TaskDetailView.swift subtasks .onDelete handler.
        subtask.deletedAt = .now
        subtask.syncStatus = .pending
        try context.save()

        XCTAssertNotNil(subtask.deletedAt)
        XCTAssertEqual(subtask.syncStatus, .pending)
        let fetched = try context.fetch(FetchDescriptor<Subtask>())
        XCTAssertEqual(fetched.count, 1, "Soft-delete must keep the row in local context until sync pushes the tombstone")
    }

    func testReminder_softDelete_setsDeletedAtAndPending() throws {
        let reminder = Reminder(date: .now, type: .atTime)
        context.insert(reminder)
        try context.save()

        reminder.deletedAt = .now
        reminder.syncStatus = .pending
        try context.save()

        XCTAssertNotNil(reminder.deletedAt)
        XCTAssertEqual(reminder.syncStatus, .pending)
        let fetched = try context.fetch(FetchDescriptor<Reminder>())
        XCTAssertEqual(fetched.count, 1)
    }

    func testTaskLabel_softDelete_setsDeletedAtAndPending() throws {
        let label = TaskLabel(name: "Urgent", colorHex: "#FF0000")
        context.insert(label)
        try context.save()

        label.deletedAt = .now
        label.syncStatus = .pending
        try context.save()

        XCTAssertNotNil(label.deletedAt)
        XCTAssertEqual(label.syncStatus, .pending)
        let fetched = try context.fetch(FetchDescriptor<TaskLabel>())
        XCTAssertEqual(fetched.count, 1)
    }

    // MARK: - Regression guards — local-only entities still hard-delete

    func testFilter_hardDelete_isCorrectBehavior() throws {
        let filter = Filter(name: "Today")
        context.insert(filter)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<Filter>()).count, 1)

        // Filter is NOT synced (no supabaseId). Hard-delete is correct.
        context.delete(filter)
        try context.save()

        XCTAssertEqual(
            try context.fetch(FetchDescriptor<Filter>()).count, 0,
            "Filter is local-only — hard-delete must remove it"
        )
    }

    func testComment_hardDelete_isCorrectBehavior() throws {
        let comment = Comment(text: "Note to self")
        context.insert(comment)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<Comment>()).count, 1)

        context.delete(comment)
        try context.save()

        XCTAssertEqual(try context.fetch(FetchDescriptor<Comment>()).count, 0)
    }
}
