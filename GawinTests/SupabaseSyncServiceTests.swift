import XCTest
import SwiftData
@testable import Gawin

@MainActor
final class SupabaseSyncServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var service: SupabaseSyncService!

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
        // Empty userId — service stays in degraded mode but pushTombstones still runs.
        service = SupabaseSyncService(modelContext: context, userId: "")
    }

    override func tearDown() {
        service = nil
        container = nil
        context = nil
    }

    // MARK: - pushTombstones nil-guard

    func testPushTombstones_unsyncedSoftDeletedTask_isKept() async throws {
        // Task created and soft-deleted before ever syncing — no supabaseId.
        // Must NOT be hard-deleted; we keep it locally so a never-pushed record
        // is never silently destroyed.
        let task = GawinTask(title: "Offline ghost")
        task.deletedAt = .now
        task.supabaseId = nil
        context.insert(task)
        try context.save()

        // With no supabaseId, pushTombstones takes the `continue` branch and never
        // hits the network — so it should not throw. If it does, the test should fail
        // rather than swallow the error.
        try await service.pushTombstones()

        let remaining = try context.fetch(
            FetchDescriptor<GawinTask>(predicate: #Predicate { $0.deletedAt != nil })
        )
        XCTAssertEqual(remaining.count, 1, "Unsynced soft-deleted task must remain in local context")
        XCTAssertEqual(remaining.first?.title, "Offline ghost")
    }

    func testPushTombstones_syncedTaskRemoteFails_isKept() async throws {
        // Task has a supabaseId — pushTombstones will attempt a remote upsert
        // against an unconfigured Supabase (empty baseURL/userId in test bundle).
        // The throw must abort the iteration BEFORE modelContext.delete runs.
        let task = GawinTask(title: "Will fail to push")
        task.deletedAt = .now
        task.supabaseId = "remote-id-123"
        context.insert(task)
        try context.save()

        do {
            try await service.pushTombstones()
            // If somehow upsert succeeded against a missing config, that's also fine —
            // the test below still asserts the no-delete-on-failure semantics.
        } catch {
            // Expected: upsert throws because there's no real backend.
        }

        let remaining = try context.fetch(
            FetchDescriptor<GawinTask>(predicate: #Predicate { $0.deletedAt != nil })
        )
        XCTAssertEqual(
            remaining.count, 1,
            "Synced tombstone whose remote push failed must remain in local context for retry"
        )
    }

    func testPushTombstones_unsyncedSubtask_isKept() async throws {
        let subtask = Subtask(title: "Orphan subtask")
        subtask.deletedAt = .now
        subtask.supabaseId = nil
        context.insert(subtask)
        try context.save()

        try await service.pushTombstones()

        let remaining = try context.fetch(
            FetchDescriptor<Subtask>(predicate: #Predicate { $0.deletedAt != nil })
        )
        XCTAssertEqual(remaining.count, 1)
    }
}
