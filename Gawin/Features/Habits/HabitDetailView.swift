import SwiftData
import SwiftUI

struct HabitDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let habit: Habit
    var contextDate: Date? = nil

    @State private var displayedMonth: Date
    @State private var selectedCalendarDate: Date?
    @State private var showDayDetail = false
    @State private var showEditHabit = false
    @State private var showEditScope = false

    init(habit: Habit, contextDate: Date? = nil) {
        self.habit = habit
        self.contextDate = contextDate
        let initialMonth: Date
        if let cd = contextDate {
            initialMonth = Calendar.current.startOfMonth(for: cd)
        } else {
            initialMonth = Calendar.current.startOfMonth(for: Date())
        }
        _displayedMonth = State(initialValue: initialMonth)
        _selectedCalendarDate = State(initialValue: nil)
    }

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private var checkInDates: [Date] {
        habit.checkIns.filter { $0.deletedAt == nil }.map { $0.date }
    }

    private var currentStreak: Int {
        HabitStreakEngine.currentStreak(checkIns: checkInDates, frequency: habit.frequency, today: today)
    }

    private var longestStreak: Int {
        HabitStreakEngine.longestStreak(checkIns: checkInDates, frequency: habit.frequency)
    }

    var body: some View {
        VStack(spacing: 0) {
            detailHeader

            ScrollView {
                VStack(spacing: 24) {
                    habitHeader
                    streakStatsRow
                    monthCalendarCard
                }
                .padding()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            setMoreNavigationBarHidden(true)
        }
        .onDisappear {
            setMoreNavigationBarHidden(false)
        }
        .confirmationDialog("Edit Habit", isPresented: $showEditScope, titleVisibility: .visible) {
            Button("This Event") {
                selectedCalendarDate = contextDate
                showDayDetail = true
            }
            Button("This and Following Events") { showEditHabit = true }
            Button("All Events") { showEditHabit = true }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Which occurrences should be updated?")
        }
        .sheet(isPresented: $showEditHabit) {
            AddHabitSheet(editing: habit)
        }
        .sheet(isPresented: $showDayDetail, onDismiss: { selectedCalendarDate = nil }) {
            if let date = selectedCalendarDate {
                HabitDayDetailSheet(habit: habit, date: date)
            }
        }
    }

    // MARK: - Custom Header

    private var detailHeader: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            Spacer()
            Text(habit.name)
                .font(.headline)
            Spacer()
            Button("Edit") {
                if contextDate != nil {
                    showEditScope = true
                } else {
                    showEditHabit = true
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - UIKit Helpers

    private func setMoreNavigationBarHidden(_ hidden: Bool) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let tabBar = scene.windows.first?.rootViewController as? UITabBarController else { return }
        tabBar.moreNavigationController.navigationBar.isHidden = hidden
    }

    // MARK: - Header

    private var habitHeader: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(hex: habit.colorHex).opacity(0.15))
                    .frame(width: 64, height: 64)
                Image(systemName: habit.icon)
                    .font(.largeTitle)
                    .foregroundStyle(Color(hex: habit.colorHex))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(habit.name)
                    .font(.title2.bold())
                Text(habit.frequency.label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    // MARK: - Streak Stats

    private var streakStatsRow: some View {
        HStack(spacing: 0) {
            statCell(value: "\(currentStreak)", label: "Current Streak", icon: "flame.fill", color: .orange)
            Divider().frame(height: 44)
            statCell(value: "\(longestStreak)", label: "Longest Streak", icon: "trophy.fill", color: .yellow)
        }
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func statCell(value: String, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.title3.bold())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // MARK: - Monthly Calendar

    private var monthCalendarCard: some View {
        HabitsCalendarView(
            checkInDates: checkInDates,
            selectedDate: $selectedCalendarDate,
            displayedMonth: $displayedMonth,
            accentColor: Color(hex: habit.colorHex),
            disableFutureMonths: true
        )
        .onChange(of: selectedCalendarDate) { _, date in
            if date != nil { showDayDetail = true }
        }
        .padding(.vertical, 4)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}
