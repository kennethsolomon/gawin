import AppIntents
import SwiftUI
import WidgetKit

struct TodayEntry: TimelineEntry {
    let date: Date
    let tasks: [TaskSnapshot]
    let overdueCount: Int
    let totalActive: Int
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, tasks: [
            TaskSnapshot(id: "", title: "Sample task", priorityRaw: 0, projectName: "Work"),
        ], overdueCount: 0, totalActive: 5)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        Task { @MainActor in
            let tasks = WidgetDataProvider.fetchTodayTasks()
            let overdue = WidgetDataProvider.fetchOverdueCount()
            let total = WidgetDataProvider.fetchTotalActiveCount()
            completion(TodayEntry(date: .now, tasks: tasks, overdueCount: overdue, totalActive: total))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        Task { @MainActor in
            let tasks = WidgetDataProvider.fetchTodayTasks()
            let overdue = WidgetDataProvider.fetchOverdueCount()
            let total = WidgetDataProvider.fetchTotalActiveCount()
            let entry = TodayEntry(date: .now, tasks: tasks, overdueCount: overdue, totalActive: total)
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }
}

struct TodayWidgetView: View {
    var entry: TodayEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        default:
            mediumView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(.orange)
                Text("Today")
                    .font(.headline)
            }

            if entry.tasks.isEmpty {
                Spacer()
                Text("All clear!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(3), id: \.title) { task in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(priorityColor(task.priorityRaw))
                            .frame(width: 6, height: 6)
                        Text(task.title)
                            .font(.caption)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }

            HStack {
                if entry.overdueCount > 0 {
                    Text("\(entry.overdueCount) overdue")
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
                Spacer()
                Text("\(entry.tasks.count) tasks")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(.orange)
                Text("Today")
                    .font(.headline)
                Spacer()
                if entry.overdueCount > 0 {
                    Text("\(entry.overdueCount) overdue")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.red.opacity(0.1))
                        .clipShape(Capsule())
                }
                Text("\(entry.totalActive) total")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if entry.tasks.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "checkmark.circle")
                            .font(.title2)
                            .foregroundStyle(.green)
                        Text("All clear for today!")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
            } else {
                ForEach(entry.tasks.prefix(4), id: \.title) { task in
                    Button(intent: CompleteTaskIntent(taskSupabaseID: task.id)) {
                        HStack(spacing: 8) {
                            Image(systemName: "circle")
                                .font(.caption)
                                .foregroundStyle(priorityColor(task.priorityRaw))
                            Text(task.title)
                                .font(.subheadline)
                                .lineLimit(1)
                            Spacer()
                            if let project = task.projectName {
                                Text(project)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(task.id.isEmpty)
                }
            }

            Spacer(minLength: 0)
        }
        .padding()
        .widgetURL(URL(string: "gawin://today"))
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

struct TodayWidget: Widget {
    let kind = "TodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("See today's tasks at a glance")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
