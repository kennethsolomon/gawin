import SwiftUI

struct LabelChip: View {
    let label: TaskLabel

    var body: some View {
        Text(label.name)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(hex: label.colorHex).opacity(0.15))
            .foregroundStyle(Color(hex: label.colorHex))
            .clipShape(Capsule())
    }
}
