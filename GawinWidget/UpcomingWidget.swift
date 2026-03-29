import SwiftUI
import WidgetKit

struct UpcomingEntry: TimelineEntry {
    let date: Date
    let groups: [(date: Date, tasks: [TaskSnapshot])]
}

struct UpcomingProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpcomingEntry {
        UpcomingEntry(date: .now, groups: [
            (.now, [TaskSnapshot(id: "", title: "Sample task", priorityRaw: 2, projectName: "Work")]),
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (UpcomingEntry) -> Void) {
        Task { @MainActor in
            let groups = WidgetDataProvider.fetchUpcomingTasks()
            completion(UpcomingEntry(date: .now, groups: groups))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingEntry>) -> Void) {
        Task { @MainActor in
            let groups = WidgetDataProvider.fetchUpcomingTasks()
            let entry = UpcomingEntry(date: .now, groups: groups)
            let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: .now)!
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }
}

struct UpcomingWidgetView: View {
    var entry: UpcomingEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "calendar")
                    .foregroundStyle(.blue)
                Text("Upcoming")
                    .font(.headline)
                Spacer()
            }

            if entry.groups.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Text("Nothing scheduled")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(entry.groups.prefix(3), id: \.date) { group in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(formatDate(group.date))
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                        ForEach(group.tasks.prefix(2), id: \.title) { task in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(priorityColor(task.priorityRaw))
                                    .frame(width: 5, height: 5)
                                Text(task.title)
                                    .font(.caption)
                                    .lineLimit(1)
                            }
                        }
                        if group.tasks.count > 2 {
                            Text("+\(group.tasks.count - 2) more")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding()
    }

    private func formatDate(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }

    private func priorityColor(_ raw: Int) -> Color {
        switch raw {
        case 1: return .blue
        case 2: return .yellow
        case 3: return .orange
        case 4: return .red
        default: return .gray
        }
    }
}

struct UpcomingWidget: Widget {
    let kind = "UpcomingWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UpcomingProvider()) { entry in
            UpcomingWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Upcoming")
        .description("See your upcoming tasks for the week")
        .supportedFamilies([.systemMedium])
    }
}
