import SwiftData
import SwiftUI

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil }, sort: \GawinTask.createdAt, order: .reverse) private var allTasks: [GawinTask]
    @State private var searchText = ""
    @State private var completionService: TaskCompletionService?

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
            if searchText.isEmpty {
                ContentUnavailableView {
                    SwiftUI.Label("Search tasks", systemImage: "magnifyingglass")
                } description: {
                    Text("Find tasks by title or description")
                }
            } else if filteredTasks.isEmpty {
                ContentUnavailableView.search(text: searchText)
            } else {
                ForEach(filteredTasks) { task in
                    NavigationLink {
                        TaskDetailView(task: task)
                    } label: {
                        TaskRowView(task: task) {
                            completionService?.completeTask(task)
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            completionService?.completeTask(task)
                        } label: {
                            Label("Done", systemImage: "checkmark.circle.fill")
                        }
                        .tint(.green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            completionService?.deleteTask(task)
                        } label: {
                            Label("Delete", systemImage: "trash.fill")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $searchText, prompt: "Search tasks")
        .navigationTitle("Search")
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }
}

#Preview {
    NavigationStack {
        SearchView()
    }
    .modelContainer(PreviewContainer.sample)
}
