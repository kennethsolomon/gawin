import Foundation
import SwiftData

struct SampleData {
    @MainActor
    static func populate(context: ModelContext) {
        let calendar = Calendar.current

        // Projects
        let work = Project(name: "Work", colorHex: "#FF3B30", icon: "briefcase")
        let personal = Project(name: "Personal", colorHex: "#007AFF", icon: "person")
        let health = Project(name: "Health", colorHex: "#34C759", icon: "heart")
        work.isFavorite = true
        context.insert(work)
        context.insert(personal)
        context.insert(health)

        // Labels
        let urgent = TaskLabel(name: "urgent", colorHex: "#FF3B30", isFavorite: true)
        let errand = TaskLabel(name: "errand", colorHex: "#FF9500")
        let meeting = TaskLabel(name: "meeting", colorHex: "#5856D6")
        let home = TaskLabel(name: "home", colorHex: "#AF52DE")
        context.insert(urgent)
        context.insert(errand)
        context.insert(meeting)
        context.insert(home)

        // Overdue task (yesterday)
        let overdueTask = GawinTask(
            title: "Submit quarterly report",
            taskDescription: "Finalize and submit Q1 report to management",
            dueDate: calendar.date(byAdding: .day, value: -1, to: Date.now.startOfDay),
            priority: .high,
            isInbox: false
        )
        overdueTask.project = work
        overdueTask.labels = [urgent]
        context.insert(overdueTask)

        // Today tasks
        let todayTask1 = GawinTask(
            title: "Review pull requests",
            dueDate: Date.now.startOfDay,
            priority: .high,
            isInbox: false
        )
        todayTask1.project = work
        todayTask1.labels = [meeting]
        context.insert(todayTask1)

        let todayTask2 = GawinTask(
            title: "Buy groceries",
            taskDescription: "Milk, eggs, bread, avocados",
            dueDate: Date.now.startOfDay,
            priority: .medium,
            isInbox: false
        )
        todayTask2.project = personal
        todayTask2.labels = [errand]
        context.insert(todayTask2)

        let todayTask3 = GawinTask(
            title: "Morning run",
            dueDate: Date.now.startOfDay,
            priority: .low,
            isInbox: false
        )
        todayTask3.project = health
        context.insert(todayTask3)

        // Tomorrow tasks
        let tomorrowTask = GawinTask(
            title: "Dentist appointment",
            dueDate: calendar.date(byAdding: .day, value: 1, to: Date.now.startOfDay),
            priority: .medium,
            isInbox: false
        )
        tomorrowTask.project = personal
        context.insert(tomorrowTask)

        // Future tasks
        let futureTask1 = GawinTask(
            title: "Team standup",
            dueDate: calendar.date(byAdding: .day, value: 2, to: Date.now.startOfDay),
            priority: .none,
            isInbox: false
        )
        futureTask1.project = work
        futureTask1.labels = [meeting]
        context.insert(futureTask1)

        let futureTask2 = GawinTask(
            title: "Meal prep for the week",
            dueDate: calendar.date(byAdding: .day, value: 5, to: Date.now.startOfDay),
            priority: .low,
            isInbox: false
        )
        futureTask2.project = health
        futureTask2.labels = [home]
        context.insert(futureTask2)

        // Inbox tasks (unorganized)
        let inbox1 = GawinTask(title: "Look into new project management tools", priority: .none)
        let inbox2 = GawinTask(title: "Call insurance company", priority: .medium)
        let inbox3 = GawinTask(title: "Research vacation destinations", priority: .low)
        context.insert(inbox1)
        context.insert(inbox2)
        context.insert(inbox3)

        // Completed task
        let completedTask = GawinTask(
            title: "Send invoice to client",
            dueDate: Date.now.startOfDay,
            priority: .high,
            isInbox: false
        )
        completedTask.project = work
        completedTask.isCompleted = true
        completedTask.completedAt = .now
        context.insert(completedTask)

        // Recurring task
        let recurringTask = GawinTask(
            title: "Water plants",
            dueDate: Date.now.startOfDay,
            priority: .low,
            isInbox: false
        )
        recurringTask.project = personal
        let rule = RecurringRule(
            frequency: .weekly,
            daysOfWeek: [2, 4, 6] // Mon, Wed, Fri
        )
        recurringTask.recurringRule = rule
        context.insert(recurringTask)
        context.insert(rule)

        // Filters
        let highPriorityFilter = Filter(
            name: "High Priority",
            criteriaJSON: "{\"priorityRawValue\":3}",
            isFavorite: true
        )
        let overdueFilter = Filter(
            name: "Overdue",
            criteriaJSON: "{\"dueDateRange\":\"overdue\"}",
            isFavorite: true
        )
        context.insert(highPriorityFilter)
        context.insert(overdueFilter)
    }
}
