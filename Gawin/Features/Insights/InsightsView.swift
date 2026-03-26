import SwiftUI
import SwiftData

struct InsightsView: View {
    @Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil })
    private var allTasks: [GawinTask]

    private var hasAnyCompletions: Bool {
        allTasks.contains { $0.isCompleted }
    }

    var body: some View {
        Group {
            if hasAnyCompletions {
                statsContent
            } else {
                EmptyStateView(
                    icon: "chart.bar",
                    title: "No data yet",
                    subtitle: "Complete tasks to see your productivity stats"
                )
            }
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Stats Content

    private var statsContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    streakCard
                    busiestDayCard
                }
                weeklyCard
                completionRateCard
                projectsSection
            }
            .padding(16)
        }
    }

    // MARK: - Streak Card

    private var streakCard: some View {
        let streak = InsightsEngine.currentStreak(allTasks)
        return VStack(spacing: 8) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            Text("\(streak)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
            Text("day streak")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) day streak")
    }

    // MARK: - Busiest Day Card

    private var busiestDayCard: some View {
        let result = InsightsEngine.busiestDayOfWeek(allTasks)
        return VStack(spacing: 8) {
            Image(systemName: "star.fill")
                .font(.title2)
                .foregroundStyle(.yellow)
            Text(result?.name ?? "—")
                .font(.headline)
                .fontWeight(.bold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("most productive")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            result.map { "Most productive day: \($0.name), \($0.count) completions" }
                ?? "No data yet"
        )
    }

    // MARK: - Weekly Card

    private var weeklyCard: some View {
        let thisWeek = InsightsEngine.completionsThisWeek(allTasks)
        let lastWeek = InsightsEngine.completionsLastWeek(allTasks)
        let delta = thisWeek - lastWeek
        return HStack(spacing: 16) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(thisWeek) completed this week")
                    .font(.headline)
                Group {
                    if delta > 0 {
                        Label("+\(delta) from last week", systemImage: "arrow.up")
                            .foregroundStyle(.green)
                    } else if delta < 0 {
                        Label("\(delta) from last week", systemImage: "arrow.down")
                            .foregroundStyle(.red)
                    } else {
                        Text("Same as last week")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(thisWeek) completed this week, "
            + (delta > 0 ? "up \(delta)" : delta < 0 ? "down \(abs(delta))" : "same")
            + " from last week"
        )
    }

    // MARK: - Completion Rate Card

    private var completionRateCard: some View {
        let rate = InsightsEngine.completionRateThisWeek(allTasks)
        let percentage = Int(rate * 100)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "target")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                Text("\(percentage)% completion rate this week")
                    .font(.headline)
                Spacer()
            }
            ProgressView(value: rate)
                .tint(rate >= 0.8 ? .green : rate >= 0.5 ? .yellow : .red)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percentage) percent completion rate this week")
    }

    // MARK: - Projects Section

    private var projectsSection: some View {
        let stats = InsightsEngine.byProject(allTasks)
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(title: "By Project", icon: "folder.fill")
            VStack(spacing: 8) {
                ForEach(stats) { stat in
                    projectRow(stat: stat)
                }
            }
        }
    }

    private func projectRow(stat: InsightsEngine.ProjectStat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle()
                    .fill(Color(hex: stat.colorHex))
                    .frame(width: 8, height: 8)
                Text(stat.name)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(stat.completed)/\(stat.total)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(Int(stat.completionRate * 100))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(stat.completionRate >= 0.8 ? .green : .primary)
            }
            ProgressView(value: stat.completionRate)
                .tint(Color(hex: stat.colorHex))
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(stat.name): \(stat.completed) of \(stat.total) tasks completed, "
            + "\(Int(stat.completionRate * 100)) percent"
        )
    }
}

#Preview {
    NavigationStack {
        InsightsView()
    }
    .modelContainer(PreviewContainer.sample)
}
