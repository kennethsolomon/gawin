import SwiftUI

struct AutocompleteOverlay<Item: Identifiable>: View {
    let items: [Item]
    let icon: String
    let colorForItem: (Item) -> Color
    let titleForItem: (Item) -> String
    let onSelect: (Item) -> Void
    var selectedIndex: Int = 0

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 8) {
                        Image(systemName: icon)
                            .foregroundStyle(colorForItem(item))
                            .frame(width: 20)
                        Text(titleForItem(item))
                            .font(.subheadline)
                            .foregroundStyle(Color.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(index == selectedIndex ? Color.accentColor.opacity(0.35) : Color.clear)
                    .overlay(alignment: .leading) {
                        if index == selectedIndex {
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(width: 3)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(item) }

                    if index < items.count - 1 {
                        Divider().padding(.leading, 40)
                    }
                }
            }
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
        }
    }
}
