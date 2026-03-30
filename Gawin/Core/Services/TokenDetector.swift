import SwiftUI

struct TextToken: Identifiable {
    let id: String
    let range: NSRange
    let text: String
    let type: TokenType
    let color: Color
}

enum TokenType {
    case project(String)
    case label(String)
    case priority(Priority)
    case recurrence(RecurrenceFrequency, [Int])
    case date(Date)
}

enum TokenDetector {

    // MARK: - Cached Regexes
    // NSRegularExpression compilation is expensive (~100µs each). Caching as static
    // properties ensures compilation happens once at first use, not on every keystroke.

    private static let rxMultiDayRecurrence: NSRegularExpression? = {
        let d = "(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tue|wed|thu|fri|sat|sun)"
        return try? NSRegularExpression(pattern: "\\bevery\\s+\(d)(?:\\s+\(d))+", options: .caseInsensitive)
    }()

    private static let rxEveryKeyword: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\bevery\\s+(weekday|weekend)\\b", options: .caseInsensitive)

    private static let rxEverySingle: NSRegularExpression? = {
        let dayNames = "monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tue|wed|thu|fri|sat|sun"
        let keywords = "day|week|month|year"
        return try? NSRegularExpression(pattern: "\\bevery\\s+(\(dayNames)|\(keywords))\\b", options: .caseInsensitive)
    }()

    private static let rxSingleWordRecurrence: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\b(everyday|daily|weekly|monthly|yearly|annually)\\b", options: .caseInsensitive)

    private static let rxPriority: NSRegularExpression? =
        try? NSRegularExpression(pattern: "!![1-4]")

    private static let rxProject: NSRegularExpression? =
        try? NSRegularExpression(pattern: "#(\\w+)")

    private static let rxLabel: NSRegularExpression? =
        try? NSRegularExpression(pattern: "@(\\w+)")

    private static let rxMonthDayYear: NSRegularExpression? = {
        let months = TokenDetector.months
        return try? NSRegularExpression(pattern: "\\b(\(months))\\s+(\\d{1,2}),?\\s*(\\d{4})\\b", options: .caseInsensitive)
    }()

    private static let rxMonthDay: NSRegularExpression? = {
        let months = TokenDetector.months
        return try? NSRegularExpression(pattern: "\\b(\(months))\\s+(\\d{1,2})\\b", options: .caseInsensitive)
    }()

    private static let rxInXDays: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\bin\\s+(\\d+)\\s+(days?|weeks?|months?)\\b", options: .caseInsensitive)

    private static let rxEndOfPeriod: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\bend\\s+of\\s+(week|month|year)\\b", options: .caseInsensitive)

    private static let rxEveryOther: NSRegularExpression? =
        try? NSRegularExpression(pattern: "\\bevery\\s+other\\s+(day|week|month)\\b", options: .caseInsensitive)

    // Per date-phrase regexes — cached by phrase to avoid recompilation
    private static let rxDatePhrases: [(String, NSRegularExpression)] = {
        let phrases = ["this weekend", "next week", "tomorrow", "today"]
        return phrases.compactMap { phrase in
            let escaped = NSRegularExpression.escapedPattern(for: phrase)
            guard let rx = try? NSRegularExpression(pattern: "\\b\(escaped)\\b", options: .caseInsensitive) else { return nil }
            return (phrase, rx)
        }
    }()

    // Per-weekday regexes — cached by weekday name to avoid recompilation in detectNextDay
    private static let rxNextDay: [(String, Int, NSRegularExpression)] = {
        DateHelper.weekdayMap.compactMap { name, weekday in
            let pat = "\\bnext\\s+\(NSRegularExpression.escapedPattern(for: name))\\b"
            guard let rx = try? NSRegularExpression(pattern: pat, options: .caseInsensitive) else { return nil }
            return (name, weekday, rx)
        }
    }()

    // MARK: - Detection

    static func detect(
        in text: String,
        projects: [Project],
        labels: [TaskLabel],
        dismissed: Set<String>
    ) -> [TextToken] {
        guard !text.isEmpty else { return [] }

        var tokens: [TextToken] = []
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        detectMultiDayRecurrence(ns, full, dismissed, &tokens)
        detectEveryKeyword(ns, full, dismissed, &tokens)
        detectEverySingle(ns, full, dismissed, &tokens)
        detectSingleWordRecurrence(ns, full, dismissed, &tokens)
        detectPriority(ns, full, dismissed, &tokens)
        detectProjects(ns, full, projects, dismissed, &tokens)
        detectLabels(ns, full, labels, dismissed, &tokens)
        detectMonthDayYear(ns, full, dismissed, &tokens)
        detectMonthDay(ns, full, dismissed, &tokens)
        detectInXDays(ns, full, dismissed, &tokens)
        detectEndOfPeriod(ns, full, dismissed, &tokens)
        detectDatePhrases(ns, full, dismissed, &tokens)
        detectNextDay(ns, full, dismissed, &tokens)
        detectEveryOther(ns, full, dismissed, &tokens)

        return removeOverlaps(tokens)
    }

