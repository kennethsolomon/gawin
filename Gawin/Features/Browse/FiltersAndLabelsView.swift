import SwiftData
import SwiftUI

struct FiltersAndLabelsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Filter.name) private var allFilters: [Filter]
    @Query(filter: #Predicate<TaskLabel> { $0.deletedAt == nil }, sort: \TaskLabel.name) private var labels: [TaskLabel]

    @State private var showAddFilter = false
    @State private var showAddLabel = false
    @State private var editMode: EditMode = .inactive

    private var sortedLabels: [TaskLabel] {
        labels.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
    }

    private var sortedFilters: [Filter] {
        allFilters.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
    }

    var body: some View {
        List {
            Section("Filters") {
                if sortedFilters.isEmpty {
                    Text("No filters yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sortedFilters) { filter in
                        NavigationLink {
                            FilterResultsView(filter: filter)
                        } label: {
                            HStack {
                                Image(systemName: filter.isLocked == true ? "flag.fill" : "line.3.horizontal.decrease.circle")
                                    .foregroundStyle(filter.isLocked == true ? priorityColor(for: filter) : Color.accentColor)
                                Text(filter.name)
                                Spacer()
                                if filter.isLocked == true {
                                    Image(systemName: "lock")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                if filter.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.caption)
                                        .foregroundStyle(.yellow)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            if filter.isLocked != true {
                                Button(role: .destructive) {
                                    modelContext.delete(filter)
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                filter.isFavorite.toggle()
                            } label: {
                                SwiftUI.Label(
                                    filter.isFavorite ? "Unfavorite" : "Favorite",
                                    systemImage: filter.isFavorite ? "star.slash" : "star"
                                )
                            }
                            .tint(.yellow)
                        }
                    }
                    .onMove { source, destination in
                        moveFilters(from: source, to: destination)
                    }
                }

                Button {
                    showAddFilter = true
                } label: {
                    SwiftUI.Label("Add Filter", systemImage: "plus")
                        .foregroundStyle(Color.accentColor)
                }
            }

            Section("Labels") {
                if sortedLabels.isEmpty {
                    Text("No labels yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sortedLabels) { label in
                        NavigationLink {
                            LabelDetailView(label: label)
                        } label: {
                            HStack {
                                Image(systemName: "tag")
                                    .foregroundStyle(Color(hex: label.colorHex))
                                Text(label.name)
                                Spacer()
                                if label.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.caption)
                                        .foregroundStyle(.yellow)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                label.deletedAt = .now
                                label.syncStatus = .pending
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                label.isFavorite.toggle()
                            } label: {
                                SwiftUI.Label(
                                    label.isFavorite ? "Unfavorite" : "Favorite",
                                    systemImage: label.isFavorite ? "star.slash" : "star"
                                )
                            }
                            .tint(.yellow)
                        }
                    }
                    .onMove { source, destination in
                        moveLabels(from: source, to: destination)
                    }
                }

                Button {
                    showAddLabel = true
                } label: {
                    SwiftUI.Label("Add Label", systemImage: "plus")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
        .navigationTitle("Filters & Labels")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(editMode == .active ? "Done" : "Edit") {
                    withAnimation {
                        editMode = editMode == .active ? .inactive : .active
                    }
                }
            }
        }
        .sheet(isPresented: $showAddFilter) {
            AddFilterSheet()
        }
        .sheet(isPresented: $showAddLabel) {
            AddLabelSheet()
        }
    }

    private func moveLabels(from source: IndexSet, to destination: Int) {
        var ordered = sortedLabels
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, label) in ordered.enumerated() {
            label.sortOrder = index
        }
    }

    private func moveFilters(from source: IndexSet, to destination: Int) {
        var ordered = sortedFilters
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, filter) in ordered.enumerated() {
            filter.sortOrder = index
        }
    }

    private func priorityColor(for filter: Filter) -> Color {
        guard let data = filter.criteriaJSON.data(using: .utf8),
              let criteria = try? JSONDecoder().decode(FilterCriteria.self, from: data),
              let raw = criteria.priorityRawValue,
              let p = Priority(rawValue: raw) else { return .secondary }
        return p.color
    }
}

#Preview {
    NavigationStack {
        FiltersAndLabelsView()
    }
    .modelContainer(PreviewContainer.sample)
}
