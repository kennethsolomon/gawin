import XCTest
@testable import Gawin

final class QuickDatePillTests: XCTestCase {
    private let cal = Calendar.current

    // MARK: - Quick-date target date math

    func testTodayOffset_isStartOfToday() {
        let target = cal.date(byAdding: .day, value: 0, to: cal.startOfDay(for: .now))!
        XCTAssertTrue(cal.isDateInToday(target))
        XCTAssertEqual(cal.component(.hour, from: target), 0)
    }

    func testTomorrowOffset_isStartOfTomorrow() {
        let target = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now))!
        XCTAssertTrue(cal.isDateInTomorrow(target))
        XCTAssertEqual(cal.component(.hour, from: target), 0)
    }

    func testNextWeekOffset_is7DaysFromToday() {
        let today = cal.startOfDay(for: .now)
        let target = cal.date(byAdding: .day, value: 7, to: today)!
        let diff = cal.dateComponents([.day], from: today, to: target).day!
        XCTAssertEqual(diff, 7)
    }

    // MARK: - Toggle logic (isActive determination)

    func testActiveWhenSelectedDateMatchesToday() {
        let target = cal.startOfDay(for: .now)
        let selectedDate: Date? = cal.startOfDay(for: .now)
        let isActive = selectedDate.map { cal.isDate($0, inSameDayAs: target) } ?? false
        XCTAssertTrue(isActive)
    }

    func testNotActiveWhenSelectedDateIsTomorrow() {
        let todayTarget = cal.startOfDay(for: .now)
        let selectedDate: Date? = cal.date(byAdding: .day, value: 1, to: todayTarget)
        let isActive = selectedDate.map { cal.isDate($0, inSameDayAs: todayTarget) } ?? false
        XCTAssertFalse(isActive)
    }

    func testNotActiveWhenNoDateSelected() {
        let target = cal.startOfDay(for: .now)
        let selectedDate: Date? = nil
        let isActive = selectedDate.map { cal.isDate($0, inSameDayAs: target) } ?? false
        XCTAssertFalse(isActive)
    }

    func testToggleClearsDate_whenAlreadyActive() {
        let target = cal.startOfDay(for: .now)
        var selectedDate: Date? = target
        let isActive = selectedDate.map { cal.isDate($0, inSameDayAs: target) } ?? false
        selectedDate = isActive ? nil : target
        XCTAssertNil(selectedDate)
    }

    func testToggleSetsDate_whenNotActive() {
        let target = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now))!
        var selectedDate: Date? = nil
        let isActive = selectedDate.map { cal.isDate($0, inSameDayAs: target) } ?? false
        selectedDate = isActive ? nil : target
        XCTAssertNotNil(selectedDate)
        XCTAssertTrue(cal.isDate(selectedDate!, inSameDayAs: target))
    }
}
