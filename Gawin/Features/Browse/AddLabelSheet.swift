import SwiftData
import SwiftUI

struct AddLabelSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedColor = "#34C759"

    private let presetColors = [
        "#3D6B5E", "#7BA898", "#5B9BD5", "#E06C75",
        "#D19A66", "#C678DD", "#98C379", "#E5C07B",
        "#61AFEF", "#BE5046",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Label name", text: $name)
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(presetColors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 36, height: 36)
                                .overlay {
                                    if hex == selectedColor {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.white)
                                            .font(.caption.bold())
                                    }
                                }
                                .onTapGesture { selectedColor = hex }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("New Label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        let label = TaskLabel(
            name: name.trimmingCharacters(in: .whitespaces),
            colorHex: selectedColor
        )
        modelContext.insert(label)
        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    AddLabelSheet()
        .modelContainer(PreviewContainer.sample)
}
