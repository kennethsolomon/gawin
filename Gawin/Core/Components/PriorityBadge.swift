import SwiftUI

struct PriorityBadge: View {
    let priority: Priority

    var body: some View {
        Image(systemName: priority.iconName)
            .font(.caption)
            .foregroundStyle(priority.color)
    }
}

#Preview {
    HStack(spacing: 16) {
        ForEach(Priority.allCases) { p in
            PriorityBadge(priority: p)
        }
    }
}
