import Foundation

struct InsightsEngine {

    // MARK: - Streak

    /// Consecutive days ending today with ≥1 completion.
    static func currentStreak(_ tasks: [GawinTask]) -> Int {
        let calendar = Calendar.current
        let completedDays = Set(
            tasks
                .compactMap { $0.completedAt }
                .map { calendar.startOfDay(for: $0) }
        )

        var streak = 0
        var date = calendar.startOfDay(for: .now)

        while completedDays.contains(date) {
            streak += 1
            date = calendar.date(byAdding: .day, value: -1, to: date)!
        }

        return streak
    }

    // MARK: - Weekly Completions

    static func completionsThisWeek(_ tasks: [GawinTask]) -> Int {
        let weekStart = Date.now.startOfWeek
        return tasks.filter {
            guard let completedAt = $0.completedAt else { return false }
            return completedAt >= weekStart
        }.count
    }

    static func completionsLastWeek(_ tasks: [GawinTask]) -> Int {
        let weekStart = Date.now.startOfWeek
        let lastWeekStart = Date.now.startOfLastWeek
        return tasks.filter {
            guard let completedAt = $0.completedAt else { return false }
            return completedAt >= lastWeekStart && completedAt < weekStart
        }.count
    }

    // MARK: - Completion Rate

    /// Of tasks due this week, what percentage are completed.
    static func completionRateThisWeek(_ tasks: [GawinTask]) -> Double {
        let calendar = Calendar.current
        let weekStart = Date.now.startOfWeek
        let weekEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart)!

        let dueThisWeek = tasks.filter {
            guard let dueDate = $0.dueDate else { return false }
            return dueDate >= weekStart && dueDate < weekEnd
        }

        guard !dueThisWeek.isEmpty else { return 0.0 }
        let completed = dueThisWeek.filter { $0.isCompleted }.count
        return Double(completed) / Double(dueThisWeek.count)
    }

    // MARK: - By Project

    struct ProjectStat: Identifiable {
        let id = UUID()
        let name: String
        let colorHex: String
        let completed: Int
        let total: Int

        var completionRate: Double {
            total > 0 ? Double(completed) / Double(total) : 0
        }
    }

    static func byProject(_ tasks: [GawinTask]) -> [ProjectStat] {
        var map: [String: (name: String, colorHex: String, completed: Int, total: Int)] = [:]

        for task in tasks {
            let key = task.project?.name ?? ""
            let name = task.project?.name ?? "No Project"
            let colorHex = task.project?.colorHex ?? "#8E8E93"

            if map[key] == nil {
                map[key] = (name: name, colorHex: colorHex, completed: 0, total: 0)
            }
            map[key]!.total += 1
            if task.isCompleted { map[key]!.completed += 1 }
        }

        return map.values
            .map { ProjectStat(name: $0.name, colorHex: $0.colorHex, completed: $0.completed, total: $0.total) }
            .filter { $0.total > 0 }
            .sorted { $0.completed > $1.completed }
    }

    // MARK: - Busiest Day of Week

    static func busiestDayOfWeek(_ tasks: [GawinTask]) -> (name: String, count: Int)? {
        var dayCounts: [Int: Int] = [:]

        for task in tasks {
            guard let completedAt = task.completedAt else { continue }
            let weekday = Calendar.current.component(.weekday, from: completedAt)
            dayCounts[weekday, default: 0] += 1
        }

        guard let (weekday, count) = dayCounts.max(by: { $0.value < $1.value }) else { return nil }

        let date = Calendar.current.date(from: DateComponents(weekday: weekday))!
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return (name: formatter.string(from: date), count: count)
    }
}
