import SwiftUI

struct CompactWeekCalendarView: View {
    @Binding var selectedDate: Date

    private let calendar = Calendar.current
    private let today = Date.now.startOfDay
    private let dayCount = 90

    private var allDates: [Date] {
        (0..<dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(allDates, id: \.self) { date in
                        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                        let isToday = calendar.isDateInToday(date)
                        let showMonth = shouldShowMonth(for: date)

                        VStack(spacing: 2) {
                            if showMonth {
                                Text(date.formatted(.dateTime.month(.abbreviated)))
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                            } else {
                                Text(dayOfWeekLetter(date))
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }

                            Text("\(calendar.component(.day, from: date))")
                                .font(.system(size: 13, weight: isToday ? .bold : .regular))
                                .frame(width: 32, height: 32)
                                .background {
                                    if isSelected {
                                        Circle().fill(Color.accentColor)
                                    } else if isToday {
                                        Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                                    }
                                }
                                .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))
                        }
                        .frame(width: 36)
                        .id(date)
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.2)) {
                                selectedDate = date
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .onChange(of: selectedDate) { _, newDate in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(newDate, anchor: .center)
                }
            }
            .onAppear {
                proxy.scrollTo(selectedDate, anchor: .center)
            }
        }
    }

    private func shouldShowMonth(for date: Date) -> Bool {
        let day = calendar.component(.day, from: date)
        if calendar.isDate(date, inSameDayAs: today) { return true }
        return day == 1
    }

    private func dayOfWeekLetter(_ date: Date) -> String {
        let symbols = calendar.veryShortWeekdaySymbols
        let weekday = calendar.component(.weekday, from: date)
        return symbols[weekday - 1]
    }
}

#Preview {
    CompactWeekCalendarView(selectedDate: .constant(Date.now.startOfDay))
        .padding()
}
