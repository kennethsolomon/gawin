import Foundation

struct RecurrenceEngine {
    func nextOccurrence(rule: RecurringRule, after date: Date) -> Date? {
        let calendar = Calendar.current

        if let endDate = rule.endDate, date >= endDate {
            return nil
        }

        switch rule.frequency {
        case .daily:
            return calendar.date(byAdding: .day, value: rule.interval, to: date)

        case .weekly:
            if rule.daysOfWeek.isEmpty {
                return calendar.date(byAdding: .weekOfYear, value: rule.interval, to: date)
            }
            return nextWeekdayOccurrence(after: date, weekdays: rule.daysOfWeek, interval: rule.interval)

        case .monthly:
            return calendar.date(byAdding: .month, value: rule.interval, to: date)

        case .yearly:
            return calendar.date(byAdding: .year, value: rule.interval, to: date)
        }
    }

    func occurrences(rule: RecurringRule, in range: DateInterval) -> [Date] {
        var results: [Date] = []
        var current = range.start

        // Find first occurrence at or after range start
        while current < range.end {
            if let next = nextOccurrence(rule: rule, after: current) {
                if next >= range.end { break }
                if next >= range.start {
                    results.append(next)
                }
                current = next
            } else {
                break
            }
        }

        return results
    }

    private func nextWeekdayOccurrence(after date: Date, weekdays: [Int], interval: Int) -> Date? {
        let calendar = Calendar.current
        let currentWeekday = calendar.component(.weekday, from: date)
        let sorted = weekdays.sorted()

        // Find next weekday strictly after today's weekday in the same week
        for wd in sorted {
            if wd > currentWeekday {
                let daysToAdd = wd - currentWeekday
                if let next = calendar.date(byAdding: .day, value: daysToAdd, to: date.startOfDay) {
                    return next
                }
            }
        }

        // No more days this week — jump to first day of the pattern, `interval` weeks ahead
        guard let firstDay = sorted.first else { return nil }
        let daysUntilEndOfWeek = 7 - currentWeekday
        let daysToFirstDay = daysUntilEndOfWeek + firstDay + (interval - 1) * 7
        return calendar.date(byAdding: .day, value: daysToFirstDay, to: date.startOfDay)
    }
}
