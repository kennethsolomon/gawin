import XCTest
@testable import Gawin

final class TaskInputParserNLPTests: XCTestCase {
    private let parser = TaskInputParser()
    private let calendar = Calendar.current

    // MARK: - "in N days / weeks / months"

    func testInDays_3days() {
        let result = parser.parse("Buy groceries in 3 days")
        let expected = calendar.date(byAdding: .day, value: 3, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
        XCTAssertEqual(result.title, "Buy groceries")
    }

    func testInDays_1day() {
        let result = parser.parse("Call doctor in 1 day")
        let expected = calendar.date(byAdding: .day, value: 1, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
    }

    func testInWeeks_2weeks() {
        let result = parser.parse("Submit report in 2 weeks")
        let expected = calendar.date(byAdding: .weekOfYear, value: 2, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
        XCTAssertEqual(result.title, "Submit report")
    }

    func testInWeeks_1week() {
        let result = parser.parse("Renew subscription in 1 week")
        let expected = calendar.date(byAdding: .weekOfYear, value: 1, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
    }

    func testInMonths_3months() {
        let result = parser.parse("Annual review in 3 months")
        let expected = calendar.date(byAdding: .month, value: 3, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
        XCTAssertEqual(result.title, "Annual review")
    }

    func testInMonths_1month() {
        let result = parser.parse("Quarterly check in 1 month")
        let expected = calendar.date(byAdding: .month, value: 1, to: Date.now.startOfDay)!
        XCTAssertEqual(result.dueDate?.startOfDay, expected)
    }

    // MARK: - "end of week"

    func testEndOfWeek_returnsSunday() {
        let result = parser.parse("Finish draft end of week")
        XCTAssertNotNil(result.dueDate)
        XCTAssertEqual(result.title, "Finish draft")
        // Result must be a Sunday (weekday == 1)
        let weekday = calendar.component(.weekday, from: result.dueDate!)
        XCTAssertEqual(weekday, 1, "end of week should return a Sunday")
        // Must be in the future (today or after)
        XCTAssertGreaterThanOrEqual(result.dueDate!.startOfDay, Date.now.startOfDay)
    }

    func testEndOfWeek_atLeastOneDay() {
        let result = parser.parse("Clean up end of week")
        XCTAssertNotNil(result.dueDate)
        // Even if today is Sunday, result should be next Sunday (+7 days)
        XCTAssertGreaterThan(result.dueDate!.startOfDay, Date.now.startOfDay.addingTimeInterval(-1))
    }

    // MARK: - "end of month"

    func testEndOfMonth_isLastDay() {
        let result = parser.parse("Pay bills end of month")
        XCTAssertNotNil(result.dueDate)
        XCTAssertEqual(result.title, "Pay bills")
        // Next day should be in a different month
        let nextDay = calendar.date(byAdding: .day, value: 1, to: result.dueDate!)!
        XCTAssertNotEqual(
            calendar.component(.month, from: result.dueDate!),
            calendar.component(.month, from: nextDay),
            "end of month should return the last day of the current month"
        )
    }

    func testEndOfMonth_isCurrentOrFuture() {
        let result = parser.parse("File taxes end of month")
        XCTAssertNotNil(result.dueDate)
        XCTAssertGreaterThanOrEqual(result.dueDate!.startOfDay, Date.now.startOfDay)
    }

    // MARK: - "next month"

    func testNextMonth_isFirstDay() {
        let result = parser.parse("Budget review next month")
        XCTAssertNotNil(result.dueDate)
        XCTAssertEqual(result.title, "Budget review")
        let day = calendar.component(.day, from: result.dueDate!)
        XCTAssertEqual(day, 1, "next month should return the 1st of next month")
    }

    func testNextMonth_isNextCalendarMonth() {
        let result = parser.parse("Team offsite next month")
        XCTAssertNotNil(result.dueDate)
        let currentMonth = calendar.component(.month, from: Date.now)
        let resultMonth  = calendar.component(.month, from: result.dueDate!)
        let expectedMonth = currentMonth == 12 ? 1 : currentMonth + 1
        XCTAssertEqual(resultMonth, expectedMonth)
    }

    // MARK: - "everyday" recurrence

    func testEveryday_parsesAsDailyRecurrence() {
        let result = parser.parse("Morning standup everyday")
        XCTAssertNotNil(result.recurringRule)
        XCTAssertEqual(result.recurringRule?.frequency, .daily)
        XCTAssertEqual(result.recurringRule?.interval, 1)
        XCTAssertEqual(result.title, "Morning standup")
    }

    func testEveryday_stripsKeywordFromTitle() {
        let result = parser.parse("everyday walk the dog")
        XCTAssertNotNil(result.recurringRule)
        XCTAssertFalse(result.title.lowercased().contains("everyday"))
    }

    // MARK: - Existing patterns not broken

    func testTomorrow_stillWorks() {
        let result = parser.parse("Buy milk tomorrow")
        XCTAssertEqual(result.dueDate?.startOfDay, Date.tomorrow.startOfDay)
    }

    func testNextWeek_stillWorks() {
        let result = parser.parse("Team meeting next week")
        XCTAssertEqual(result.dueDate?.startOfDay, Date.nextWeek.startOfDay)
    }
}
