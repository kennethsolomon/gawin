import SwiftUI

struct SelectedRecurrence: Equatable {
    var frequency: RecurrenceFrequency
    var daysOfWeek: [Int]
}

struct DateRecurrenceSheet: View {
    @Binding var selectedDate: Date?
    @Binding var selectedRecurrence: SelectedRecurrence?
    @Environment(\.dismiss) private var dismiss

    @State private var pickerDate: Date = .now
    @State private var isRecurring = false
    @State private var frequency: RecurrenceFrequency = .weekly
    @State private var selectedDays: Set<Int> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    presetRow

                    DatePicker("", selection: $pickerDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(Color.accentColor)

                    recurrenceSection
                }
                .padding()
            }
            .navigationTitle("Due Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") {
                        selectedDate = nil
                        selectedRecurrence = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { applyAndDismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            if let date = selectedDate { pickerDate = date }
            if let recurrence = selectedRecurrence {
                isRecurring = true
                frequency = recurrence.frequency
                selectedDays = Set(recurrence.daysOfWeek)
            }
        }
    }

    // MARK: - Presets

    private var presetRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                presetButton("Today", date: Date.now.startOfDay)
                presetButton("Tomorrow", date: .tomorrow)
                presetButton("This Weekend", date: .thisWeekend)
                presetButton("Next Week", date: .nextWeek)
            }
        }
    }

    private func presetButton(_ title: String, date: Date) -> some View {
        let isSelected = Calendar.current.isDate(pickerDate, inSameDayAs: date)
        return Button {
            pickerDate = date
        } label: {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor.opacity(0.15) : Color(.systemGray6))
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Recurrence

    private var recurrenceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Repeat", isOn: $isRecurring)

            if isRecurring {
                Picker("Frequency", selection: $frequency) {
                    ForEach(RecurrenceFrequency.allCases, id: \.self) { freq in
                        Text(freq.label).tag(freq)
                    }
                }
                .pickerStyle(.segmented)

                if frequency == .weekly {
                    weekdayPicker
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var weekdayPicker: some View {
        let labels = ["S", "M", "T", "W", "T", "F", "S"]
        return HStack(spacing: 8) {
            ForEach(1...7, id: \.self) { day in
                let isSelected = selectedDays.contains(day)
                Button {
                    if isSelected { selectedDays.remove(day) }
                    else { selectedDays.insert(day) }
                } label: {
                    Text(labels[day - 1])
                        .font(.caption.bold())
                        .frame(width: 32, height: 32)
                        .background(isSelected ? Color.accentColor : Color(.systemGray5))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Actions

    private func applyAndDismiss() {
        selectedDate = pickerDate.startOfDay
        if isRecurring {
            selectedRecurrence = SelectedRecurrence(
                frequency: frequency,
                daysOfWeek: frequency == .weekly ? Array(selectedDays).sorted() : []
            )
        } else {
            selectedRecurrence = nil
        }
        dismiss()
    }
}

#Preview {
    DateRecurrenceSheet(
        selectedDate: .constant(nil),
        selectedRecurrence: .constant(nil)
    )
}
