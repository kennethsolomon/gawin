import SwiftData
import SwiftUI

struct AddFilterSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var filterType = "priority"
    @State private var priorityValue: Priority = .high
    @State private var dateRange: FilterCriteria.DateRange = .today

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Filter name", text: $name)
                }

                Section("Criteria") {
                    Picker("Filter by", selection: $filterType) {
                        Text("Priority").tag("priority")
                        Text("Due Date").tag("dueDate")
                    }

                    if filterType == "priority" {
                        Picker("Priority", selection: $priorityValue) {
                            ForEach(Priority.allCases.filter { $0 != .none }) { p in
                                Text(p.label).tag(p)
                            }
                        }
                    } else {
                        Picker("Date Range", selection: $dateRange) {
                            Text("Today").tag(FilterCriteria.DateRange.today)
                            Text("This Week").tag(FilterCriteria.DateRange.thisWeek)
                            Text("Overdue").tag(FilterCriteria.DateRange.overdue)
                            Text("No Due Date").tag(FilterCriteria.DateRange.noDueDate)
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
        if filterType == "priority" {
            criteria.priorityRawValue = priorityValue.rawValue
        } else {
            criteria.dueDateRange = dateRange
        }

        let jsonData = try? JSONEncoder().encode(criteria)
        let jsonString = jsonData.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let filter = Filter(
            name: name.trimmingCharacters(in: .whitespaces),
            criteriaJSON: jsonString
        )
        modelContext.insert(filter)
        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    AddFilterSheet()
        .modelContainer(PreviewContainer.sample)
}
