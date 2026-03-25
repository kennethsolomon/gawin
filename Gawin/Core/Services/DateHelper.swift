import Foundation

struct DateHelper {
    static let weekdayMap: [String: Int] = [
        "sunday": 1, "sun": 1,
        "monday": 2, "mon": 2,
        "tuesday": 3, "tue": 3,
        "wednesday": 4, "wed": 4,
        "thursday": 5, "thu": 5,
        "friday": 6, "fri": 6,
        "saturday": 7, "sat": 7,
    ]

    static let monthMap: [String: Int] = [
        "january": 1, "jan": 1,
        "february": 2, "feb": 2,
        "march": 3, "mar": 3,
        "april": 4, "apr": 4,
        "may": 5,
        "june": 6, "jun": 6,
        "july": 7, "jul": 7,
        "august": 8, "aug": 8,
        "september": 9, "sep": 9,
        "october": 10, "oct": 10,
        "november": 11, "nov": 11,
        "december": 12, "dec": 12,
    ]

    static let weekdayAbbreviations: [String] = [
        "", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat",
    ]

    static func weekdayInt(from name: String) -> Int? {
        weekdayMap[name.lowercased()]
    }

    static func weekdayName(from int: Int) -> String {
        guard int >= 1 && int <= 7 else { return "" }
        return weekdayAbbreviations[int]
    }

    static func nextOccurrence(of weekday: Int, after date: Date = .now) -> Date {
        Date.nextWeekday(weekday, after: date)
    }
}
