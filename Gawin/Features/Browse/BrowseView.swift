import SwiftData
import SwiftUI

struct BrowseView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.sortOrder) private var projects: [Project]
    @Query(filter: #Predicate<TaskLabel> { $0.isFavorite && $0.deletedAt == nil }, sort: \TaskLabel.name)
    private var favoriteLabels: [TaskLabel]
    @Query(filter: #Predicate<Filter> { $0.isFavorite }, sort: \Filter.name)
    private var favoriteFilters: [Filter]
    @Query(filter: #Predicate<GawinTask> { $0.isInbox && !$0.isCompleted && $0.deletedAt == nil })
    private var inboxTasks: [GawinTask]
    @Query(filter: #Predicate<GawinTask> { !$0.isCompleted && $0.dueDate != nil && $0.deletedAt == nil })
    private var dueTasks: [GawinTask]

    @State private var showAddProject = false
    @State private var editMode: EditMode = .inactive

    private var userProjects: [Project] {
        projects.filter { $0.name != "Inbox" }
    }

    private var favoriteProjects: [Project] {
        userProjects.filter(\.isFavorite)
    }

    private var overdueCount: Int {
        dueTasks.filter { $0.isOverdue }.count
    }

    private var hasFavorites: Bool {
        !favoriteProjects.isEmpty || !favoriteLabels.isEmpty || !favoriteFilters.isEmpty
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    SearchView()
                } label: {
                    SwiftUI.Label("Search", systemImage: "magnifyingglass")
                }

                NavigationLink {
                    FiltersAndLabelsView()
                } label: {
                    SwiftUI.Label("Filters & Labels", systemImage: "line.3.horizontal.decrease.circle")
                }

                NavigationLink {
                    OverdueTasksView()
                } label: {
                    SwiftUI.Label {
                        HStack {
                            Text("Overdue")
                            Spacer()
                            if overdueCount > 0 {
                                Text("\(overdueCount)")
                                    .font(.caption)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.red)
                                    .clipShape(Capsule())
                            }
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                }

                NavigationLink {
                    CompletedTasksView()
                } label: {
                    SwiftUI.Label("Completed", systemImage: "checkmark.circle")
                }

                NavigationLink {
                    KanbanView()
                } label: {
                    SwiftUI.Label("Board", systemImage: "rectangle.split.3x1")
                }

                NavigationLink {
                    TemplatesView()
                } label: {
                    SwiftUI.Label("Templates", systemImage: "doc.on.doc")
                }
            }

            if hasFavorites {
                Section("Favorites") {
                    ForEach(favoriteProjects) { project in
                        NavigationLink {
                            ProjectDetailView(project: project)
                        } label: {
                            projectRow(project)
                        }
                        .swipeActions(edge: .trailing) {
                            if project.isLocked != true {
                                Button(role: .destructive) {
                                    modelContext.delete(project)
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                project.isFavorite = false
                            } label: {
                                SwiftUI.Label("Unfavorite", systemImage: "star.slash")
                            }
                            .tint(.yellow)
                        }
                    }
                    .onMove { source, destination in
                        moveFavoriteProjects(from: source, to: destination)
                    }

                    ForEach(favoriteLabels) { label in
                        HStack {
                            Image(systemName: "tag")
                                .foregroundStyle(Color(hex: label.colorHex))
                            Text(label.name)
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
                                label.isFavorite = false
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Unfavorite", systemImage: "star.slash")
                            }
                            .tint(.yellow)
                        }
                    }

                    ForEach(favoriteFilters) { filter in
                        HStack {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .foregroundStyle(Color.accentColor)
                            Text(filter.name)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                modelContext.delete(filter)
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                filter.isFavorite = false
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Unfavorite", systemImage: "star.slash")
                            }
                            .tint(.yellow)
                        }
                    }
                }
            }

            Section("Projects") {
                NavigationLink {
                    InboxView()
                } label: {
                    HStack {
                        Image(systemName: "tray")
                            .foregroundStyle(Color("GawinSecondary"))
                        Text("Inbox")
                        Spacer()
                        Text("\(inboxTasks.count)")
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                    }
                }

                ForEach(userProjects) { project in
                    NavigationLink {
                        ProjectDetailView(project: project)
                    } label: {
                        projectRow(project)
                    }
                    .swipeActions(edge: .trailing) {
                        if project.isLocked != true {
                            Button(role: .destructive) {
                                modelContext.delete(project)
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            project.isFavorite.toggle()
                        } label: {
                            SwiftUI.Label(
                                project.isFavorite ? "Unfavorite" : "Favorite",
                                systemImage: project.isFavorite ? "star.slash" : "star"
                            )
                        }
                        .tint(.yellow)
                    }
                }
                .onMove { source, destination in
                    moveProjects(from: source, to: destination)
                }

                Button {
                    showAddProject = true
                } label: {
                    SwiftUI.Label("Add Project", systemImage: "plus")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
        .navigationTitle("Browse")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(editMode == .active ? "Done" : "Edit") {
                    withAnimation {
                        editMode = editMode == .active ? .inactive : .active
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ProfileView()
                } label: {
                    Image(systemName: "person.circle")
                        .accessibilityLabel("Profile")
                }
            }
        }
        .sheet(isPresented: $showAddProject) {
            AddProjectSheet()
        }
    }

    private func moveProjects(from source: IndexSet, to destination: Int) {
        var ordered = userProjects
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, project) in ordered.enumerated() {
            project.sortOrder = index
        }
        try? modelContext.save()
    }

    private func moveFavoriteProjects(from source: IndexSet, to destination: Int) {
        var ordered = favoriteProjects
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, project) in ordered.enumerated() {
            project.sortOrder = index
        }
        try? modelContext.save()
    }

    private func projectRow(_ project: Project) -> some View {
        HStack {
            Image(systemName: project.icon)
                .foregroundStyle(Color(hex: project.colorHex))
            Text(project.name)
            Spacer()
            if project.isFavorite {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                    .accessibilityLabel("Favorite")
            }
            let count = project.tasks.filter { !$0.isCompleted }.count
            Text("\(count)")
                .foregroundStyle(.secondary)
                .font(.subheadline)
        }
    }
}

#Preview {
    NavigationStack {
        BrowseView()
    }
    .modelContainer(PreviewContainer.sample)
}
