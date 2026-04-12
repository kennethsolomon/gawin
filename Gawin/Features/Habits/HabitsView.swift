import SwiftData
import SwiftUI

struct HabitsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Habit> { $0.deletedAt == nil }, sort: \Habit.name) private var habits: [Habit]

    @State private var showAddHabit = false
    @State private var selectedDate: Date? = nil
    @State private var displayedMonth = Calendar.current.startOfMonth(for: Date())

    private var allCheckInDates: [Date] {
        habits.flatMap { $0.checkIns.filter { $0.deletedAt == nil }.map { $0.date } }
    }

    var body: some View {
        Group {
            if habits.isEmpty {
                emptyState
            } else {
                VStack(spacing: 0) {
                    HabitsCalendarView(
                        checkInDates: allCheckInDates,
                        selectedDate: $selectedDate,
                        displayedMonth: $displayedMonth
                    )
                    .background(Color(.systemBackground))

                    Divider()

                    habitsList
                }
            }
        }
        .navigationTitle("Habits")
        .toolbar {
            if !habits.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAddHabit = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showAddHabit) {
            AddHabitSheet()
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                icon: "figure.walk.circle",
                title: "No Habits Yet",
                subtitle: "Start building habits and track your streaks."
            )
            Button("Add Habit") { showAddHabit = true }
                .buttonStyle(.borderedProminent)
        }
    }

    // MARK: - Habits List

    @ViewBuilder
    private var habitsList: some View {
        if let date = selectedDate {
            dateFilteredList(for: date)
        } else {
            allHabitsList
        }
    }

    private func dateFilteredList(for date: Date) -> some View {
        List {
            Section {
                HStack {
                    Text(date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") { selectedDate = nil }
                        .font(.subheadline)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            ForEach(habits) { habit in
                NavigationLink(destination: HabitDetailView(habit: habit, contextDate: date)) {
                    HabitDateRow(
                        habit: habit,
                        date: date,
                        onToggle: { toggleCheckIn(habit: habit, on: date) }
                    )
                }
            }
        }
        .listStyle(.plain)
    }

    private var allHabitsList: some View {
        List {
            ForEach(habits) { habit in
                NavigationLink(destination: HabitDetailView(habit: habit)) {
                    HabitRowView(habit: habit, onCheckIn: { checkIn(habit) })
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { deleteHabit(habit) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: - Actions

    private func checkIn(_ habit: Habit) {
        let today = Calendar.current.startOfDay(for: Date())
        let alreadyCheckedIn = habit.checkIns.contains {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == today
        }
        guard !alreadyCheckedIn else { return }
        let ci = HabitCheckIn(date: today)
        ci.habit = habit
        modelContext.insert(ci)
        habit.updatedAt = .now
        habit.syncStatus = .pending
        try? modelContext.save()
    }

    private func toggleCheckIn(habit: Habit, on date: Date) {
        let startOfDay = Calendar.current.startOfDay(for: date)
        if let existing = habit.checkIns.first(where: {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == startOfDay
        }) {
            existing.deletedAt = .now
            existing.syncStatus = .pending
        } else {
            let ci = HabitCheckIn(date: startOfDay)
            ci.habit = habit
            modelContext.insert(ci)
            habit.updatedAt = .now
            habit.syncStatus = .pending
        }
        try? modelContext.save()
    }

    private func deleteHabit(_ habit: Habit) {
        HabitNotificationService.cancelReminder(for: habit)
        habit.deletedAt = .now
        habit.syncStatus = .pending
        try? modelContext.save()
    }
}

// MARK: - HabitRowView

struct HabitRowView: View {
    let habit: Habit
    let onCheckIn: () -> Void

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private var checkInDates: [Date] {
        habit.checkIns.filter { $0.deletedAt == nil }.map { $0.date }
    }

    private var isCompletedToday: Bool {
        HabitStreakEngine.isCompletedToday(checkIns: checkInDates, today: today)
    }

    private var currentStreak: Int {
        HabitStreakEngine.currentStreak(checkIns: checkInDates, frequency: habit.frequency, today: today)
    }

    var body: some View {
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
                    .font(.body.weight(.medium))
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.caption2)
                        .foregroundStyle(currentStreak > 0 ? .orange : .secondary)
                    Text("\(currentStreak) \(habit.frequency == .daily ? "day" : habit.frequency == .weekly ? "week" : "month") streak")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(habit.frequency.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button(action: onCheckIn) {
                Image(systemName: isCompletedToday ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isCompletedToday ? Color(hex: habit.colorHex) : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(isCompletedToday)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - HabitDateRow

struct HabitDateRow: View {
    let habit: Habit
    let date: Date
    let onToggle: () -> Void

    private var isCheckedIn: Bool {
        let start = Calendar.current.startOfDay(for: date)
        return habit.checkIns.contains {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == start
        }
    }

    var body: some View {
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
                    .font(.body.weight(.medium))
                Text(habit.frequency.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: onToggle) {
                Image(systemName: isCheckedIn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isCheckedIn ? Color(hex: habit.colorHex) : .secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}
