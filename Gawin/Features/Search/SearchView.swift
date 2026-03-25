import SwiftData
import SwiftUI

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GawinTask.createdAt, order: .reverse) private var allTasks: [GawinTask]
    @State private var searchText = ""

    private var filteredTasks: [GawinTask] {
        guard !searchText.isEmpty else { return [] }
        let query = searchText.lowercased()
        return allTasks.filter {
            $0.title.lowercased().contains(query) ||
            $0.taskDescription.lowercased().contains(query)
        }
    }

    var body: some View {
        List {
            if filteredTasks.isEmpty && !searchText.isEmpty {
                ContentUnavailableView.search(text: searchText)
            } else {
                ForEach(filteredTasks) { task in
                    NavigationLink {
                        TaskDetailView(task: task)
                    } label: {
                        TaskRowView(task: task) {
                            completeTask(task)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $searchText, prompt: "Search tasks")
        .navigationTitle("Search")
    }

    private func completeTask(_ task: GawinTask) {
        withAnimation {
            task.isCompleted = true
            task.completedAt = .now
            try? modelContext.save()
        }
    }
}

#Preview {
    NavigationStack {
        SearchView()
    }
    .modelContainer(PreviewContainer.sample)
}
