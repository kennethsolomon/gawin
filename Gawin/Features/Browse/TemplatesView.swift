import SwiftData
import SwiftUI

struct TemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskTemplate.name) private var templates: [TaskTemplate]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.name) private var allProjects: [Project]
    @Query(filter: #Predicate<TaskLabel> { $0.deletedAt == nil }, sort: \TaskLabel.name) private var allLabels: [TaskLabel]

    @State private var showCreateTemplate = false

    var body: some View {
        Group {
            if templates.isEmpty {
                EmptyStateView(
                    icon: "doc.on.doc",
                    title: "No templates",
                    subtitle: "Save task templates for quick creation"
                )
            } else {
                List {
                    ForEach(templates) { template in
                        Button {
                            createTaskFromTemplate(template)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(template.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                HStack(spacing: 8) {
                                    Text(template.taskTitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if template.priority != .none {
                                        Image(systemName: "flag.fill")
                                            .font(.caption2)
                                            .foregroundStyle(template.priority.color)
                                    }
                                    if let project = template.projectName {
                                        Text(project)
                                            .font(.caption2)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                modelContext.delete(template)
                                try? modelContext.save()
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Templates")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showCreateTemplate = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showCreateTemplate) {
            CreateTemplateSheet()
        }
    }

    private func createTaskFromTemplate(_ template: TaskTemplate) {
        let task = GawinTask(
            title: template.taskTitle,
            taskDescription: template.taskDescription,
            priority: template.priority,
            isInbox: template.projectName == nil
        )

        if let projectName = template.projectName {
            task.project = allProjects.first { $0.name == projectName }
        }

        for labelName in template.labelNames {
            if let label = allLabels.first(where: { $0.name == labelName }) {
                task.labels.append(label)
            }
        }

        modelContext.insert(task)
        try? modelContext.save()

        TaskCompletionService(modelContext: modelContext).updateBadgeCount()
        HapticManager.success()
    }
}

// MARK: - Create Template Sheet

struct CreateTemplateSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.name) private var allProjects: [Project]

    @State private var name = ""
    @State private var taskTitle = ""
    @State private var taskDescription = ""
    @State private var priority: Priority = .none
    @State private var selectedProject: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Template name", text: $name)
                    TextField("Task title", text: $taskTitle)
                    TextField("Description", text: $taskDescription, axis: .vertical)
                        .lineLimit(1...3)
                }

                Section {
                    Picker("Priority", selection: $priority) {
                        ForEach(Priority.allCases) { p in
                            SwiftUI.Label(p.label, systemImage: p.iconName).tag(p)
                        }
                    }

                    Picker("Project", selection: $selectedProject) {
                        Text("Inbox").tag(nil as String?)
                        ForEach(allProjects) { project in
                            Text(project.name).tag(project.name as String?)
                        }
                    }
                }
            }
            .navigationTitle("New Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let template = TaskTemplate(
                            name: name,
                            taskTitle: taskTitle,
                            taskDescription: taskDescription,
                            priority: priority,
                            projectName: selectedProject
                        )
                        modelContext.insert(template)
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(name.isEmpty || taskTitle.isEmpty)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        TemplatesView()
    }
    .modelContainer(PreviewContainer.sample)
}
