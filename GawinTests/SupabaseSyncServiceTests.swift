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
        // Static mock state must not leak into the next test if a case fails
        // before reaching makeMockedService() (or never calls it at all).
        MockURLProtocol.reset()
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

    // MARK: - pushPendingRecurringRules upsert-on-conflict (409 fix)
    //
    // Bug: recurring_rules.task_id has a plain UNIQUE constraint. A locally
    // recreated RecurringRule (supabaseId == nil, e.g. after remove+re-add of
    // recurrence) was pushed with a blind POST insert, colliding with the still
    // -present remote row for that task_id (tombstones only ever soft-delete
    // remotely) — a permanent 409/23505 "recurring_rules_task_id_key" failure.
    // Fix: push new rules via an upsert keyed on the natural key (task_id) with
    // merge-duplicates resolution and deleted_at: null, so a recreated rule
    // merges into / resurrects any stale row instead of colliding with it.

    private func makeMockedService() -> (SupabaseSyncService, URLSession) {
        MockURLProtocol.reset()
        let mockSession = MockURLProtocol.makeSession()
        let mocked = SupabaseSyncService(
            modelContext: context, userId: "user-123",
            session: mockSession, baseURL: "https://mock.test/rest/v1"
        )
        return (mocked, mockSession)
    }

    private func makeTaskWithPendingNewRule() -> RecurringRule {
        let task = GawinTask(title: "Daily standup")
        task.supabaseId = "task-remote-id"
        let rule = RecurringRule(frequency: .daily, interval: 1, daysOfWeek: [])
        rule.task = task
        task.recurringRule = rule
        context.insert(task)
        context.insert(rule)
        try? context.save()
        return rule
    }

    func testPushPendingRecurringRules_newRule_upsertsOnTaskIdConflictWithMergeAndClearsDeletedAt() async throws {
        let rule = makeTaskWithPendingNewRule()
        let (mocked, _) = makeMockedService()

        MockURLProtocol.handler = { _ in (201, [["id": "resurrected-remote-id"]]) }

        try await mocked.pushPendingRecurringRules()

        let requests = MockURLProtocol.capturedRequests.filter { $0.url.path.contains("recurring_rules") }
        XCTAssertEqual(requests.count, 1, "Expected exactly one request to recurring_rules")
        let req = try XCTUnwrap(requests.first)

        XCTAssertEqual(req.method, "POST")
        XCTAssertEqual(
            req.url.query?.contains("on_conflict=task_id"), true,
            "New-rule push must upsert on the natural key (task_id) — the column the DB actually enforces uniqueness on — not perform a blind insert"
        )
        XCTAssertEqual(
            req.headers["Prefer"]?.contains("resolution=merge-duplicates"), true,
            "Must request merge-on-conflict resolution so a recreated rule merges into any existing remote row for that task instead of erroring 409"
        )
        let body = try XCTUnwrap(req.bodyJSON)
        XCTAssertTrue(
            body.keys.contains("deleted_at") && body["deleted_at"] is NSNull,
            "Must explicitly clear deleted_at so merging into a stale tombstoned row resurrects it as active"
        )
        XCTAssertTrue(
            body.keys.contains("end_date") && body["end_date"] is NSNull,
            "rule.endDate is nil here — end_date must serialize to JSON null, not be omitted from the body"
        )

        XCTAssertEqual(rule.supabaseId, "resurrected-remote-id", "Returned row id must be linked back to the local rule")
        XCTAssertEqual(rule.syncStatus, .synced)
    }

    func testPushPendingRecurringRules_existingRule_stillUsesPatchById() async throws {
        let task = GawinTask(title: "Weekly review")
        task.supabaseId = "task-remote-id-2"
        let rule = RecurringRule(frequency: .weekly, interval: 1, daysOfWeek: [2])
        rule.supabaseId = "already-linked-id"
        rule.task = task
        task.recurringRule = rule
        context.insert(task)
        context.insert(rule)
        try? context.save()

        let (mocked, _) = makeMockedService()
        MockURLProtocol.handler = { _ in (200, [["id": "already-linked-id"]]) }

        try await mocked.pushPendingRecurringRules()

        let requests = MockURLProtocol.capturedRequests.filter { $0.url.path.contains("recurring_rules") }
        let req = try XCTUnwrap(requests.first)

        XCTAssertEqual(req.method, "PATCH", "A rule that already has a supabaseId must update its own row by id, not upsert-on-conflict")
        XCTAssertEqual(req.url.query?.contains("id=eq.already-linked-id"), true)
        XCTAssertEqual(rule.syncStatus, .synced)
    }

    func testPushPendingRecurringRules_newRule_withEndDate_includesEndDateInBody() async throws {
        // Covers the Optional.map { iso8601($0) } closure on rule.endDate — only
        // entered when endDate is non-nil. Without this test that branch is dead.
        let task = GawinTask(title: "Sprint retro")
        task.supabaseId = "task-sprint-id"
        let rule = RecurringRule(frequency: .weekly, interval: 2, daysOfWeek: [5])
        let endDate = Date(timeIntervalSince1970: 1_800_000_000)
        rule.endDate = endDate
        rule.task = task
        task.recurringRule = rule
        context.insert(task)
        context.insert(rule)
        try? context.save()

        let (mocked, _) = makeMockedService()
        MockURLProtocol.handler = { _ in (201, [["id": "sprint-rule-id"]]) }

        try await mocked.pushPendingRecurringRules()

        let req = try XCTUnwrap(
            MockURLProtocol.capturedRequests.first { $0.url.path.contains("recurring_rules") }
        )
        let body = try XCTUnwrap(req.bodyJSON)
        XCTAssertNotNil(body["end_date"] as? String,
            "When endDate is set, end_date in the request body must be an ISO-8601 string, not NSNull")
        XCTAssertEqual(rule.supabaseId, "sprint-rule-id")
        XCTAssertEqual(rule.syncStatus, .synced)
    }

    func testPushPendingRecurringRules_newRule_serverReturnsNoId_marksFailedAndThrows() async throws {
        // Covers the error path inside upsertOnConflict when the server response
        // contains no "id" field — the guard let throws SyncError.missingId, which
        // pushPendingRecurringRules catches and records as syncStatus = .failed.
        let rule = makeTaskWithPendingNewRule()
        let (mocked, _) = makeMockedService()

        // Return a 201 with an empty array — no id key, so the guard let fires.
        MockURLProtocol.handler = { _ in (201, [[String: Any]]()) }

        try await mocked.pushPendingRecurringRules()

        XCTAssertEqual(rule.syncStatus, .failed,
            "When upsertOnConflict cannot find an id in the response it throws missingId; " +
            "pushPendingRecurringRules must catch that and mark the rule .failed for retry")
        XCTAssertNil(rule.supabaseId, "supabaseId must remain nil when the upsert response carried no id")
    }
}
