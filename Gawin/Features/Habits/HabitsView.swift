import SwiftData
import SwiftUI

struct HabitsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Habit> { $0.deletedAt == nil }, sort: \Habit.name) private var habits: [Habit]

    @State private var showAddHabit = false
    @State private var habitToEdit: Habit? = nil
    @State private var selectedDate: Date? = nil
    @State private var displayedMonth = Calendar.current.startOfMonth(for: Date())

    // MARK: - Computed

    private var allCheckInDates: [Date] {
        habits.flatMap { $0.checkIns.filter { $0.deletedAt == nil }.map { $0.date } }
    }

    private var referenceDate: Date {
        selectedDate ?? Calendar.current.startOfDay(for: Date())
    }

    private func isCompleted(_ habit: Habit, on date: Date) -> Bool {
        let start = Calendar.current.startOfDay(for: date)
        return habit.checkIns.contains {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == start
        }
    }

    private var pendingHabits: [Habit] { habits.filter { !isCompleted($0, on: referenceDate) } }
    private var doneHabits: [Habit] { habits.filter { isCompleted($0, on: referenceDate) } }

    // MARK: - Body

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
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                EmptyView()
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !habits.isEmpty {
                    todayStatsBadge
                }
                Button { showAddHabit = true } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .onAppear {
            NotificationCenter.default.post(name: .habitsTabActive, object: nil)
            removeMoreNavBackButton()
        }
        .onDisappear {
            NotificationCenter.default.post(name: .habitsTabInactive, object: nil)
        }
        .sheet(isPresented: $showAddHabit) {
            AddHabitSheet()
        }
        .sheet(item: $habitToEdit) { habit in
            AddHabitSheet(editing: habit)
        }
    }

    // MARK: - Today Stats Badge

    @ViewBuilder
    private var todayStatsBadge: some View {
        let done = doneHabits.count
        let total = habits.count
        if done > 0 {
            HStack(spacing: 3) {
                Image(systemName: done == total ? "checkmark.circle.fill" : "circle.dotted.circle")
                    .font(.caption)
                    .foregroundStyle(done == total ? .green : .secondary)
                Text("\(done)/\(total)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.quaternary, in: Capsule())
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        EmptyStateView(
            icon: "figure.walk.circle",
            title: "No Habits Yet",
            subtitle: "Start building habits and track your streaks."
        )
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

            if !pendingHabits.isEmpty {
                Section {
                    ForEach(pendingHabits) { habit in
                        NavigationLink(destination: HabitDetailView(habit: habit, contextDate: date)) {
                            HabitDateRow(habit: habit, date: date, isDone: false,
                                         onToggle: { toggleCheckIn(habit: habit, on: date) })
                        }
                    }
                }
            }

            if !doneHabits.isEmpty {
                Section("Done") {
                    ForEach(doneHabits) { habit in
                        NavigationLink(destination: HabitDetailView(habit: habit, contextDate: date)) {
                            HabitDateRow(habit: habit, date: date, isDone: true,
                                         onToggle: { toggleCheckIn(habit: habit, on: date) })
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    private var allHabitsList: some View {
        List {
            if !pendingHabits.isEmpty {
                ForEach(pendingHabits) { habit in
                    NavigationLink(destination: HabitDetailView(habit: habit)) {
                        HabitRowView(habit: habit, isDone: false, onCheckIn: { checkIn(habit) })
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { habitToEdit = habit } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deleteHabit(habit) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }

            if !doneHabits.isEmpty {
                Section("Done") {
                    ForEach(doneHabits) { habit in
                        NavigationLink(destination: HabitDetailView(habit: habit)) {
                            HabitRowView(habit: habit, isDone: true, onCheckIn: {})
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { habitToEdit = habit } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: - Actions

    /// Removes the back button injected by iOS's More navigation controller.
    /// SwiftUI's .navigationBarBackButtonHidden doesn't reach that UIKit layer.
    private func removeMoreNavBackButton() {
        DispatchQueue.main.async {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let rootVC = windowScene.windows.first?.rootViewController else { return }
            func findTabVC(_ vc: UIViewController) -> UITabBarController? {
                if let t = vc as? UITabBarController { return t }
                return vc.children.lazy.compactMap { findTabVC($0) }.first
            }
            if let tabVC = findTabVC(rootVC) {
                let moreNav = tabVC.moreNavigationController
                moreNav.topViewController?.navigationItem.hidesBackButton = true
                moreNav.topViewController?.navigationItem.leftBarButtonItems = []
                moreNav.topViewController?.navigationItem.leftBarButtonItem = nil
            }
        }
    }

    private func checkIn(_ habit: Habit) {
        let today = Calendar.current.startOfDay(for: Date())
        guard !habit.checkIns.contains(where: {
            $0.deletedAt == nil && Calendar.current.startOfDay(for: $0.date) == today
        }) else { return }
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
    var isDone: Bool = false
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
                    .fill(Color(hex: habit.colorHex).opacity(isDone ? 0.08 : 0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: habit.icon)
                    .font(.title3)
                    .foregroundStyle(Color(hex: habit.colorHex).opacity(isDone ? 0.5 : 1.0))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.body.weight(.medium))
                    .strikethrough(isDone, color: .secondary)
                    .foregroundStyle(isDone ? .secondary : .primary)
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.caption2)
                        .foregroundStyle(currentStreak > 0 ? .orange : .secondary)
                        .opacity(isDone ? 0.5 : 1.0)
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
            .disabled(isCompletedToday || isDone)
        }
        .padding(.vertical, 4)
        .opacity(isDone ? 0.75 : 1.0)
    }
}

// MARK: - HabitDateRow

struct HabitDateRow: View {
    let habit: Habit
    let date: Date
    var isDone: Bool = false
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
                    .fill(Color(hex: habit.colorHex).opacity(isDone ? 0.08 : 0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: habit.icon)
                    .font(.title3)
                    .foregroundStyle(Color(hex: habit.colorHex).opacity(isDone ? 0.5 : 1.0))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.body.weight(.medium))
                    .strikethrough(isDone, color: .secondary)
                    .foregroundStyle(isDone ? .secondary : .primary)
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
        .opacity(isDone ? 0.75 : 1.0)
    }
}
