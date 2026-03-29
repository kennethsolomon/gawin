import SwiftUI
import WidgetKit

// MARK: - Shared Entry

struct LockScreenEntry: TimelineEntry {
    let date: Date
    let todayCount: Int
    let overdueCount: Int
    let nextTask: TaskSnapshot?
}

// MARK: - Provider

struct LockScreenProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockScreenEntry {
        LockScreenEntry(date: .now, todayCount: 3, overdueCount: 1, nextTask: TaskSnapshot(id: "", title: "Team standup", priorityRaw: 2, projectName: "Work"))
    }

    func getSnapshot(in context: Context, completion: @escaping (LockScreenEntry) -> Void) {
        Task { @MainActor in
            completion(makeEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockScreenEntry>) -> Void) {
        Task { @MainActor in
            let entry = makeEntry()
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }

    @MainActor
    private func makeEntry() -> LockScreenEntry {
        let todayTasks = WidgetDataProvider.fetchTodayTasks()
        let overdue = WidgetDataProvider.fetchOverdueCount()
        let next = WidgetDataProvider.fetchNextTask()
        return LockScreenEntry(date: .now, todayCount: todayTasks.count, overdueCount: overdue, nextTask: next)
    }
}

// MARK: - Views

struct LockScreenCircularView: View {
    let entry: LockScreenEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: entry.overdueCount > 0 ? "exclamationmark.circle" : "checkmark.circle")
                    .font(.title3)
                    .foregroundStyle(entry.overdueCount > 0 ? .red : .green)
                Text("\(entry.todayCount)")
                    .font(.caption.bold())
            }
        }
        .widgetURL(URL(string: "gawin://today"))
    }
}

struct LockScreenRectangularView: View {
    let entry: LockScreenEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Today", systemImage: "sun.max.fill")
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            if let next = entry.nextTask {
                Text(next.title)
                    .font(.caption)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
            } else {
                Text("All clear!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "gawin://today"))
    }
}

struct LockScreenInlineView: View {
    let entry: LockScreenEntry

    var body: some View {
        if entry.todayCount == 0 {
            Label("All clear today", systemImage: "checkmark")
        } else if entry.overdueCount > 0 {
            Label("\(entry.todayCount) tasks · \(entry.overdueCount) overdue", systemImage: "exclamationmark.circle")
        } else {
            Label("\(entry.todayCount) tasks today", systemImage: "sun.max.fill")
        }
    }
}

// MARK: - Widget

struct LockScreenWidget: Widget {
    let kind = "LockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LockScreenProvider()) { entry in
            LockScreenWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Gawin Today")
        .description("Tasks for today on your lock screen")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenWidgetView: View {
    let entry: LockScreenEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            LockScreenCircularView(entry: entry)
        case .accessoryRectangular:
            LockScreenRectangularView(entry: entry)
        case .accessoryInline:
            LockScreenInlineView(entry: entry)
        default:
            LockScreenRectangularView(entry: entry)
        }
    }
}
