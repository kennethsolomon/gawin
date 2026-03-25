import SwiftUI

struct CompactWeekCalendarView: View {
    let weekDates: [Date]
    @Binding var selectedDate: Date

    private let dayLabels = ["S", "M", "T", "W", "T", "F", "S"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekDates.enumerated()), id: \.offset) { index, date in
                VStack(spacing: 6) {
                    Text(dayLabels[index])
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)

                    let day = Calendar.current.component(.day, from: date)
                    let isSelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
                    let isToday = date.isToday

                    Button {
                        selectedDate = date
                    } label: {
                        Text("\(day)")
                            .font(.subheadline.weight(isToday ? .bold : .regular))
                            .frame(width: 32, height: 32)
                            .background {
                                if isSelected {
                                    Circle().fill(Color.accentColor)
                                } else if isToday {
                                    Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                                }
                            }
                            .foregroundStyle(isSelected ? .white : (isToday ? .accentColor : .primary))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
}

#Preview {
    let calendar = Calendar.current
    let today = Date.now.startOfDay
    let weekday = calendar.component(.weekday, from: today)
    let startOfWeek = calendar.date(byAdding: .day, value: -(weekday - 1), to: today)!
    let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: startOfWeek) }

    CompactWeekCalendarView(weekDates: dates, selectedDate: .constant(today))
        .padding()
}
