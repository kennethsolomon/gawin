import SwiftData
import SwiftUI

struct AddFilterSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.name) private var projects: [Project]
    @Query(filter: #Predicate<TaskLabel> { $0.deletedAt == nil }, sort: \TaskLabel.name) private var labels: [TaskLabel]

    @State private var name = ""
    @State private var selectedPriority: Priority?
    @State private var selectedDateRange: FilterCriteria.DateRange?
    @State private var selectedProjectName: String?
    @State private var selectedLabelName: String?
    @State private var completionStatus: CompletionChoice = .active

    private enum CompletionChoice: String, CaseIterable {
        case active = "Active"
        case completed = "Completed"
        case all = "All"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Filter name", text: $name)
                }

                Section("Status") {
                    Picker("Show", selection: $completionStatus) {
                        ForEach(CompletionChoice.allCases, id: \.self) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Priority") {
                    Picker("Priority", selection: $selectedPriority) {
                        Text("Any").tag(nil as Priority?)
                        ForEach(Priority.allCases.filter { $0 != .none }) { p in
                            SwiftUI.Label(p.label, systemImage: p.iconName).tag(p as Priority?)
                        }
                    }
                }

                Section("Due Date") {
                    Picker("Date Range", selection: $selectedDateRange) {
                        Text("Any").tag(nil as FilterCriteria.DateRange?)
                        Text("Today").tag(FilterCriteria.DateRange.today as FilterCriteria.DateRange?)
                        Text("This Week").tag(FilterCriteria.DateRange.thisWeek as FilterCriteria.DateRange?)
                        Text("Overdue").tag(FilterCriteria.DateRange.overdue as FilterCriteria.DateRange?)
                        Text("No Due Date").tag(FilterCriteria.DateRange.noDueDate as FilterCriteria.DateRange?)
                    }
                }

                Section("Project") {
                    Picker("Project", selection: $selectedProjectName) {
                        Text("Any").tag(nil as String?)
                        ForEach(projects) { p in
                            SwiftUI.Label(p.name, systemImage: p.icon).tag(p.name as String?)
                        }
                    }
                }

                Section("Label") {
                    Picker("Label", selection: $selectedLabelName) {
                        Text("Any").tag(nil as String?)
                        ForEach(labels) { l in
                            Text(l.name).tag(l.name as String?)
                        }
                    }
                }
            }
            .navigationTitle("New Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        var criteria = FilterCriteria()
        criteria.priorityRawValue = selectedPriority?.rawValue
        criteria.dueDateRange = selectedDateRange
        criteria.projectName = selectedProjectName
        criteria.labelName = selectedLabelName

        switch completionStatus {
        case .active: criteria.isCompleted = false
        case .completed: criteria.isCompleted = true
        case .all: criteria.isCompleted = nil
        }

        let jsonData = try? JSONEncoder().encode(criteria)
        let jsonString = jsonData.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let filter = Filter(
            name: name.trimmingCharacters(in: .whitespaces),
            criteriaJSON: jsonString
        )
        modelContext.insert(filter)
        dismiss()
    }
}

#Preview {
    AddFilterSheet()
        .modelContainer(PreviewContainer.sample)
}
