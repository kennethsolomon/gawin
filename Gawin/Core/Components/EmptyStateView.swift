import SwiftUI

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        ContentUnavailableView {
            SwiftUI.Label(title, systemImage: icon)
        } description: {
            Text(subtitle)
        }
    }
}

#Preview {
    EmptyStateView(
        icon: "tray",
        title: "Inbox is empty",
        subtitle: "Captured tasks will appear here"
    )
}
