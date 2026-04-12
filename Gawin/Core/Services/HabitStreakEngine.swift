import Foundation

struct HabitStreakEngine {

    // MARK: - Public API

    static func isCompletedToday(checkIns: [Date], today: Date) -> Bool {
        let startOfToday = Calendar.current.startOfDay(for: today)
        return checkIns.contains { Calendar.current.startOfDay(for: $0) == startOfToday }
    }

    static func currentStreak(checkIns: [Date], frequency: HabitFrequency, today: Date) -> Int {
        let periods = completedPeriods(from: checkIns, frequency: frequency)
        guard !periods.isEmpty else { return 0 }

        let currentPeriod = period(for: today, frequency: frequency)
        // Freeze only applies to daily habits (1 missed day allowed per streak run)
        let freezeAllowed = frequency == .daily

        let yesterdayPeriod = previousPeriod(before: currentPeriod, frequency: frequency)
        let todayDone = periods.contains(currentPeriod)
        let yesterdayDone = periods.contains(yesterdayPeriod)

        // If today isn't done and yesterday isn't done either, the streak is lapsed
        if !todayDone && !yesterdayDone {
            return 0
        }

        // Start walking from today if done, otherwise from yesterday (today still open)
        var streak = 0
        var freezeUsed = false
        var cursor = todayDone ? currentPeriod : yesterdayPeriod

        while true {
            if periods.contains(cursor) {
                streak += 1
            } else if freezeAllowed && !freezeUsed {
                freezeUsed = true
            } else {
                break
            }

            cursor = previousPeriod(before: cursor, frequency: frequency)

            if streak > 3650 { break }
        }

        return streak
    }

    static func longestStreak(checkIns: [Date], frequency: HabitFrequency) -> Int {
        guard !checkIns.isEmpty else { return 0 }

        let periods = completedPeriods(from: checkIns, frequency: frequency)
        guard !periods.isEmpty else { return 0 }

        let sorted = periods.sorted()
        var longest = 1
        var current = 1
        var freezeUsed = false

        for i in 1..<sorted.count {
            let prev = sorted[i - 1]
            let curr = sorted[i]
            let expected = nextPeriod(after: prev, frequency: frequency)

            if curr == expected {
                current += 1
                freezeUsed = false // reset freeze on consecutive hit
                longest = max(longest, current)
            } else if frequency == .daily && !freezeUsed && curr == nextPeriod(after: expected, frequency: frequency) {
                // Gap of exactly 1 day — consume freeze
                current += 1
                freezeUsed = true
                longest = max(longest, current)
            } else {
                current = 1
                freezeUsed = false
            }
        }

        return longest
    }

    static func completionRate(checkIns: [Date], frequency: HabitFrequency, since: Date) -> Double {
        let today = Calendar.current.startOfDay(for: Date())
        let start = Calendar.current.startOfDay(for: since)
        let targetPeriods = allPeriods(from: start, through: today, frequency: frequency)
        guard !targetPeriods.isEmpty else { return 0 }

        let completed = completedPeriods(from: checkIns, frequency: frequency)
        let completedInRange = targetPeriods.filter { completed.contains($0) }.count
        return Double(completedInRange) / Double(targetPeriods.count)
    }

    // MARK: - Period Helpers

    /// Returns the canonical period identifier (start of day/week/month) for a given date.
    static func period(for date: Date, frequency: HabitFrequency) -> Date {
        let cal = Calendar.current
        switch frequency {
        case .daily:
            return cal.startOfDay(for: date)
        case .weekly:
            let components = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            return cal.date(from: components) ?? cal.startOfDay(for: date)
        case .monthly:
            let components = cal.dateComponents([.year, .month], from: date)
            return cal.date(from: components) ?? cal.startOfDay(for: date)
        }
    }

    private static func completedPeriods(from checkIns: [Date], frequency: HabitFrequency) -> Set<Date> {
        Set(checkIns.map { period(for: $0, frequency: frequency) })
    }

    private static func previousPeriod(before date: Date, frequency: HabitFrequency) -> Date {
        let cal = Calendar.current
        switch frequency {
        case .daily:
            return cal.date(byAdding: .day, value: -1, to: date)!
        case .weekly:
            return cal.date(byAdding: .weekOfYear, value: -1, to: date)!
        case .monthly:
            return cal.date(byAdding: .month, value: -1, to: date)!
        }
    }

    private static func nextPeriod(after date: Date, frequency: HabitFrequency) -> Date {
        let cal = Calendar.current
        switch frequency {
        case .daily:
            return cal.date(byAdding: .day, value: 1, to: date)!
        case .weekly:
            return cal.date(byAdding: .weekOfYear, value: 1, to: date)!
        case .monthly:
            return cal.date(byAdding: .month, value: 1, to: date)!
        }
    }

    private static func allPeriods(from start: Date, through end: Date, frequency: HabitFrequency) -> [Date] {
        var periods: [Date] = []
        var cursor = period(for: start, frequency: frequency)
        let endPeriod = period(for: end, frequency: frequency)
        while cursor <= endPeriod {
            periods.append(cursor)
            cursor = nextPeriod(after: cursor, frequency: frequency)
        }
        return periods
    }
}
