import SwiftUI

struct ParsedMetadataView: View {
    let date: Date?
    let priority: Priority
    let project: Project?
    let labels: [TaskLabel]
    let recurringRule: ParsedRecurringRule?

    var onRemoveDate: (() -> Void)?
    var onRemovePriority: (() -> Void)?
    var onRemoveProject: (() -> Void)?
    var onRemoveLabel: ((TaskLabel) -> Void)?
    var onRemoveRecurrence: (() -> Void)?

    var body: some View {
        let hasMetadata = date != nil || priority != .none || project != nil || !labels.isEmpty || recurringRule != nil

        if hasMetadata {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if let date {
                        metadataPill(
                            icon: "calendar",
                            text: date.formattedRelative,
                            color: .blue
                        ) {
                            onRemoveDate?()
                        }
                    }

                    if let recurringRule {
                        metadataPill(
                            icon: "repeat",
                            text: recurringDescription(recurringRule),
                            color: .purple
                        ) {
                            onRemoveRecurrence?()
                        }
                    }

                    if priority != .none {
                        metadataPill(
                            icon: priority.iconName,
                            text: priority.label,
                            color: priority.color
                        ) {
                            onRemovePriority?()
                        }
                    }

                    if let project {
                        metadataPill(
                            icon: project.icon,
                            text: project.name,
                            color: Color(hex: project.colorHex)
                        ) {
                            onRemoveProject?()
                        }
                    }

                    ForEach(labels) { label in
                        metadataPill(
                            icon: "tag",
                            text: label.name,
                            color: Color(hex: label.colorHex)
                        ) {
                            onRemoveLabel?(label)
                        }
                    }
                }
            }
        }
    }

    private func metadataPill(icon: String, text: String, color: Color, onRemove: (() -> Void)? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
            Text(text)
                .font(.caption)
            if onRemove != nil {
                Button {
                    onRemove?()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(color.opacity(0.12))
        .foregroundStyle(color)
        .clipShape(Capsule())
    }

    private func recurringDescription(_ rule: ParsedRecurringRule) -> String {
        switch rule.frequency {
        case .daily:
            return "Every day"
        case .weekly:
            if rule.daysOfWeek.isEmpty { return "Weekly" }
            let dayNames = rule.daysOfWeek.map { DateHelper.weekdayName(from: $0) }
            return "Every \(dayNames.joined(separator: ", "))"
        case .monthly:
            return "Monthly"
        case .yearly:
            return "Yearly"
        }
    }
}
