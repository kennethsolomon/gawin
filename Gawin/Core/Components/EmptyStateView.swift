import SwiftUI

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            SwiftUI.Label(title, systemImage: icon)
        } description: {
            Text(subtitle)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
            }
        }
    }
}

#Preview {
    EmptyStateView(
        icon: "tray",
        title: "Inbox is empty",
        subtitle: "Captured tasks will appear here",
        actionTitle: "Add task",
        action: {}
    )
}
