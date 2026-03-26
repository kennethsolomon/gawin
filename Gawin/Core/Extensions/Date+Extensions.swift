import Foundation

extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }

    var endOfDay: Date {
        Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: startOfDay)!
    }

    var isToday: Bool {
        Calendar.current.isDateInToday(self)
    }

    var isTomorrow: Bool {
        Calendar.current.isDateInTomorrow(self)
    }

    var isYesterday: Bool {
        Calendar.current.isDateInYesterday(self)
    }

    var isInPast: Bool {
        self < Date.now.startOfDay
    }

    var isThisWeek: Bool {
        Calendar.current.isDate(self, equalTo: .now, toGranularity: .weekOfYear)
    }

    var weekdayName: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: self)
    }

    var shortWeekdayName: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: self)
    }

    var formattedShort: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: self)
    }

    var formattedRelative: String {
        if isToday { return "Today" }
        if isTomorrow { return "Tomorrow" }
        if isYesterday { return "Yesterday" }
        return formattedShort
    }

    var sectionHeader: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        let dateStr = formatter.string(from: self)
        let dayName = weekdayName

        if isToday {
            return "\(dateStr) \u{00B7} Today \u{00B7} \(dayName)"
        }
        if isTomorrow {
            return "\(dateStr) \u{00B7} Tomorrow \u{00B7} \(dayName)"
        }
        return "\(dateStr) \u{00B7} \(dayName)"
    }

    static func nextWeekday(_ weekday: Int, after date: Date = .now) -> Date {
        let calendar = Calendar.current
        let currentWeekday = calendar.component(.weekday, from: date)
        var daysToAdd = weekday - currentWeekday
        if daysToAdd <= 0 { daysToAdd += 7 }
        return calendar.date(byAdding: .day, value: daysToAdd, to: date.startOfDay)!
    }

    var startOfWeek: Date {
        let calendar = Calendar.current
        return calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: self))!
    }

    var startOfLastWeek: Date {
        Calendar.current.date(byAdding: .weekOfYear, value: -1, to: startOfWeek)!
    }

    var endOfLastWeek: Date {
        Calendar.current.date(byAdding: .second, value: -1, to: startOfWeek)!
    }

    static var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Date.now.startOfDay)!
    }

    static var thisWeekend: Date {
        nextWeekday(7) // Saturday = 7
    }

    static var nextWeek: Date {
        nextWeekday(2) // Monday = 2
    }
}
