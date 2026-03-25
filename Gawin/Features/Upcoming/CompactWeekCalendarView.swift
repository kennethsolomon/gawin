import SwiftUI

struct CompactWeekCalendarView: View {
    @Binding var selectedDate: Date

    private let calendar = Calendar.current
    private let today = Date.now.startOfDay
    private let pastWeeks = 26   // ~6 months back
    private let futureWeeks = 26 // ~6 months forward

    private var totalWeeks: Int { pastWeeks + 1 + futureWeeks }
    private var todayWeekIndex: Int { pastWeeks }

    @State private var currentWeekIndex: Int

    init(selectedDate: Binding<Date>) {
        self._selectedDate = selectedDate
        self._currentWeekIndex = State(initialValue: 26) // pastWeeks
    }

    private var startOfCurrentWeek: Date {
        let weekday = calendar.component(.weekday, from: today)
        return calendar.date(byAdding: .day, value: -(weekday - 1), to: today)!
    }

    private func weekDates(for weekIndex: Int) -> [Date] {
        let offset = weekIndex - todayWeekIndex
        let weekStart = calendar.date(byAdding: .weekOfYear, value: offset, to: startOfCurrentWeek)!
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private var currentMonthLabel: String {
        let dates = weekDates(for: currentWeekIndex)
        guard let mid = dates[safe: 3] else { return "" }
        return mid.formatted(.dateTime.month(.wide).year())
    }

    var body: some View {
        VStack(spacing: 4) {
            // Month + year label
            Text(currentMonthLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)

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
                ForEach(0..<totalWeeks, id: \.self) { index in
                    weekRow(weekDates(for: index))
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
                let isPast = date < today && !isToday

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
                        .foregroundStyle(
                            isSelected ? .white :
                            isToday ? Color.accentColor :
                            isPast ? .secondary : .primary
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            }
        }
        .padding(.horizontal, 4)
    }

    private func weekIndexForDate(_ date: Date) -> Int {
        let days = calendar.dateComponents([.day], from: startOfCurrentWeek, to: date).day ?? 0
        let weekOffset = days >= 0 ? days / 7 : (days - 6) / 7
        return max(0, min(totalWeeks - 1, todayWeekIndex + weekOffset))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview {
    CompactWeekCalendarView(selectedDate: .constant(Date.now.startOfDay))
        .padding()
}
