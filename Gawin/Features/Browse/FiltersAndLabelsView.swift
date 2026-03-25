import SwiftData
import SwiftUI

struct FiltersAndLabelsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Filter.name) private var filters: [Filter]
    @Query(sort: \TaskLabel.name) private var labels: [TaskLabel]

    @State private var showAddFilter = false
    @State private var showAddLabel = false

    var body: some View {
        List {
            Section("Filters") {
                if filters.isEmpty {
                    Text("No filters yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filters) { filter in
                        NavigationLink {
                            FilterResultsView(filter: filter)
                        } label: {
                            HStack {
                                Image(systemName: "line.3.horizontal.decrease.circle")
                                    .foregroundStyle(Color.accentColor)
                                Text(filter.name)
                                Spacer()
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
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label(
                                    filter.isFavorite ? "Unfavorite" : "Favorite",
                                    systemImage: filter.isFavorite ? "star.slash" : "star"
                                )
                            }
                            .tint(.yellow)
                        }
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
                if labels.isEmpty {
                    Text("No labels yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(labels) { label in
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
                                modelContext.delete(label)
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                label.isFavorite.toggle()
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label(
                                    label.isFavorite ? "Unfavorite" : "Favorite",
                                    systemImage: label.isFavorite ? "star.slash" : "star"
                                )
                            }
                            .tint(.yellow)
                        }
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
        .navigationTitle("Filters & Labels")
        .sheet(isPresented: $showAddFilter) {
            AddFilterSheet()
        }
        .sheet(isPresented: $showAddLabel) {
            AddLabelSheet()
        }
    }
}

#Preview {
    NavigationStack {
        FiltersAndLabelsView()
    }
    .modelContainer(PreviewContainer.sample)
}
