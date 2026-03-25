import SwiftUI

struct TaskRowView: View {
    let task: GawinTask
    var onComplete: (() -> Void)?

    @State private var checkScale: CGFloat = 1.0

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                    checkScale = 1.3
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) {
                        checkScale = 1.0
                    }
                }
                onComplete?()
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? .green : priorityColor)
                    .scaleEffect(checkScale)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "Mark \(task.title) incomplete" : "Complete \(task.title)")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)

                if !task.taskDescription.isEmpty {
                    Text(task.taskDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    if let dueDate = task.dueDate {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                                .font(.caption2)
                            Text(dueDate.formattedRelative)
                                .font(.caption)
                        }
                        .foregroundStyle(task.isOverdue ? .red : .secondary)
                    }

                    if let project = task.project {
                        ProjectBadge(project: project)
                    }

                    if !task.subtasks.isEmpty {
                        let done = task.subtasks.filter(\.isCompleted).count
                        HStack(spacing: 3) {
                            Image(systemName: "checklist")
                                .font(.caption2)
                            Text("\(done)/\(task.subtasks.count)")
                                .font(.caption)
                        }
                        .foregroundStyle(done == task.subtasks.count ? .green : .secondary)
                    }

                    ForEach(task.labels) { label in
                        LabelChip(label: label)
                    }
                }
            }

            Spacer()

            if task.priority != .none {
                PriorityBadge(priority: task.priority)
            }
        }
        .padding(.vertical, 4)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var priorityColor: Color {
        task.priority == .none ? .secondary : task.priority.color
    }
}

#Preview {
    List {
        TaskRowView(
            task: {
                let t = GawinTask(title: "Review pull requests", dueDate: .now, priority: .high)
                return t
            }()
        )
    }
    .modelContainer(PreviewContainer.sample)
}
