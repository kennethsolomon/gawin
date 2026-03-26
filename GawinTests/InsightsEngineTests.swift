import XCTest
import SwiftData
@testable import Gawin

@MainActor
final class InsightsEngineTests: XCTestCase {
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

    private func makeTask(completedAt: Date? = nil, dueDate: Date? = nil, isCompleted: Bool = false) -> GawinTask {
        let t = GawinTask(title: "Test", dueDate: dueDate)
        t.isCompleted = isCompleted
        t.completedAt = completedAt
        context.insert(t)
        return t
    }

    // MARK: - currentStreak

    func testCurrentStreak_empty_returnsZero() {
        XCTAssertEqual(InsightsEngine.currentStreak([]), 0)
    }

    func testCurrentStreak_onlyToday_returnsOne() {
        let t = makeTask(completedAt: .now, isCompleted: true)
        XCTAssertEqual(InsightsEngine.currentStreak([t]), 1)
    }

    func testCurrentStreak_todayAndYesterday_returnsTwo() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let t1 = makeTask(completedAt: .now, isCompleted: true)
        let t2 = makeTask(completedAt: yesterday, isCompleted: true)
        XCTAssertEqual(InsightsEngine.currentStreak([t1, t2]), 2)
    }

    func testCurrentStreak_gapYesterday_returnsZero() {
        let twoDaysAgo = Calendar.current.date(byAdding: .day, value: -2, to: .now)!
        let t = makeTask(completedAt: twoDaysAgo, isCompleted: true)
        XCTAssertEqual(InsightsEngine.currentStreak([t]), 0)
    }

    func testCurrentStreak_multipleCompletionsToday_countsOnce() {
        let t1 = makeTask(completedAt: .now, isCompleted: true)
        let t2 = makeTask(completedAt: .now, isCompleted: true)
        XCTAssertEqual(InsightsEngine.currentStreak([t1, t2]), 1)
    }

    // MARK: - completionsThisWeek

    func testCompletionsThisWeek_empty_returnsZero() {
        XCTAssertEqual(InsightsEngine.completionsThisWeek([]), 0)
    }

    func testCompletionsThisWeek_completedToday_returnsOne() {
        let t = makeTask(completedAt: .now, isCompleted: true)
        XCTAssertEqual(InsightsEngine.completionsThisWeek([t]), 1)
    }

    func testCompletionsThisWeek_noCompletedAt_returnsZero() {
        let t = makeTask()
        XCTAssertEqual(InsightsEngine.completionsThisWeek([t]), 0)
    }

    func testCompletionsThisWeek_completedLastWeek_returnsZero() {
        let lastWeekDate = Date.now.startOfLastWeek
        let t = makeTask(completedAt: lastWeekDate, isCompleted: true)
        XCTAssertEqual(InsightsEngine.completionsThisWeek([t]), 0)
    }

    // MARK: - completionsLastWeek

    func testCompletionsLastWeek_empty_returnsZero() {
        XCTAssertEqual(InsightsEngine.completionsLastWeek([]), 0)
    }

    func testCompletionsLastWeek_completedMidLastWeek_returnsOne() {
        let midLastWeek = Calendar.current.date(byAdding: .day, value: 3, to: Date.now.startOfLastWeek)!
        let t = makeTask(completedAt: midLastWeek, isCompleted: true)
        XCTAssertEqual(InsightsEngine.completionsLastWeek([t]), 1)
    }

    func testCompletionsLastWeek_completedThisWeek_returnsZero() {
        let t = makeTask(completedAt: .now, isCompleted: true)
        XCTAssertEqual(InsightsEngine.completionsLastWeek([t]), 0)
    }

    // MARK: - completionRateThisWeek

    func testCompletionRateThisWeek_noTasksDue_returnsZero() {
        XCTAssertEqual(InsightsEngine.completionRateThisWeek([]), 0.0)
    }

    func testCompletionRateThisWeek_allCompleted_returnsOne() {
        let dueThisWeek = Calendar.current.date(byAdding: .day, value: 1, to: Date.now.startOfWeek)!
        let t = makeTask(completedAt: .now, dueDate: dueThisWeek, isCompleted: true)
        XCTAssertEqual(InsightsEngine.completionRateThisWeek([t]), 1.0)
    }

    func testCompletionRateThisWeek_halfCompleted_returnsHalf() {
        let dueThisWeek = Calendar.current.date(byAdding: .day, value: 1, to: Date.now.startOfWeek)!
        let t1 = makeTask(completedAt: .now, dueDate: dueThisWeek, isCompleted: true)
        let t2 = makeTask(dueDate: dueThisWeek, isCompleted: false)
        XCTAssertEqual(InsightsEngine.completionRateThisWeek([t1, t2]), 0.5)
    }

    func testCompletionRateThisWeek_dueLastWeek_notCounted() {
        let lastWeekDate = Date.now.startOfLastWeek
        let t = makeTask(dueDate: lastWeekDate, isCompleted: false)
        XCTAssertEqual(InsightsEngine.completionRateThisWeek([t]), 0.0)
    }

    // MARK: - byProject

    func testByProject_empty_returnsEmpty() {
        XCTAssertTrue(InsightsEngine.byProject([]).isEmpty)
    }

    func testByProject_noProject_groupedAsNoProject() {
        let t1 = makeTask(isCompleted: true)
        let t2 = makeTask()
        let stats = InsightsEngine.byProject([t1, t2])
        XCTAssertEqual(stats.count, 1)
        XCTAssertEqual(stats[0].name, "No Project")
        XCTAssertEqual(stats[0].total, 2)
        XCTAssertEqual(stats[0].completed, 1)
    }

    func testByProject_sortedByCompletedDescending() {
        let proj = Project(name: "Work")
        context.insert(proj)

        let t1 = makeTask(isCompleted: true) // No project: 1 completed
        let t2 = GawinTask(title: "Work 1")
        t2.isCompleted = true
        t2.project = proj
        context.insert(t2)
        let t3 = GawinTask(title: "Work 2")
        t3.isCompleted = true
        t3.project = proj
        context.insert(t3)

        let stats = InsightsEngine.byProject([t1, t2, t3])
        XCTAssertEqual(stats.first?.name, "Work") // 2 completed vs 1
    }

    func testByProject_completionRate() {
        let t1 = makeTask(isCompleted: true)
        let t2 = makeTask()
        let stats = InsightsEngine.byProject([t1, t2])
        XCTAssertEqual(stats[0].completionRate, 0.5)
    }

    // MARK: - busiestDayOfWeek

    func testBusiestDayOfWeek_empty_returnsNil() {
        XCTAssertNil(InsightsEngine.busiestDayOfWeek([]))
    }

    func testBusiestDayOfWeek_noCompletedAt_returnsNil() {
        let t = makeTask()
        XCTAssertNil(InsightsEngine.busiestDayOfWeek([t]))
    }

    func testBusiestDayOfWeek_twoOnSameDay_countIsTwo() {
        let t1 = makeTask(completedAt: .now, isCompleted: true)
        let t2 = makeTask(completedAt: .now, isCompleted: true)
        let result = InsightsEngine.busiestDayOfWeek([t1, t2])
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.count, 2)
    }

    func testBusiestDayOfWeek_returnsMonday() {
        var comps = DateComponents()
        comps.weekday = 2 // Monday
        comps.hour = 12
        let monday = Calendar.current.nextDate(after: .now, matching: comps, matchingPolicy: .nextTime)!
        let t = makeTask(completedAt: monday, isCompleted: true)
        let result = InsightsEngine.busiestDayOfWeek([t])
        XCTAssertEqual(result?.name, "Monday")
    }
}
