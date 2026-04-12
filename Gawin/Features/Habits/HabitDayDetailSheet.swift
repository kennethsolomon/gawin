import SwiftData
import SwiftUI

struct HabitDayDetailSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let checkIn: HabitCheckIn

    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Date") {
                    Text(checkIn.date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                        .foregroundStyle(.secondary)
                }

                Section("Completions") {
                    Text("\(checkIn.completedCount)×")
                }

                Section("Notes") {
                    TextField("Add a note for this day...", text: $notes, axis: .vertical)
                        .lineLimit(4...)
                }
            }
            .navigationTitle("Check-in Detail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { saveAndDismiss() }
                }
            }
            .onAppear { notes = checkIn.notes ?? "" }
        }
    }

    private func saveAndDismiss() {
        let trimmed = notes.trimmingCharacters(in: .whitespaces)
        checkIn.notes = trimmed.isEmpty ? nil : trimmed
        checkIn.syncStatus = .pending
        checkIn.updatedAt = .now
        try? modelContext.save()
        dismiss()
    }
}
