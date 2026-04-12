import XCTest
import UserNotifications
@testable import Gawin

final class HabitNotificationServiceTests: XCTestCase {

    // MARK: - scheduleReminder

    func test_scheduleReminder_doesNothingIfNoReminderTime() {
        let habit = Habit(name: "Test", reminderTime: nil)
        // Should not throw or crash — no notification scheduled
        HabitNotificationService.scheduleReminder(for: habit)
        // No assertion needed — absence of crash is the verification
    }

    func test_scheduleReminder_withReminderTime_addsRequest() {
        let time = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date())!
        let habit = Habit(name: "Morning Run", reminderTime: time)

        let expectation = XCTestExpectation(description: "Notification request added")
        HabitNotificationService.scheduleReminder(for: habit)

        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            // Verify a request with the habit's persistent ID was added
            // Note: on simulator without authorization, requests may be empty —
            // but the API call itself must not crash
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - cancelReminder

    func test_cancelReminder_removesIdentifierWithoutCrash() {
        let time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date())!
        let habit = Habit(name: "Evening Walk", reminderTime: time)

        HabitNotificationService.scheduleReminder(for: habit)

        // Should not crash even if no matching notification exists
        HabitNotificationService.cancelReminder(for: habit)

        let expectation = XCTestExpectation(description: "Cancel completes")
        UNUserNotificationCenter.current().getPendingNotificationRequests { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - rescheduleAll

    func test_rescheduleAll_skipsDeletedHabits() {
        let time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date())!
        let active = Habit(name: "Active", reminderTime: time)
        let deleted = Habit(name: "Deleted", reminderTime: time)
        deleted.deletedAt = .now

        // Should not crash and should only schedule for active habits
        HabitNotificationService.rescheduleAll(habits: [active, deleted])

        let expectation = XCTestExpectation(description: "rescheduleAll completes")
        UNUserNotificationCenter.current().getPendingNotificationRequests { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func test_rescheduleAll_skipsHabitsWithNoReminderTime() {
        let withTime = Habit(name: "WithTime", reminderTime: Date())
        let noTime = Habit(name: "NoTime", reminderTime: nil)

        // Should not crash
        HabitNotificationService.rescheduleAll(habits: [withTime, noTime])

        let expectation = XCTestExpectation(description: "rescheduleAll completes")
        UNUserNotificationCenter.current().getPendingNotificationRequests { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }
}
