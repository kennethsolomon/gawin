import SwiftData
import SwiftUI

struct HabitDayDetailSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let habit: Habit
    let date: Date

    @State private var notes = ""

    private var existingCheckIn: HabitCheckIn? {
        let start = Calendar.current.startOfDay(for: date)
        return habit.checkIns.first {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == start
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                habitInfoSection
                completionSection
                if existingCheckIn != nil {
                    notesSection
                }
            }
            .navigationTitle("Check-in Detail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { saveAndDismiss() }
                }
            }
            .onAppear { notes = existingCheckIn?.notes ?? "" }
        }
    }

    // MARK: - Sections

    private var habitInfoSection: some View {
        Section {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color(hex: habit.colorHex).opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: habit.icon)
                        .font(.title3)
                        .foregroundStyle(Color(hex: habit.colorHex))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.name)
                        .font(.headline)
                    Text(date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var completionSection: some View {
        Section("Completion") {
            Toggle("Completed", isOn: Binding(
                get: { existingCheckIn != nil },
                set: { newValue in
                    if newValue { createCheckIn() } else { removeCheckIn() }
                }
            ))
            .tint(Color(hex: habit.colorHex))
        }
    }

    private var notesSection: some View {
        Section("Notes") {
            TextField("Add a note for this day...", text: $notes, axis: .vertical)
                .lineLimit(4...)
        }
    }

    // MARK: - Actions

    private func createCheckIn() {
        let startOfDay = Calendar.current.startOfDay(for: date)
        let ci = HabitCheckIn(date: startOfDay)
        ci.habit = habit
        modelContext.insert(ci)
        habit.updatedAt = .now
        habit.syncStatus = .pending
        try? modelContext.save()
    }

    private func removeCheckIn() {
        guard let ci = existingCheckIn else { return }
        ci.deletedAt = .now
        ci.syncStatus = .pending
        try? modelContext.save()
    }

    private func saveAndDismiss() {
        if let ci = existingCheckIn {
            let trimmed = notes.trimmingCharacters(in: .whitespaces)
            ci.notes = trimmed.isEmpty ? nil : trimmed
            ci.syncStatus = .pending
            ci.updatedAt = .now
            try? modelContext.save()
        }
        dismiss()
    }
}
