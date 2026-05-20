import SwiftData
import SwiftUI

struct BrowseView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(UndoToastManager.self) private var undoToastManager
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
    @State private var projectToEdit: Project?
    @State private var editMode: EditMode = .inactive
    @State private var showExportSheet = false
    @State private var exportURLs: [URL] = []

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

            Section("Data") {
                Button {
                    exportData()
                } label: {
                    SwiftUI.Label("Export Data", systemImage: "arrow.up.doc")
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
                                    deleteProject(project)
                                } label: {
                                    SwiftUI.Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    projectToEdit = project
                                } label: {
                                    SwiftUI.Label("Edit", systemImage: "pencil")
                                }
                                .tint(.blue)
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
                                label.deletedAt = .now
                                label.syncStatus = .pending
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
                                deleteProject(project)
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                            Button {
                                projectToEdit = project
                            } label: {
                                SwiftUI.Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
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
        .sheet(item: $projectToEdit) { project in
            EditProjectSheet(project: project)
        }
        .sheet(isPresented: $showExportSheet) {
            ActivityView(items: exportURLs)
                .presentationDetents([.medium, .large])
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

    private func deleteProject(_ project: Project) {
        project.deletedAt = .now
        project.syncStatus = .pending
        try? modelContext.save()
        undoToastManager.show(type: .deletedProject, taskTitle: project.name) {
            project.deletedAt = nil
            project.syncStatus = .pending
            project.updatedAt = .now
            try? modelContext.save()
        }
    }

    private func exportData() {
        let service = TaskExportService()
        let descriptor = FetchDescriptor<GawinTask>(
            predicate: #Predicate { $0.deletedAt == nil }
        )
        let allTasks = (try? modelContext.fetch(descriptor)) ?? []
        var urls: [URL] = []
        if let csvURL = try? service.writeCSVFile(tasks: allTasks) { urls.append(csvURL) }
        if let jsonURL = try? service.writeJSONFile(tasks: allTasks) { urls.append(jsonURL) }
        if !urls.isEmpty {
            exportURLs = urls
            showExportSheet = true
        }
    }

    private func projectRow(_ project: Project) -> some View {
        ProjectRowView(project: project)
    }
}

private struct ProjectRowView: View {
    let project: Project
    @Query private var activeTasks: [GawinTask]

    init(project: Project) {
        self.project = project
        let pid = project.persistentModelID
        _activeTasks = Query(filter: #Predicate<GawinTask> {
            $0.project?.persistentModelID == pid && !$0.isCompleted && $0.deletedAt == nil
        })
    }

    var body: some View {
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
            Text("\(activeTasks.count)")
                .foregroundStyle(.secondary)
                .font(.subheadline)
        }
    }
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    NavigationStack {
        BrowseView()
    }
    .modelContainer(PreviewContainer.sample)
}
