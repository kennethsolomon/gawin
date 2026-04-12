import XCTest
@testable import Gawin

final class HabitStreakEngineTests: XCTestCase {

    // MARK: - Helpers

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func date(daysAgo: Int, from base: Date = Date()) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysAgo, to: base)!)
    }

    private func today() -> Date {
        calendar.startOfDay(for: Date())
    }

    // MARK: - isCompletedToday

    func test_isCompletedToday_true() {
        let checkIns = [today()]
        XCTAssertTrue(HabitStreakEngine.isCompletedToday(checkIns: checkIns, today: today()))
    }

    func test_isCompletedToday_false_emptyList() {
        XCTAssertFalse(HabitStreakEngine.isCompletedToday(checkIns: [], today: today()))
    }

    func test_isCompletedToday_false_onlyYesterday() {
        let checkIns = [date(daysAgo: 1)]
        XCTAssertFalse(HabitStreakEngine.isCompletedToday(checkIns: checkIns, today: today()))
    }

    // MARK: - currentStreak (daily)

    func test_currentStreak_daily_empty_returnsZero() {
        XCTAssertEqual(HabitStreakEngine.currentStreak(checkIns: [], frequency: .daily, today: today()), 0)
    }

    func test_currentStreak_daily_onlyToday_returnsOne() {
        let checkIns = [today()]
        XCTAssertEqual(HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today()), 1)
    }

    func test_currentStreak_daily_consecutiveDays_returnsCount() {
        let checkIns = [today(), date(daysAgo: 1), date(daysAgo: 2), date(daysAgo: 3)]
        XCTAssertEqual(HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today()), 4)
    }

    func test_currentStreak_daily_oneMissIn7Days_doesNotBreak() {
        // Miss day 2, otherwise consecutive for 5 days → streak freeze applies
        let checkIns = [today(), date(daysAgo: 1), date(daysAgo: 3), date(daysAgo: 4), date(daysAgo: 5)]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today())
        XCTAssertEqual(streak, 5)
    }

    func test_currentStreak_daily_twoMissesBreak() {
        // Miss days 2 and 3
        let checkIns = [today(), date(daysAgo: 1), date(daysAgo: 4), date(daysAgo: 5)]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today())
        // Only today + yesterday count; 4 and 5 are on the other side of a 2-day gap
        XCTAssertEqual(streak, 2)
    }

    func test_currentStreak_daily_missedToday_returnsZeroWithNoFreeze() {
        // Last check-in was 2 days ago (missed yesterday AND today)
        let checkIns = [date(daysAgo: 2), date(daysAgo: 3)]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today())
        // 2-day gap breaks streak even with freeze
        XCTAssertEqual(streak, 0)
    }

    func test_currentStreak_daily_missedYesterdayButFreezeApplies() {
        // Today done, yesterday missed (freeze), days 2-4 done → freeze bridges the gap
        let checkIns = [today(), date(daysAgo: 2), date(daysAgo: 3), date(daysAgo: 4)]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .daily, today: today())
        XCTAssertEqual(streak, 4)
    }

    // MARK: - longestStreak (daily)

    func test_longestStreak_daily_empty_returnsZero() {
        XCTAssertEqual(HabitStreakEngine.longestStreak(checkIns: [], frequency: .daily), 0)
    }

    func test_longestStreak_daily_multipleRuns_returnsMax() {
        // Run of 3, gap, run of 5
        let run1 = [date(daysAgo: 20), date(daysAgo: 21), date(daysAgo: 22)]
        let run2 = [date(daysAgo: 5), date(daysAgo: 6), date(daysAgo: 7), date(daysAgo: 8), date(daysAgo: 9)]
        let streak = HabitStreakEngine.longestStreak(checkIns: run1 + run2, frequency: .daily)
        XCTAssertEqual(streak, 5)
    }

    func test_longestStreak_daily_oneMissIn7DaysCountsAsContiguous() {
        // 6 days with one freeze miss → longest = 6
        let checkIns = [date(daysAgo: 0), date(daysAgo: 1), date(daysAgo: 3), date(daysAgo: 4), date(daysAgo: 5), date(daysAgo: 6)]
        let streak = HabitStreakEngine.longestStreak(checkIns: checkIns, frequency: .daily)
        XCTAssertEqual(streak, 6)
    }

    // MARK: - completionRate

    func test_completionRate_allCompleted_returnsOne() {
        let days = (0..<7).map { date(daysAgo: $0) }
        let rate = HabitStreakEngine.completionRate(checkIns: days, frequency: .daily, since: date(daysAgo: 6))
        XCTAssertEqual(rate, 1.0, accuracy: 0.01)
    }

    func test_completionRate_noneCompleted_returnsZero() {
        let rate = HabitStreakEngine.completionRate(checkIns: [], frequency: .daily, since: date(daysAgo: 6))
        XCTAssertEqual(rate, 0.0, accuracy: 0.01)
    }

    func test_completionRate_halfCompleted() {
        let days = [date(daysAgo: 0), date(daysAgo: 2), date(daysAgo: 4), date(daysAgo: 6)]
        // 4 of 7 target days
        let rate = HabitStreakEngine.completionRate(checkIns: days, frequency: .daily, since: date(daysAgo: 6))
        XCTAssertEqual(rate, 4.0 / 7.0, accuracy: 0.01)
    }

    // MARK: - Weekly frequency

    func test_currentStreak_weekly_twoConsecutiveWeeks() {
        // One check-in this week, one last week
        let thisWeek = date(daysAgo: 0)
        let lastWeek = date(daysAgo: 7)
        let checkIns = [thisWeek, lastWeek]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .weekly, today: today())
        XCTAssertEqual(streak, 2)
    }

    func test_currentStreak_weekly_gapBreaks() {
        // Check-in this week, missing last week entirely, then done 2 weeks ago → strict, no freeze for weekly
        let checkIns = [date(daysAgo: 0), date(daysAgo: 14)]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .weekly, today: today())
        // Strict consecutive: last week missed → streak = 1 (only current week)
        XCTAssertEqual(streak, 1)
    }

    // MARK: - Monthly frequency

    func test_currentStreak_monthly_twoConsecutiveMonths() {
        let thisMonth = date(daysAgo: 0)
        let lastMonth = date(daysAgo: 32)
        let checkIns = [thisMonth, lastMonth]
        let streak = HabitStreakEngine.currentStreak(checkIns: checkIns, frequency: .monthly, today: today())
        XCTAssertEqual(streak, 2)
    }
}
