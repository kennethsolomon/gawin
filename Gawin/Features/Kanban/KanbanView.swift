import SwiftData
import SwiftUI

struct KanbanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<GawinTask> { !$0.isCompleted },
        sort: \GawinTask.sortOrder
    )
    private var activeTasks: [GawinTask]

    @Query(
        filter: #Predicate<GawinTask> { $0.isCompleted },
        sort: \GawinTask.completedAt, order: .reverse
    )
    private var completedTasks: [GawinTask]

    @State private var completionService: TaskCompletionService?

    private var todoTasks: [GawinTask] {
        activeTasks.filter { $0.isInProgress != true }
    }

    private var inProgressTasks: [GawinTask] {
        activeTasks.filter { $0.isInProgress == true }
    }

    private var doneTasks: [GawinTask] {
        Array(completedTasks.prefix(20))
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                kanbanColumn(
                    title: "To Do",
                    icon: "circle",
                    color: .blue,
                    tasks: todoTasks,
                    emptyText: "No tasks"
                ) { task in
                    task.isInProgress = true
                }

                kanbanColumn(
                    title: "In Progress",
                    icon: "arrow.right.circle.fill",
                    color: .orange,
                    tasks: inProgressTasks,
                    emptyText: "Drag tasks here"
                ) { task in
                    completionService?.completeTask(task)
                }

                kanbanColumn(
                    title: "Done",
                    icon: "checkmark.circle.fill",
                    color: .green,
                    tasks: doneTasks,
                    emptyText: "No completed tasks"
                ) { task in
                    completionService?.uncompleteTask(task)
                    task.isInProgress = false
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Board")
        .navigationBarTitleDisplayMode(.inline)
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    @ViewBuilder
    private func kanbanColumn(
        title: String,
        icon: String,
        color: Color,
        tasks: [GawinTask],
        emptyText: String,
        onAction: @escaping (GawinTask) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text("\(tasks.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(.systemGray5))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 4)

            if tasks.isEmpty {
                Text(emptyText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(Color(.systemBackground).opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(tasks) { task in
                    kanbanCard(task: task, color: color, onAction: onAction)
                }
            }

            Spacer()
        }
        .frame(width: 260)
    }

    @ViewBuilder
    private func kanbanCard(
        task: GawinTask,
        color: Color,
        onAction: @escaping (GawinTask) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(task.title)
                .font(.subheadline)
                .lineLimit(2)
                .strikethrough(task.isCompleted)

            if !task.taskDescription.isEmpty {
                Text(task.taskDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                if let dueDate = task.dueDate {
                    HStack(spacing: 3) {
                        Image(systemName: "calendar")
                            .font(.system(size: 9))
                        Text(dueDate.formattedRelative)
                            .font(.caption2)
                    }
                    .foregroundStyle(task.isOverdue ? .red : .secondary)
                }

                if let project = task.project {
                    HStack(spacing: 3) {
                        Image(systemName: project.icon)
                            .font(.system(size: 9))
                        Text(project.name)
                            .font(.caption2)
                    }
                    .foregroundStyle(Color(hex: project.colorHex))
                }

                if task.priority != .none {
                    Image(systemName: task.priority.iconName)
                        .font(.system(size: 9))
                        .foregroundStyle(task.priority.color)
                }

                Spacer()

                Button {
                    withAnimation(.snappy(duration: 0.25)) { onAction(task) }
                } label: {
                    Image(systemName: "arrow.right.circle")
                        .font(.caption)
                        .foregroundStyle(color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Move task forward")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
    }
}

#Preview {
    NavigationStack {
        KanbanView()
    }
    .modelContainer(PreviewContainer.sample)
}
