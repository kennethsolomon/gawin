import SwiftUI

struct ProfileView: View {
    @Environment(AuthStateManager.self) private var auth
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColorHex") private var accentColorHex = ""
    @AppStorage("iCloudSyncEnabled") private var iCloudSyncEnabled = false
    @State private var showRestartAlert = false
    @State private var showSignOutConfirm = false

    private static let accentColors: [(name: String, hex: String)] = [
        ("Default", ""),
        ("Mint", "#3D9970"),
        ("Blue", "#007AFF"),
        ("Purple", "#AF52DE"),
        ("Pink", "#FF2D55"),
        ("Orange", "#FF9500"),
        ("Red", "#FF3B30"),
        ("Teal", "#5AC8FA"),
        ("Indigo", "#5856D6"),
    ]

    var body: some View {
        Form {
            // MARK: Account Section
            Section("Account") {
                HStack {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(auth.userEmail.isEmpty ? "Signed in" : auth.userEmail)
                            .font(.subheadline.weight(.medium))
                        Text("Gawin Account")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
            .confirmationDialog("Sign out of Gawin?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) { Task { await auth.signOut() } }
                Button("Cancel", role: .cancel) { }
            }

            Section {
                HStack {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading) {
                        Text("My Profile")
                            .font(.title2.bold())
                        Text("Gawin Task Manager")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 8)
                }
                .padding(.vertical, 8)
            }

            Section("Appearance") {
                Picker("Theme", selection: $appearanceMode) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Accent Color")
                        .font(.subheadline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(Self.accentColors, id: \.hex) { item in
                            Button {
                                accentColorHex = item.hex
                            } label: {
                                Circle()
                                    .fill(item.hex.isEmpty ? Color.accentColor : Color(hex: item.hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if accentColorHex == item.hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Sync") {
                Toggle("iCloud Sync", isOn: $iCloudSyncEnabled)
                    .onChange(of: iCloudSyncEnabled) {
                        showRestartAlert = true
                    }
                if iCloudSyncEnabled {
                    Text("Tasks sync across your devices via iCloud.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Data stays on this device only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            shortcutsSection
            dateKeywordsSection
            recurringKeywordsSection
            tipsSection
        }
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Restart Required", isPresented: $showRestartAlert) {
            Button("OK") {}
        } message: {
            Text("Please close and reopen Gawin for the sync change to take effect.")
        }
    }

    // MARK: - Help Sections

    private var shortcutsSection: some View {
        Section("Text Shortcuts") {
            shortcutRow(shortcut: "#ProjectName", description: "Assign to a project")
            shortcutRow(shortcut: "@LabelName", description: "Add a label")
            shortcutRow(shortcut: "!!1", description: "Low priority")
            shortcutRow(shortcut: "!!2", description: "Medium priority")
            shortcutRow(shortcut: "!!3", description: "High priority")
            shortcutRow(shortcut: "!!4", description: "Urgent priority")
        }
    }

    private var dateKeywordsSection: some View {
        Section("Date Keywords") {
            shortcutRow(shortcut: "today", description: "Due today")
            shortcutRow(shortcut: "tomorrow", description: "Due tomorrow")
            shortcutRow(shortcut: "next week", description: "Due next Monday")
            shortcutRow(shortcut: "this weekend", description: "Due this Saturday")
            shortcutRow(shortcut: "next monday", description: "Due next Monday (any day)")
            shortcutRow(shortcut: "march 15", description: "Due March 15")
            shortcutRow(shortcut: "march 15, 2029", description: "Due March 15, 2029")
        }
    }

    private var recurringKeywordsSection: some View {
        Section("Recurring Keywords") {
            shortcutRow(shortcut: "everyday / daily", description: "Repeats every day")
            shortcutRow(shortcut: "weekly", description: "Repeats every week")
            shortcutRow(shortcut: "monthly", description: "Repeats every month")
            shortcutRow(shortcut: "yearly", description: "Repeats every year")
            shortcutRow(shortcut: "every monday", description: "Repeats weekly on Monday")
            shortcutRow(shortcut: "every weekday", description: "Repeats Mon through Fri")
            shortcutRow(shortcut: "every weekend", description: "Repeats Sat and Sun")
            shortcutRow(shortcut: "every mon wed fri", description: "Repeats on those days")
        }
    }

    private var tipsSection: some View {
        Section("Tips") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Detected keywords are highlighted in the task name as you type.")
                Text("Tap a highlighted keyword to convert it back to normal text.")
                Text("Delete a highlighted keyword to remove it entirely.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func shortcutRow(shortcut: String, description: String) -> some View {
        HStack {
            Text(shortcut)
                .font(.subheadline.monospaced())
                .foregroundStyle(Color.accentColor)
            Spacer()
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView()
    }
}
