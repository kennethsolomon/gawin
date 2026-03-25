import SwiftUI

struct CompactWeekCalendarView: View {
    @Binding var selectedDate: Date

    private let calendar = Calendar.current
    private let today = Date.now.startOfDay
    private let weekCount = 13 // ~3 months of weeks

    @State private var currentWeekIndex: Int = 0

    private var weeks: [[Date]] {
        let weekday = calendar.component(.weekday, from: today)
        let startOfWeek = calendar.date(byAdding: .day, value: -(weekday - 1), to: today)!

        return (0..<weekCount).map { weekOffset in
            let weekStart = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: startOfWeek)!
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            // Day-of-week header
            HStack(spacing: 0) {
                ForEach(calendar.veryShortWeekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)

            // Swipeable weeks
            TabView(selection: $currentWeekIndex) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                    weekRow(week)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 40)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .onAppear {
            currentWeekIndex = weekIndexForDate(selectedDate)
        }
        .onChange(of: selectedDate) { _, newDate in
            let target = weekIndexForDate(newDate)
            if target != currentWeekIndex {
                withAnimation(.easeOut(duration: 0.2)) {
                    currentWeekIndex = target
                }
            }
        }
    }

    @ViewBuilder
    private func weekRow(_ dates: [Date]) -> some View {
        HStack(spacing: 0) {
            ForEach(dates, id: \.self) { date in
                let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                let isToday = calendar.isDateInToday(date)

                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        selectedDate = date
                    }
                } label: {
                    Text("\(calendar.component(.day, from: date))")
                        .font(.subheadline.weight(isToday ? .bold : .regular))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if isSelected {
                                Circle().fill(Color.accentColor)
                            } else if isToday {
                                Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                            }
                        }
                        .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
    }

    private func weekIndexForDate(_ date: Date) -> Int {
        let weekday = calendar.component(.weekday, from: today)
        let startOfWeek = calendar.date(byAdding: .day, value: -(weekday - 1), to: today)!
        let days = calendar.dateComponents([.day], from: startOfWeek, to: date).day ?? 0
        return max(0, min(weekCount - 1, days / 7))
    }
}

#Preview {
    CompactWeekCalendarView(selectedDate: .constant(Date.now.startOfDay))
        .padding()
}
