import XCTest
import SwiftData
@testable import Gawin

// Verifies SearchView's @Query predicate excludes soft-deleted tasks at the DB layer
// (CLAUDE.md sync-safety rule #1). We can't instantiate the SwiftUI @Query directly
// in tests, so we exercise the same FetchDescriptor predicate.
@MainActor
final class SearchViewQueryTests: XCTestCase {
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

    func testSearchView_predicate_excludesTombstones() throws {
        let live1 = GawinTask(title: "Buy milk")
        let tombstoned = GawinTask(title: "Pay bills")
        tombstoned.deletedAt = .now
        let live2 = GawinTask(title: "Walk the dog")
        context.insert(live1)
        context.insert(tombstoned)
        context.insert(live2)
        try context.save()

        // Mirrors the @Query predicate in SearchView.swift.
        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate { $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let results = try context.fetch(descriptor)

        XCTAssertEqual(results.count, 2)
        XCTAssertFalse(results.contains { $0.title == "Pay bills" })
        XCTAssertTrue(results.contains { $0.title == "Buy milk" })
        XCTAssertTrue(results.contains { $0.title == "Walk the dog" })
    }
}
