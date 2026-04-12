import SwiftData
import SwiftUI

struct EditProjectSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let project: Project

    @State private var name: String
    @State private var selectedColor: String
    @State private var selectedIcon: String

    private let presetColors = [
        "#3D6B5E", "#7BA898", "#5B9BD5", "#E06C75",
        "#D19A66", "#C678DD", "#98C379", "#E5C07B",
        "#61AFEF", "#BE5046",
    ]

    private let presetIcons = [
        "folder", "briefcase", "house", "heart",
        "book", "star", "gear", "cart",
        "airplane", "music.note", "gamecontroller", "graduationcap",
    ]

    init(project: Project) {
        self.project = project
        _name = State(initialValue: project.name)
        _selectedColor = State(initialValue: project.colorHex)
        _selectedIcon = State(initialValue: project.icon)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Project name", text: $name)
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

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(presetIcons, id: \.self) { icon in
                            Image(systemName: icon)
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .background(icon == selectedIcon ? Color.accentColor.opacity(0.2) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture { selectedIcon = icon }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Edit Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        project.name = name.trimmingCharacters(in: .whitespaces)
        project.colorHex = selectedColor
        project.icon = selectedIcon
        project.syncStatus = .pending
        project.updatedAt = .now
        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    EditProjectSheet(project: Project(name: "Sample", colorHex: "#3D6B5E", icon: "folder"))
        .modelContainer(PreviewContainer.sample)
}
