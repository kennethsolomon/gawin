import Foundation

struct ParsedTaskInput {
    var title: String
    var projectName: String?
    var labelNames: [String]
    var priority: Priority
    var dueDate: Date?
    var recurringRule: ParsedRecurringRule?
    var rawText: String
}

struct ParsedRecurringRule {
    var frequency: RecurrenceFrequency
    var interval: Int
    var daysOfWeek: [Int]
}

struct TaskInputParser {
    func parse(_ input: String) -> ParsedTaskInput {
        var text = input
        var projectName: String?
        var labelNames: [String] = []
        var priority: Priority = .none
        var dueDate: Date?
        var recurringRule: ParsedRecurringRule?

        // 1. Extract priority (!!N)
        if let match = text.firstMatch(of: /!!(\d)/) {
            let level = Int(match.output.1) ?? 0
            priority = Priority(rawValue: min(level, 4)) ?? .none
            text = text.replacing(match.output.0, with: "")
        }

        // 2. Extract project (#name)
        if let match = text.firstMatch(of: /#(\w+)/) {
            projectName = String(match.output.1)
            text = text.replacing(match.output.0, with: "")
        }

        // 3. Extract labels (@name) — can be multiple
        let labelMatches = text.matches(of: /@(\w+)/)
        for match in labelMatches {
            labelNames.append(String(match.output.1))
        }
        for match in labelMatches.reversed() {
            text = text.replacing(match.output.0, with: "")
        }

        // 4. Extract recurrence patterns (must check before single date patterns)
        let lowerText = text.lowercased()

        if let result = parseRecurrence(lowerText) {
            recurringRule = result.rule
            dueDate = result.nextDate
            text = removePattern(result.matchedPattern, from: text)
        } else if let result = parseDatePhrase(lowerText) {
            dueDate = result.date
            text = removePattern(result.matchedPattern, from: text)
        }

        // 5. Clean up title
        let title = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

        return ParsedTaskInput(
            title: title,
            projectName: projectName,
            labelNames: labelNames,
            priority: priority,
            dueDate: dueDate,
            recurringRule: recurringRule,
            rawText: input
        )
    }

    // MARK: - Recurrence Parsing

    private struct RecurrenceResult {
        let rule: ParsedRecurringRule
        let nextDate: Date
        let matchedPattern: String
    }

    private func parseRecurrence(_ text: String) -> RecurrenceResult? {
        // "every day" / "daily"
        if text.contains("every day") || text.contains("everyday") || text.contains("daily") {
            let pattern = text.contains("every day") ? "every day" : text.contains("everyday") ? "everyday" : "daily"
            return RecurrenceResult(
                rule: ParsedRecurringRule(frequency: .daily, interval: 1, daysOfWeek: []),
                nextDate: Date.tomorrow,
                matchedPattern: pattern
            )
        }

        // "every weekday"
        if text.contains("every weekday") {
            return RecurrenceResult(
                rule: ParsedRecurringRule(frequency: .weekly, interval: 1, daysOfWeek: [2, 3, 4, 5, 6]),
                nextDate: nextWeekdayDate([2, 3, 4, 5, 6]),
                matchedPattern: "every weekday"
            )
        }

        // "every weekend"
        if text.contains("every weekend") {
            return RecurrenceResult(
                rule: ParsedRecurringRule(frequency: .weekly, interval: 1, daysOfWeek: [1, 7]),
                nextDate: nextWeekdayDate([1, 7]),
                matchedPattern: "every weekend"
            )
        }

        // "every mon wed fri" (multi-day)
        if let match = text.firstMatch(of: /every\s+((?:(?:mon|tue|wed|thu|fri|sat|sun)\s*)+)/.ignoresCase()) {
            let daysString = String(match.output.1)
            let dayWords = daysString.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            let weekdays = dayWords.compactMap { DateHelper.weekdayInt(from: $0) }

            if !weekdays.isEmpty {
                return RecurrenceResult(
                    rule: ParsedRecurringRule(frequency: .weekly, interval: 1, daysOfWeek: weekdays.sorted()),
                    nextDate: nextWeekdayDate(weekdays),
                    matchedPattern: String(match.output.0)
                )
            }
        }

        // "every [single day name]" — e.g., "every friday"
        let dayNames = DateHelper.weekdayMap.keys.sorted()
        for dayName in dayNames {
            let pattern = "every \(dayName)"
            if text.contains(pattern), let weekday = DateHelper.weekdayInt(from: dayName) {
                return RecurrenceResult(
                    rule: ParsedRecurringRule(frequency: .weekly, interval: 1, daysOfWeek: [weekday]),
                    nextDate: Date.nextWeekday(weekday),
                    matchedPattern: pattern
                )
            }
        }

        return nil
    }

