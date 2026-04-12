import SwiftUI

struct UndoToastView: View {
    let manager: UndoToastManager

    var body: some View {
        HStack(spacing: 12) {
            Text(manager.message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)

            Spacer()

            Button("Undo") {
                manager.triggerUndo()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        .padding(.horizontal, 20)
        .safeAreaPadding(.bottom)
        .padding(.bottom, 16)
    }
}
