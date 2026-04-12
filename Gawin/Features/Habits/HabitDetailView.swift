import SwiftData
import SwiftUI

struct HabitDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let habit: Habit

    @State private var displayedMonth: Date = Calendar.current.startOfMonth(for: Date())
    @State private var selectedDayCheckIn: HabitCheckIn?
    @State private var showDayDetail = false
    @State private var showEditHabit = false

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private var checkInDates: [Date] {
        habit.checkIns.filter { $0.deletedAt == nil }.map { $0.date }
    }

    private var currentStreak: Int {
        HabitStreakEngine.currentStreak(checkIns: checkInDates, frequency: habit.frequency, today: today)
    }

    private var longestStreak: Int {
        HabitStreakEngine.longestStreak(checkIns: checkInDates, frequency: habit.frequency)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                habitHeader
                streakStatsRow
                monthCalendarCard
            }
            .padding()
        }
        .navigationTitle(habit.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showEditHabit = true }
            }
        }
        .sheet(isPresented: $showEditHabit) {
            AddHabitSheet(editing: habit)
        }
        .sheet(isPresented: $showDayDetail) {
            if let checkIn = selectedDayCheckIn {
                HabitDayDetailSheet(checkIn: checkIn)
            }
        }
    }

    // MARK: - Header

    private var habitHeader: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(hex: habit.colorHex).opacity(0.15))
                    .frame(width: 64, height: 64)
                Image(systemName: habit.icon)
                    .font(.largeTitle)
                    .foregroundStyle(Color(hex: habit.colorHex))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(habit.name)
                    .font(.title2.bold())
                Text(habit.frequency.label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    // MARK: - Streak Stats

    private var streakStatsRow: some View {
        HStack(spacing: 0) {
            statCell(value: "\(currentStreak)", label: "Current Streak", icon: "flame.fill", color: .orange)
            Divider().frame(height: 44)
            statCell(value: "\(longestStreak)", label: "Longest Streak", icon: "trophy.fill", color: .yellow)
        }
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func statCell(value: String, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.title3.bold())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // MARK: - Monthly Calendar

    private var monthCalendarCard: some View {
        VStack(spacing: 12) {
            monthNavigationHeader
            weekdayLabels
            calendarGrid
        }
        .padding()
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var monthNavigationHeader: some View {
        HStack {
            Button {
                displayedMonth = Calendar.current.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
            }
            Spacer()
            Text(displayedMonth, format: .dateTime.month(.wide).year())
                .font(.headline)
            Spacer()
            Button {
                displayedMonth = Calendar.current.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
            }
            .disabled(Calendar.current.isDate(displayedMonth, equalTo: Calendar.current.startOfMonth(for: Date()), toGranularity: .month))
        }
    }

    private var weekdayLabels: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return HStack(spacing: 0) {
            ForEach(symbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var calendarGrid: some View {
        let days = calendarDays(for: displayedMonth)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(days.indices, id: \.self) { i in
                let day = days[i]
                if let day {
                    CalendarDayCell(
                        date: day,
                        isToday: Calendar.current.isDateInToday(day),
                        checkIn: checkIn(for: day),
                        accentColor: Color(hex: habit.colorHex)
                    )
                    .onTapGesture {
                        if let ci = checkIn(for: day) {
                            selectedDayCheckIn = ci
                            showDayDetail = true
                        }
                    }
                } else {
                    Color.clear.frame(height: 36)
                }
            }
        }
    }

    // MARK: - Helpers

    private func checkIn(for date: Date) -> HabitCheckIn? {
        let startOfDay = Calendar.current.startOfDay(for: date)
        return habit.checkIns.first {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == startOfDay
        }
    }

    private func calendarDays(for month: Date) -> [Date?] {
        let cal = Calendar.current
        let monthStart = cal.startOfMonth(for: month)
        guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }

        let firstWeekday = cal.component(.weekday, from: monthStart)
        let leadingBlanks = (firstWeekday - cal.firstWeekday + 7) % 7

        var days: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            days.append(cal.date(byAdding: .day, value: day - 1, to: monthStart))
        }
        // Pad to complete last row
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }
}

// MARK: - CalendarDayCell

private struct CalendarDayCell: View {
    let date: Date
    let isToday: Bool
    let checkIn: HabitCheckIn?
    let accentColor: Color

    var body: some View {
        ZStack {
            if isToday {
                Circle().strokeBorder(accentColor, lineWidth: 1.5)
            }
            if checkIn != nil {
                Circle().fill(accentColor)
            }
            Text(date, format: .dateTime.day())
                .font(.caption.weight(isToday ? .bold : .regular))
                .foregroundStyle(checkIn != nil ? .white : (isToday ? accentColor : .primary))
        }
        .frame(height: 36)
    }
}

// MARK: - Calendar Extension

private extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? date
    }
}
