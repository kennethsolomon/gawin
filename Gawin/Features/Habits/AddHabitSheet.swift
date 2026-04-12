import SwiftData
import SwiftUI

struct AddHabitSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let editing: Habit?

    @State private var name = ""
    @State private var frequency: HabitFrequency = .daily
    @State private var selectedColor = "#34C759"
    @State private var selectedIcon = "checkmark.circle"
    @State private var cueNote = ""
    @State private var rewardNote = ""
    @State private var targetCount = 1
    @State private var enableReminder = false
    @State private var reminderTime = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()

    init(editing: Habit? = nil) {
        self.editing = editing
    }

    private let presetColors = [
        "#34C759", "#007AFF", "#FF3B30", "#FF9500",
        "#FFCC00", "#AF52DE", "#5AC8FA", "#FF2D55",
        "#E5C07B", "#98C379",
    ]

    private let presetIcons = [
        "checkmark.circle", "figure.walk", "heart.fill", "brain.head.profile",
        "book.fill", "drop.fill", "moon.fill", "sun.max.fill",
        "dumbbell.fill", "fork.knife", "music.note", "pencil",
        "bicycle", "flame.fill", "leaf.fill", "star.fill",
    ]

    private var isEditing: Bool { editing != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Habit name", text: $name)
                }

                Section("Frequency") {
                    Picker("Frequency", selection: $frequency) {
                        ForEach(HabitFrequency.allCases, id: \.self) { f in
                            Text(f.label).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(presetColors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 36, height: 36)
                                .overlay {
                                    if hex == selectedColor {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.white)
                                            .font(.caption.bold())
                                    }
                                }
                                .onTapGesture { selectedColor = hex }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(presetIcons, id: \.self) { icon in
                            Image(systemName: icon)
                                .font(.title3)
                                .frame(width: 36, height: 36)
                                .foregroundStyle(icon == selectedIcon ? Color(hex: selectedColor) : .primary)
                                .background(icon == selectedIcon ? Color(hex: selectedColor).opacity(0.15) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture { selectedIcon = icon }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Motivation (optional)") {
                    TextField("Cue — what triggers this habit?", text: $cueNote)
                    TextField("Reward — what do you get from it?", text: $rewardNote)
                }

                Section("Daily Target") {
                    Stepper("Complete \(targetCount)× per \(frequency == .daily ? "day" : frequency == .weekly ? "week" : "month")", value: $targetCount, in: 1...20)
                }

                Section("Reminder") {
                    Toggle("\(frequency.label) Reminder", isOn: $enableReminder)
                    if enableReminder {
                        DatePicker("Time", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    }
                }

                if isEditing {
                    Section {
                        Button(role: .destructive) { deleteHabit() } label: {
                            Label("Delete Habit", systemImage: "trash")
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Habit" : "New Habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Add") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { populateIfEditing() }
        }
    }

    // MARK: - Actions

    private func populateIfEditing() {
        guard let h = editing else { return }
        name = h.name
        frequency = h.frequency
        selectedColor = h.colorHex
        selectedIcon = h.icon
        cueNote = h.cueNote ?? ""
        rewardNote = h.rewardNote ?? ""
        targetCount = h.targetCount
        if let rt = h.reminderTime {
            enableReminder = true
            reminderTime = rt
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        if let h = editing {
            h.name = trimmed
            h.frequency = frequency
            h.colorHex = selectedColor
            h.icon = selectedIcon
            h.cueNote = cueNote.isEmpty ? nil : cueNote
            h.rewardNote = rewardNote.isEmpty ? nil : rewardNote
            h.targetCount = targetCount
            h.reminderTime = enableReminder ? reminderTime : nil
            h.syncStatus = .pending
            h.updatedAt = .now
            HabitNotificationService.cancelReminder(for: h)
            if enableReminder { HabitNotificationService.scheduleReminder(for: h) }
        } else {
            let habit = Habit(
                name: trimmed,
                frequency: frequency,
                colorHex: selectedColor,
                icon: selectedIcon,
                cueNote: cueNote.isEmpty ? nil : cueNote,
                rewardNote: rewardNote.isEmpty ? nil : rewardNote,
                targetCount: targetCount,
                reminderTime: enableReminder ? reminderTime : nil
            )
            modelContext.insert(habit)
            if enableReminder { HabitNotificationService.scheduleReminder(for: habit) }
        }

        try? modelContext.save()
        dismiss()
    }

    private func deleteHabit() {
        guard let h = editing else { return }
        HabitNotificationService.cancelReminder(for: h)
        h.deletedAt = .now
        h.syncStatus = .pending
        try? modelContext.save()
        dismiss()
    }
}
