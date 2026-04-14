import SwiftUI

struct RecurrenceEditorSheet: View {
    let current: RecurringRule?
    let onSave: (SelectedRecurrence?, Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var isRecurring = false
    @State private var frequency: RecurrenceFrequency = .weekly
    @State private var selectedDays: Set<Int> = []
    @State private var showApplyDialog = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    recurrenceSection

                    if isRecurring && current != nil {
                        Text("Changes apply to this task and all future occurrences")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                    }

                    if current != nil {
                        removeButton
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle(current == nil ? "Add Recurrence" : "Edit Recurrence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { handleDone() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog("Apply Changes To", isPresented: $showApplyDialog, titleVisibility: .visible) {
                Button("This and all future tasks") {
                    onSave(selection, true)
                    dismiss()
                }
                Button("This task only") {
                    onSave(selection, false)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .onAppear { prefill() }
    }

    // MARK: - Recurrence UI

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
        .padding(.horizontal)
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

    private var removeButton: some View {
        Button(role: .destructive) {
            onSave(nil, true)
            dismiss()
        } label: {
            Label("Remove Recurrence", systemImage: "xmark.circle")
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)
    }

    // MARK: - Helpers

    private var selection: SelectedRecurrence? {
        guard isRecurring else { return nil }
        return SelectedRecurrence(
            frequency: frequency,
            daysOfWeek: frequency == .weekly ? Array(selectedDays).sorted() : []
        )
    }

    private func prefill() {
        guard let rule = current else { return }
        isRecurring = true
        frequency = rule.frequency
        selectedDays = Set(rule.daysOfWeek)
    }

    private func handleDone() {
        if current == nil {
            // Adding new — no dialog needed
            onSave(selection, true)
            dismiss()
        } else if !isRecurring {
            // Toggled off existing rule — treat as remove
            onSave(nil, true)
            dismiss()
        } else {
            // Editing existing — show scope dialog
            showApplyDialog = true
        }
    }
}

#Preview {
    RecurrenceEditorSheet(current: nil) { _, _ in }
}
