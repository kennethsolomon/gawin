import SwiftUI

struct AutocompleteOverlay<Item: Identifiable>: View {
    let items: [Item]
    let icon: String
    let colorForItem: (Item) -> Color
    let titleForItem: (Item) -> String
    let onSelect: (Item) -> Void

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: icon)
                                .foregroundStyle(colorForItem(item))
                                .frame(width: 20)
                            Text(titleForItem(item))
                                .font(.subheadline)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if item.id as AnyHashable != items.last?.id as AnyHashable {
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
