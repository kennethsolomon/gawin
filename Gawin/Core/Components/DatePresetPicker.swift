import SwiftUI

struct DatePresetPicker: View {
    @Binding var selectedDate: Date?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                presetButton("Today", icon: "sun.max", date: Date.now.startOfDay)
                presetButton("Tomorrow", icon: "sunrise", date: .tomorrow)
                presetButton("This Weekend", icon: "tent", date: .thisWeekend)
                presetButton("Next Week", icon: "calendar.badge.clock", date: .nextWeek)
            }
        }
    }

    private func presetButton(_ title: String, icon: String, date: Date) -> some View {
        let isSelected = selectedDate?.startOfDay == date.startOfDay

        return Button {
            selectedDate = isSelected ? nil : date
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                Text(title)
                    .font(.caption)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color(.systemGray6))
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    DatePresetPicker(selectedDate: .constant(nil))
        .padding()
}
