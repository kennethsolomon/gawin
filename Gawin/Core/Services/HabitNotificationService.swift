import Foundation
import UserNotifications

enum HabitNotificationService {

    static func scheduleReminder(for habit: Habit) {
        guard let reminderTime = habit.reminderTime else { return }
        let center = UNUserNotificationCenter.current()

        let content = UNMutableNotificationContent()
        content.title = habit.name
        content.body = "Time to check in on your habit!"
        content.sound = .default

        let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        let request = UNNotificationRequest(
            identifier: notificationId(for: habit),
            content: content,
            trigger: trigger
        )

        center.add(request)
    }

    static func cancelReminder(for habit: Habit) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationId(for: habit)])
    }

    static func rescheduleAll(habits: [Habit]) {
        let center = UNUserNotificationCenter.current()
        let ids = habits.map { notificationId(for: $0) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        for habit in habits where habit.reminderTime != nil && habit.deletedAt == nil {
            scheduleReminder(for: habit)
        }
    }

    private static func notificationId(for habit: Habit) -> String {
        "habit-\(habit.persistentModelID)"
    }
}
