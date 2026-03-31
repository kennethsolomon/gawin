import SwiftUI

struct SortMenuButton: View {
    @Binding var sortOption: TaskSortOption
    var allowManual: Bool = false

    private var options: [TaskSortOption] {
        allowManual ? TaskSortOption.allCases : TaskSortOption.allCases.filter { $0 != .manual }
    }

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    sortOption = option
                } label: {
                    SwiftUI.Label(option.displayName, systemImage: option.icon)
                    if sortOption == option {
                        Image(systemName: "checkmark")
                    }
                }
            }
        } label: {
            Image(systemName: sortOption == .manual ? "arrow.up.arrow.down" : "arrow.up.arrow.down.circle.fill")
                .symbolRenderingMode(.hierarchical)
        }
    }
}