    /// Strip all token text from input to produce a clean title.
    static func cleanTitle(from text: String, tokens: [TextToken]) -> String {
        var result = text
        for token in tokens.sorted(by: { $0.range.location > $1.range.location }) {
            let ns = result as NSString
            guard token.range.location + token.range.length <= ns.length else { continue }
            result = ns.replacingCharacters(in: token.range, with: "")
        }
        return result
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Recurrence: multi-day "every mon wed fri"

    private static func detectMultiDayRecurrence(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxMultiDayRecurrence else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            let daysStr = t.lowercased().replacingOccurrences(of: "every", with: "").trimmingCharacters(in: .whitespaces)
            let days = daysStr.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.compactMap { DateHelper.weekdayInt(from: $0) }
            guard !days.isEmpty else { continue }
            tokens.append(TextToken(id: "rec-\(m.range.location)", range: m.range, text: t, type: .recurrence(.weekly, days.sorted()), color: .purple))
        }
    }

    // MARK: - Recurrence: "every weekday/weekend"

    private static func detectEveryKeyword(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxEveryKeyword else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            let kw = ns.substring(with: m.range(at: 1)).lowercased()
            let days: [Int] = kw == "weekday" ? [2, 3, 4, 5, 6] : [1, 7]
            tokens.append(TextToken(id: "rec-\(m.range.location)", range: m.range, text: t, type: .recurrence(.weekly, days), color: .purple))
        }
    }

    // MARK: - Recurrence: "every monday", "every day", "every week", etc.

    private static func detectEverySingle(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxEverySingle else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            let kw = ns.substring(with: m.range(at: 1)).lowercased()

            let freq: RecurrenceFrequency
            var days: [Int] = []

            switch kw {
            case "day": freq = .daily
            case "week": freq = .weekly
            case "month": freq = .monthly
            case "year": freq = .yearly
            default:
                guard let wd = DateHelper.weekdayInt(from: kw) else { continue }
                freq = .weekly; days = [wd]
            }

            tokens.append(TextToken(id: "rec-\(m.range.location)", range: m.range, text: t, type: .recurrence(freq, days), color: .purple))
        }
    }

    // MARK: - Recurrence: single words

    private static func detectSingleWordRecurrence(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxSingleWordRecurrence else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }

            let freq: RecurrenceFrequency
            switch t.lowercased() {
            case "everyday", "daily": freq = .daily
            case "weekly": freq = .weekly
            case "monthly": freq = .monthly
            case "yearly", "annually": freq = .yearly
            default: continue
            }

            tokens.append(TextToken(id: "rec-\(m.range.location)", range: m.range, text: t, type: .recurrence(freq, []), color: .purple))
        }
    }

    // MARK: - Priority

    private static func detectPriority(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxPriority else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t) else { continue }
            guard let lv = Int(String(t.last!)), let p = Priority(rawValue: lv), p != .none else { continue }
            tokens.append(TextToken(id: "pri-\(m.range.location)", range: m.range, text: t, type: .priority(p), color: p.color))
        }
    }

    // MARK: - Projects

    private static func detectProjects(
        _ ns: NSString, _ full: NSRange, _ projects: [Project], _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxProject else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            let name = ns.substring(with: m.range(at: 1))
            guard !dismissed.contains(t.lowercased()) else { continue }
            guard let proj = projects.first(where: { $0.name.lowercased() == name.lowercased() }) else { continue }
            tokens.append(TextToken(id: "proj-\(m.range.location)", range: m.range, text: t, type: .project(proj.name), color: Color(hex: proj.colorHex)))
        }
    }

    // MARK: - Labels

    private static func detectLabels(
        _ ns: NSString, _ full: NSRange, _ labels: [TaskLabel], _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxLabel else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            let name = ns.substring(with: m.range(at: 1))
            guard !dismissed.contains(t.lowercased()) else { continue }
            guard let lbl = labels.first(where: { $0.name.lowercased() == name.lowercased() }) else { continue }
            tokens.append(TextToken(id: "lbl-\(m.range.location)", range: m.range, text: t, type: .label(lbl.name), color: Color(hex: lbl.colorHex)))
        }
    }

    // MARK: - Dates

    private static let months = "january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec"

    private static func detectMonthDayYear(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxMonthDayYear else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            guard let mo = DateHelper.monthMap[ns.substring(with: m.range(at: 1)).lowercased()],
                  let day = Int(ns.substring(with: m.range(at: 2))),
                  let yr = Int(ns.substring(with: m.range(at: 3))) else { continue }
            var c = DateComponents(); c.year = yr; c.month = mo; c.day = day
            guard let date = Calendar.current.date(from: c) else { continue }
            tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(date), color: .blue))
        }
    }

    private static func detectMonthDay(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxMonthDay else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            guard let mo = DateHelper.monthMap[ns.substring(with: m.range(at: 1)).lowercased()],
                  let day = Int(ns.substring(with: m.range(at: 2))) else { continue }
            let cal = Calendar.current
            var c = DateComponents(); c.month = mo; c.day = day
            let yr = cal.component(.year, from: .now); c.year = yr
            guard var date = cal.date(from: c) else { continue }
            if date < Date.now.startOfDay { c.year = yr + 1; date = cal.date(from: c) ?? date }
            tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(date), color: .blue))
        }
    }

    private static func detectDatePhrases(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        let dates: [String: Date] = [
            "this weekend": Date.thisWeekend,
            "next week": Date.nextWeek,
            "tomorrow": Date.tomorrow,
            "today": Date.now.startOfDay,
        ]

        for (phrase, rx) in rxDatePhrases {
            guard let date = dates[phrase] else { continue }
            for m in rx.matches(in: ns as String, range: full) {
                let t = ns.substring(with: m.range)
                guard !dismissed.contains(t.lowercased()) else { continue }
                tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(date), color: .blue))
            }
        }
    }

    private static func detectNextDay(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        for (_, weekday, rx) in rxNextDay {
            for m in rx.matches(in: ns as String, range: full) {
                let t = ns.substring(with: m.range)
                guard !dismissed.contains(t.lowercased()) else { continue }
                tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(Date.nextWeekday(weekday)), color: .blue))
            }
        }
    }

    // MARK: - "in X days/weeks/months"

    private static func detectInXDays(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxInXDays else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            guard let amount = Int(ns.substring(with: m.range(at: 1))) else { continue }
            let unit = ns.substring(with: m.range(at: 2)).lowercased()
            let cal = Calendar.current
            let component: Calendar.Component = unit.hasPrefix("week") ? .weekOfYear : unit.hasPrefix("month") ? .month : .day
            guard let date = cal.date(byAdding: component, value: amount, to: Date.now.startOfDay) else { continue }
            tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(date), color: .blue))
        }
    }

    // MARK: - "end of week/month/year"

    private static func detectEndOfPeriod(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxEndOfPeriod else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            let period = ns.substring(with: m.range(at: 1)).lowercased()
            let cal = Calendar.current
            let now = Date.now

            let date: Date?
            switch period {
            case "week":
                let weekday = cal.component(.weekday, from: now)
                date = cal.date(byAdding: .day, value: 7 - weekday, to: now.startOfDay)
            case "month":
                guard let nextMonth = cal.date(byAdding: .month, value: 1, to: now) else { continue }
                let first = cal.date(from: cal.dateComponents([.year, .month], from: nextMonth))!
                date = cal.date(byAdding: .day, value: -1, to: first)
            case "year":
                let yr = cal.component(.year, from: now)
                date = cal.date(from: DateComponents(year: yr, month: 12, day: 31))
            default: continue
            }

            guard let d = date else { continue }
            tokens.append(TextToken(id: "date-\(m.range.location)", range: m.range, text: t, type: .date(d), color: .blue))
        }
    }

    // MARK: - "every other day/week/month"

    private static func detectEveryOther(
        _ ns: NSString, _ full: NSRange, _ dismissed: Set<String>, _ tokens: inout [TextToken]
    ) {
        guard let rx = rxEveryOther else { return }

        for m in rx.matches(in: ns as String, range: full) {
            let t = ns.substring(with: m.range)
            guard !dismissed.contains(t.lowercased()) else { continue }
            let period = ns.substring(with: m.range(at: 1)).lowercased()

            let freq: RecurrenceFrequency
            switch period {
            case "day": freq = .daily
            case "week": freq = .weekly
            case "month": freq = .monthly
            default: continue
            }

            // interval=2 for "every other" — store as recurrence (the interval is handled by RecurringRule)
            tokens.append(TextToken(id: "rec-\(m.range.location)", range: m.range, text: t, type: .recurrence(freq, []), color: .purple))
        }
    }

    // MARK: - Overlap Resolution

    private static func removeOverlaps(_ tokens: [TextToken]) -> [TextToken] {
        let sorted = tokens.sorted { $0.range.location < $1.range.location }
        var result: [TextToken] = []
        for token in sorted {
            if !result.contains(where: { NSIntersectionRange($0.range, token.range).length > 0 }) {
                result.append(token)
            }
        }
        return result
    }
}
