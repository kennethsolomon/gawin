import SwiftUI

/// Reusable month calendar for the Habits feature.
/// Shows completion dots, date selection, and month navigation.
struct HabitsCalendarView: View {
    let checkInDates: [Date]
    @Binding var selectedDate: Date?
    @Binding var displayedMonth: Date
    var accentColor: Color = .accentColor
    var disableFutureMonths: Bool = false

    private let cal = Calendar.current

    private var isAtCurrentMonth: Bool {
        cal.isDate(displayedMonth, equalTo: cal.startOfMonth(for: Date()), toGranularity: .month)
    }

    var body: some View {
        VStack(spacing: 8) {
            monthNavigationHeader
            weekdayLabels
            calendarGrid
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    // MARK: - Month Header

    private var monthNavigationHeader: some View {
        HStack {
            Button {
                displayedMonth = cal.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            Spacer()
            Text(displayedMonth, format: .dateTime.month(.wide).year())
                .font(.headline)
            Spacer()
            Button {
                displayedMonth = cal.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .disabled(disableFutureMonths && isAtCurrentMonth)
        }
    }

    // MARK: - Weekday Labels

    private var weekdayLabels: some View {
        HStack(spacing: 0) {
            ForEach(cal.veryShortWeekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Calendar Grid

    private var calendarGrid: some View {
        let days = calendarDays(for: displayedMonth)
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7),
            spacing: 2
        ) {
            ForEach(days.indices, id: \.self) { i in
                if let day = days[i] {
                    let isCompleted = hasCheckIn(on: day)
                    let isSelected = selectedDate.map { cal.isDate($0, inSameDayAs: day) } ?? false
                    let isToday = cal.isDateInToday(day)

                    HabitsCalendarDayCell(
                        date: day,
                        isCompleted: isCompleted,
                        isSelected: isSelected,
                        isToday: isToday,
                        accentColor: accentColor
                    )
                    .onTapGesture {
                        let dayStart = cal.startOfDay(for: day)
                        selectedDate = isSelected ? nil : dayStart
                    }
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
    }

    // MARK: - Helpers

    private func hasCheckIn(on date: Date) -> Bool {
        let start = cal.startOfDay(for: date)
        return checkInDates.contains { cal.startOfDay(for: $0) == start }
    }

    private func calendarDays(for month: Date) -> [Date?] {
        let monthStart = cal.startOfMonth(for: month)
        guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
        let firstWeekday = cal.component(.weekday, from: monthStart)
        let leadingBlanks = (firstWeekday - cal.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            days.append(cal.date(byAdding: .day, value: day - 1, to: monthStart))
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }
}

// MARK: - Day Cell

struct HabitsCalendarDayCell: View {
    let date: Date
    let isCompleted: Bool
    let isSelected: Bool
    let isToday: Bool
    let accentColor: Color

    var body: some View {
        ZStack {
            if isCompleted {
                Circle().fill(accentColor)
            } else if isToday {
                Circle().strokeBorder(accentColor, lineWidth: 1.5)
            }

            Text(date, format: .dateTime.day())
                .font(.caption.weight(isToday || isCompleted ? .bold : .regular))
                .foregroundStyle(
                    isCompleted ? .white :
                    isToday ? accentColor : .primary
                )
        }
        .overlay {
            if isSelected {
                Circle().strokeBorder(.primary, lineWidth: 2)
            }
        }
        .frame(height: 40)
    }
}

// MARK: - Calendar Extension

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? date
    }
}
