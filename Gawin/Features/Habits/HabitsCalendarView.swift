import SwiftUI

/// Reusable month calendar for the Habits feature.
/// Shows completion dots, date selection, month navigation, and a monthly progress bar.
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

    // MARK: - Month completion rate (past + present days only)

    private var monthCompletionRate: Double {
        let today = cal.startOfDay(for: Date())
        let monthStart = cal.startOfMonth(for: displayedMonth)
        guard monthStart <= today else { return 0 }
        guard let nextMonth = cal.date(byAdding: .month, value: 1, to: monthStart) else { return 0 }
        let dayAfterToday = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let endDate = min(nextMonth, dayAfterToday)

        var totalDays = 0
        var completedDays = 0
        var cursor = monthStart
        while cursor < endDate {
            totalDays += 1
            if hasCheckIn(on: cursor) { completedDays += 1 }
            cursor = cal.date(byAdding: .day, value: 1, to: cursor) ?? cursor
        }
        return totalDays > 0 ? Double(completedDays) / Double(totalDays) : 0
    }

    var body: some View {
        VStack(spacing: 6) {
            monthNavigationHeader
            completionProgressBar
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
            VStack(spacing: 1) {
                Text(displayedMonth, format: .dateTime.month(.wide).year())
                    .font(.headline)
                if !checkInDates.isEmpty {
                    Text("\(Int(monthCompletionRate * 100))% completed")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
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

    // MARK: - Completion Progress Bar

    @ViewBuilder
    private var completionProgressBar: some View {
        if !checkInDates.isEmpty {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                        .frame(height: 3)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor.opacity(0.7), accentColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * monthCompletionRate, height: 3)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: monthCompletionRate)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Weekday Labels

    private var weekdayLabels: some View {
        let symbols = cal.veryShortWeekdaySymbols
        return HStack(spacing: 0) {
            ForEach(symbols.indices, id: \.self) { i in
                // veryShortWeekdaySymbols is always Sun-indexed; index 0=Sun, 6=Sat
                let isWeekend = i == 0 || i == 6
                Text(symbols[i])
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isWeekend ? Color.secondary.opacity(0.5) : .secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Calendar Grid

    private var calendarGrid: some View {
        let days = calendarDays(for: displayedMonth)
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7),
            spacing: 4
        ) {
            ForEach(days.indices, id: \.self) { i in
                if let day = days[i] {
                    let isCompleted = hasCheckIn(on: day)
                    let isSelected = selectedDate.map { cal.isDate($0, inSameDayAs: day) } ?? false
                    let isToday = cal.isDateInToday(day)
                    let isFuture = day > cal.startOfDay(for: Date())

                    HabitsCalendarDayCell(
                        date: day,
                        isCompleted: isCompleted,
                        isSelected: isSelected,
                        isToday: isToday,
                        isFuture: isFuture,
                        accentColor: accentColor
                    )
                    .onTapGesture {
                        let dayStart = cal.startOfDay(for: day)
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            selectedDate = isSelected ? nil : dayStart
                        }
                    }
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
    }

    // MARK: - Helpers

    func hasCheckIn(on date: Date) -> Bool {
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
    let isFuture: Bool
    let accentColor: Color

    var body: some View {
        ZStack {
            if isCompleted {
                Circle()
                    .fill(accentColor.gradient)
            } else if isToday {
                Circle().strokeBorder(accentColor, lineWidth: 1.5)
            }

            Text(date, format: .dateTime.day())
                .font(.caption.weight(isToday || isCompleted ? .bold : .regular))
                .foregroundStyle(
                    isCompleted ? Color.white :
                    isFuture ? Color.secondary.opacity(0.4) :
                    isToday ? accentColor : Color.primary
                )
        }
        .overlay {
            if isSelected {
                Circle()
                    .strokeBorder(.primary.opacity(0.6), lineWidth: 2)
            }
        }
        .scaleEffect(isSelected ? 1.15 : 1.0)
        .frame(height: 40)
        .contentShape(Circle())
    }
}

// MARK: - Calendar Extension

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? date
    }
}