    // MARK: - Single Date Parsing

    private struct DateResult {
        let date: Date
        let matchedPattern: String
    }

    private func parseDatePhrase(_ text: String) -> DateResult? {
        if text.contains("today") {
            return DateResult(date: Date.now.startOfDay, matchedPattern: "today")
        }
        if text.contains("tomorrow") {
            return DateResult(date: .tomorrow, matchedPattern: "tomorrow")
        }
        if text.contains("this weekend") {
            return DateResult(date: .thisWeekend, matchedPattern: "this weekend")
        }
        if text.contains("next week") {
            return DateResult(date: .nextWeek, matchedPattern: "next week")
        }

        // "in N days" / "in N weeks" / "in N months"
        if let match = text.firstMatch(of: /in\s+(\d+)\s+(days?|weeks?|months?)/.ignoresCase()) {
            let n = Int(match.output.1) ?? 1
            let unit = String(match.output.2).lowercased()
            let calendar = Calendar.current
            let component: Calendar.Component = unit.hasPrefix("month") ? .month : unit.hasPrefix("week") ? .weekOfYear : .day
            if let date = calendar.date(byAdding: component, value: n, to: Date.now.startOfDay) {
                return DateResult(date: date, matchedPattern: String(match.output.0))
            }
        }

        // "end of week" → Sunday of this week (or next Sunday if today IS Sunday)
        if text.contains("end of week") {
            return DateResult(date: endOfWeekDate(), matchedPattern: "end of week")
        }

        // "end of month" → last day of current month
        if text.contains("end of month") {
            return DateResult(date: endOfMonthDate(), matchedPattern: "end of month")
        }

        // "next month" → first day of next month
        if text.contains("next month") {
            return DateResult(date: firstDayOfNextMonthDate(), matchedPattern: "next month")
        }

        // "next [day name]"
        for (name, weekday) in DateHelper.weekdayMap {
            let pattern = "next \(name)"
            if text.contains(pattern) {
                return DateResult(date: Date.nextWeekday(weekday), matchedPattern: pattern)
            }
        }

        // "March 26" or "March 26, 2029" or "Mar 26" etc.
        let monthPattern = /\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec)\s+(\d{1,2})(?:,?\s*(\d{4}))?\b/.ignoresCase()

        if let match = text.firstMatch(of: monthPattern) {
            let monthName = String(match.output.1).lowercased()
            let day = Int(match.output.2) ?? 1

            if let month = DateHelper.monthMap[monthName] {
                let calendar = Calendar.current
                var components = DateComponents()
                components.month = month
                components.day = day

                if let yearStr = match.output.3, let year = Int(yearStr) {
                    components.year = year
                } else {
                    let currentYear = calendar.component(.year, from: .now)
                    components.year = currentYear
                    if let date = calendar.date(from: components), date < Date.now.startOfDay {
                        components.year = currentYear + 1
                    }
                }

                if let date = calendar.date(from: components) {
                    return DateResult(date: date, matchedPattern: String(match.output.0))
                }
            }
        }

        return nil
    }

    // MARK: - Helpers

    private func endOfWeekDate() -> Date {
        let calendar = Calendar.current
        let sunday = 1 // Calendar.weekday: 1=Sun
        let today = calendar.component(.weekday, from: .now)
        let daysToAdd = today == sunday ? 7 : (8 - today)
        return calendar.date(byAdding: .day, value: daysToAdd, to: Date.now.startOfDay)!
    }

    private func endOfMonthDate() -> Date {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: .now)
        let firstOfNextMonth = calendar.date(from: DateComponents(year: components.year, month: (components.month ?? 1) + 1, day: 1))!
        return calendar.date(byAdding: .day, value: -1, to: firstOfNextMonth)!
    }

    private func firstDayOfNextMonthDate() -> Date {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: .now)
        return calendar.date(from: DateComponents(year: components.year, month: (components.month ?? 1) + 1, day: 1))!
    }

    private func nextWeekdayDate(_ weekdays: [Int]) -> Date {
        let calendar = Calendar.current
        let today = calendar.component(.weekday, from: .now)

        // Find the nearest future weekday
        let sorted = weekdays.sorted()
        for wd in sorted {
            if wd > today {
                return Date.nextWeekday(wd)
            }
        }
        // Wrap around to next week
        return Date.nextWeekday(sorted.first ?? 2)
    }

    private func removePattern(_ pattern: String, from text: String) -> String {
        guard let range = text.range(of: pattern, options: .caseInsensitive) else { return text }
        return text.replacingCharacters(in: range, with: "")
    }
}
