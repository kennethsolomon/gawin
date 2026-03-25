import SwiftData
import SwiftUI

struct FilterResultsView: View {
    @Environment(\.modelContext) private var modelContext
    let filter: Filter

    @Query private var allTasks: [GawinTask]
    @State private var completionService: TaskCompletionService?

    init(filter: Filter) {
        self.filter = filter
        self._allTasks = Query(sort: \GawinTask.dueDate)
    }

    private var criteria: FilterCriteria {
        guard let data = filter.criteriaJSON.data(using: .utf8),
              let c = try? JSONDecoder().decode(FilterCriteria.self, from: data) else {
            return FilterCriteria()
        }
        return c
    }

    private var filteredTasks: [GawinTask] {
        allTasks.filter { task in
            if let isCompleted = criteria.isCompleted, task.isCompleted != isCompleted { return false }

            if let priorityRaw = criteria.priorityRawValue,
               let p = Priority(rawValue: priorityRaw), task.priority != p { return false }

            if let projectName = criteria.projectName,
               task.project?.name != projectName { return false }

            if let labelName = criteria.labelName,
               !task.labels.contains(where: { $0.name == labelName }) { return false }

            if let dateRange = criteria.dueDateRange {
                let cal = Calendar.current
                let startOfDay = cal.startOfDay(for: .now)
                switch dateRange {
                case .today:
                    guard let due = task.dueDate, cal.isDateInToday(due) else { return false }
                case .thisWeek:
                    guard let due = task.dueDate, cal.isDate(due, equalTo: .now, toGranularity: .weekOfYear) else { return false }
                case .overdue:
                    guard let due = task.dueDate, due < startOfDay, !task.isCompleted else { return false }
                case .noDueDate:
                    guard task.dueDate == nil else { return false }
                }
            }

            return true
        }
    }

    var body: some View {
        Group {
            if filteredTasks.isEmpty {
                EmptyStateView(
                    icon: "line.3.horizontal.decrease.circle",
                    title: "No matching tasks",
                    subtitle: "Tasks matching this filter will appear here"
                )
            } else {
                List {
                    ForEach(filteredTasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) { completionService?.completeTask(task) }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(filter.name)
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}
