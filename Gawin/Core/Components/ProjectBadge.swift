import SwiftUI

struct ProjectBadge: View {
    let project: Project

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color(hex: project.colorHex))
                .frame(width: 8, height: 8)
            Text(project.name)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
