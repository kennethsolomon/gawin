import SwiftUI

struct SectionHeaderView: View {
    let title: String
    var icon: String?
    var tint: Color = .primary

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            Spacer()
        }
    }
}

#Preview {
    SectionHeaderView(title: "Overdue", icon: "exclamationmark.circle", tint: .red)
        .padding()
}
