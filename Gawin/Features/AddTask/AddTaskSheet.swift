import SwiftData
import SwiftUI

struct AddTaskSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Project.name) private var allProjects: [Project]
    @Query(sort: \TaskLabel.name) private var allLabels: [TaskLabel]

    @State private var inputText = ""
    @State private var taskDescription = ""
    @State private var dismissedKeywords: Set<String> = []

    // Menu-selected metadata (set via controls row / date picker)
    @State private var selectedDate: Date?
    @State private var selectedPriority: Priority = .none
    @State private var selectedProject: Project?
    @State private var selectedLabels: [TaskLabel] = []
    @State private var selectedRecurrence: SelectedRecurrence?
    @State private var showDatePicker = false
    @State private var isInputFocused = true
    @State private var sheetHeight: CGFloat = 200
    @FocusState private var isDescriptionFocused: Bool

    // MARK: - Token Detection

    private var textTokens: [TextToken] {
        TokenDetector.detect(in: inputText, projects: allProjects, labels: allLabels, dismissed: dismissedKeywords)
    }

    // MARK: - Effective Metadata (tokens take priority over menu)

    private var effectiveDate: Date? {
        for token in textTokens { if case .date(let d) = token.type { return d } }
        return selectedDate
    }

    private var effectivePriority: Priority {
        for token in textTokens { if case .priority(let p) = token.type { return p } }
        return selectedPriority
    }

    private var effectiveProject: Project? {
        for token in textTokens {
            if case .project(let name) = token.type {
                return allProjects.first { $0.name.lowercased() == name.lowercased() }
            }
        }
        return selectedProject
    }

    private var effectiveLabels: [TaskLabel] {
        var result = selectedLabels
        for token in textTokens {
            if case .label(let name) = token.type,
               let label = allLabels.first(where: { $0.name.lowercased() == name.lowercased() }),
               !result.contains(where: { $0.id == label.id }) {
                result.append(label)
            }
        }
        return result
    }

    private var effectiveRecurrence: SelectedRecurrence? {
        for token in textTokens {
            if case .recurrence(let freq, let days) = token.type {
                return SelectedRecurrence(frequency: freq, daysOfWeek: days)
            }
        }
        return selectedRecurrence
    }

    private var cleanTitle: String {
        TokenDetector.cleanTitle(from: inputText, tokens: textTokens)
    }

    // MARK: - Token-aware helpers

    private var hasTokenDate: Bool { textTokens.contains { if case .date = $0.type { return true }; return false } }
    private var hasTokenPriority: Bool { textTokens.contains { if case .priority = $0.type { return true }; return false } }
    private var hasTokenProject: Bool { textTokens.contains { if case .project = $0.type { return true }; return false } }
    private var hasTokenRecurrence: Bool { textTokens.contains { if case .recurrence = $0.type { return true }; return false } }
    private var tokenLabelNames: Set<String> {
        Set(textTokens.compactMap { if case .label(let n) = $0.type { return n.lowercased() }; return nil })
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                taskInputFields
                autocompleteSection
                metadataSection
            }
            .padding()
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { sheetHeight = geo.size.height + 100 }
                        .onChange(of: geo.size.height) { _, h in
                            withAnimation(.spring(response: 0.25)) { sheetHeight = h + 100 }
                        }
                }
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                controlsRow
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
            }
            .navigationTitle("New Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { saveAndDismiss() }
                        .fontWeight(.semibold)
                        .disabled(cleanTitle.isEmpty)
                }
            }
        }
        .presentationDetents([.height(sheetHeight), .large])
        .presentationDragIndicator(.visible)
        .onAppear { isInputFocused = true }
        .onChange(of: isDescriptionFocused) { _, focused in
            if focused { isInputFocused = false }
        }
        .onChange(of: inputText) {
            dismissedKeywords = dismissedKeywords.filter { inputText.lowercased().contains($0) }
        }
        .sheet(isPresented: $showDatePicker) {
            DateRecurrenceSheet(
                selectedDate: $selectedDate,
                selectedRecurrence: $selectedRecurrence
            )
        }
    }

    // MARK: - Input Fields

    @ViewBuilder
    private var taskInputFields: some View {
        VStack(alignment: .leading, spacing: 4) {
            SmartTextView(
                text: $inputText,
                placeholder: "Task name",
                tokens: textTokens,
                shouldFocus: isInputFocused,
                onReturn: { if !cleanTitle.isEmpty { saveAndDismiss() } },
                onTokenDeleted: { _ in },
                onTokenTapped: { token in
                    dismissedKeywords.insert(token.text.lowercased())
                }
            )
            .frame(minHeight: 28, maxHeight: 80)

            TextField("Description", text: $taskDescription, axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1...)
                .focused($isDescriptionFocused)
        }
    }

    // MARK: - Metadata (pills for menu-selected items only)

    @ViewBuilder
    private var metadataSection: some View {
        ParsedMetadataView(
            date: hasTokenDate ? nil : selectedDate,
            priority: hasTokenPriority ? .none : selectedPriority,
            project: hasTokenProject ? nil : selectedProject,
            labels: selectedLabels.filter { !tokenLabelNames.contains($0.name.lowercased()) },
            recurringRule: hasTokenRecurrence ? nil : selectedRecurrence.map {
                ParsedRecurringRule(frequency: $0.frequency, interval: 1, daysOfWeek: $0.daysOfWeek)
            },
            onRemoveDate: { selectedDate = nil },
            onRemovePriority: { selectedPriority = .none },
            onRemoveProject: { selectedProject = nil },
            onRemoveLabel: { label in selectedLabels.removeAll { $0.id == label.id } },
            onRemoveRecurrence: { selectedRecurrence = nil }
        )
    }

    // MARK: - Controls

    @ViewBuilder
    private var controlsRow: some View {
        HStack(spacing: 16) {
            dateButton
            priorityMenu
            projectMenu
            labelMenu
            Spacer()
        }
    }

    private var dateButton: some View {
        let hasDate = effectiveDate != nil || effectiveRecurrence != nil
        let color: Color = hasDate ? Color.accentColor : .secondary
        return Button { showDatePicker = true } label: {
            Image(systemName: hasDate ? "calendar.circle.fill" : "calendar")
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(Color(.systemGray6))
                .clipShape(Circle())
        }
    }

    private var priorityMenu: some View {
        Menu {
            ForEach(Priority.allCases) { p in
                Button {
                    selectedPriority = p
                    // Dismiss conflicting inline priority token
                    if let token = textTokens.first(where: { if case .priority = $0.type { return true }; return false }) {
                        dismissedKeywords.insert(token.text.lowercased())
                    }
                } label: {
                    SwiftUI.Label(p.label, systemImage: p.iconName)
                }
            }
        } label: {
            Image(systemName: effectivePriority == .none ? "flag" : "flag.fill")
                .foregroundStyle(effectivePriority.color)
                .frame(width: 36, height: 36)
                .background(Color(.systemGray6))
                .clipShape(Circle())
        }
    }

    private var projectMenu: some View {
        let color: Color = effectiveProject.map { Color(hex: $0.colorHex) } ?? .secondary
        return Menu {
            Button("Inbox") {
                selectedProject = nil
                if let token = textTokens.first(where: { if case .project = $0.type { return true }; return false }) {
                    dismissedKeywords.insert(token.text.lowercased())
                }
            }
            Divider()
            ForEach(allProjects) { project in
                Button {
                    selectedProject = project
                    if let token = textTokens.first(where: { if case .project = $0.type { return true }; return false }) {
                        dismissedKeywords.insert(token.text.lowercased())
                    }
                } label: {
                    SwiftUI.Label(project.name, systemImage: project.icon)
                }
            }
        } label: {
            Image(systemName: effectiveProject?.icon ?? "tray")
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(Color(.systemGray6))
                .clipShape(Circle())
        }
    }

    private var labelMenu: some View {
        let color: Color = effectiveLabels.isEmpty ? .secondary : Color.accentColor
        return Menu {
            ForEach(allLabels) { label in
                Button {
                    if selectedLabels.contains(where: { $0.id == label.id }) {
                        selectedLabels.removeAll { $0.id == label.id }
                    } else {
                        selectedLabels.append(label)
                    }
                } label: {
                    HStack {
                        SwiftUI.Label(label.name, systemImage: "tag")
                        if effectiveLabels.contains(where: { $0.id == label.id }) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "tag")
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(Color(.systemGray6))
                .clipShape(Circle())
        }
    }

    // MARK: - Autocomplete

    private enum AutocompleteType {
        case project, label, priority
    }

    private var autocompleteState: (type: AutocompleteType, query: String)? {
        if let range = inputText.range(of: "!!", options: .backwards) {
            let after = String(inputText[range.upperBound...])
            if !after.contains(" ") {
                let full = "!!" + after
                if !textTokens.contains(where: { $0.text.lowercased() == full.lowercased() }) {
                    return (.priority, after.lowercased())
                }
            }
        }
        if let range = inputText.range(of: "#", options: .backwards) {
            let after = String(inputText[range.upperBound...])
            if !after.contains(" ") {
                let full = "#" + after
                if !textTokens.contains(where: { $0.text.lowercased() == full.lowercased() }) {
                    return (.project, after.lowercased())
                }
            }
        }
        if let range = inputText.range(of: "@", options: .backwards) {
            let after = String(inputText[range.upperBound...])
            if !after.contains(" ") {
                let full = "@" + after
                if !textTokens.contains(where: { $0.text.lowercased() == full.lowercased() }) {
                    return (.label, after.lowercased())
                }
            }
        }
        return nil
    }

    @ViewBuilder
    private var autocompleteSection: some View {
        if let state = autocompleteState {
            switch state.type {
            case .project:
                let filtered = state.query.isEmpty
                    ? allProjects
                    : allProjects.filter { $0.name.lowercased().hasPrefix(state.query) }
                AutocompleteOverlay(
                    items: filtered, icon: "folder",
                    colorForItem: { Color(hex: $0.colorHex) },
                    titleForItem: { $0.name },
                    onSelect: { selectProject($0) }
                )
            case .label:
                let filtered = state.query.isEmpty
                    ? allLabels
                    : allLabels.filter { $0.name.lowercased().hasPrefix(state.query) }
                AutocompleteOverlay(
                    items: filtered, icon: "tag",
                    colorForItem: { Color(hex: $0.colorHex) },
                    titleForItem: { $0.name },
                    onSelect: { selectLabel($0) }
                )
            case .priority:
                let priorities = Priority.allCases.filter { $0 != .none }
                AutocompleteOverlay(
                    items: priorities, icon: "flag.fill",
                    colorForItem: { $0.color },
                    titleForItem: { $0.label },
                    onSelect: { selectPriority($0) }
                )
            }
        }
    }

    private func selectProject(_ project: Project) {
        if let range = inputText.range(of: "#", options: .backwards) {
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "#\(project.name) "
        }
    }

    private func selectLabel(_ label: TaskLabel) {
        if let range = inputText.range(of: "@", options: .backwards) {
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "@\(label.name) "
        }
    }

    private func selectPriority(_ priority: Priority) {
        if let range = inputText.range(of: "!!", options: .backwards) {
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "!!\(priority.rawValue) "
        }
    }

    // MARK: - Save

    private func saveAndDismiss() {
        let title = cleanTitle
        guard !title.isEmpty else { return }

        let task = GawinTask(
            title: title,
            taskDescription: taskDescription,
            dueDate: effectiveDate,
            priority: effectivePriority,
            isInbox: effectiveProject == nil
        )
        task.project = effectiveProject
        task.labels = effectiveLabels

        if let recurrence = effectiveRecurrence {
            let rule = RecurringRule(
                frequency: recurrence.frequency,
                daysOfWeek: recurrence.daysOfWeek
            )
            task.recurringRule = rule
            modelContext.insert(rule)
        }

        modelContext.insert(task)
        try? modelContext.save()

        let completionService = TaskCompletionService(modelContext: modelContext)
        completionService.updateBadgeCount()

        let syncService = SupabaseSyncService(modelContext: modelContext)
        Task { await syncService.pushAll() }

        dismiss()
    }
}

#Preview {
    AddTaskSheet()
        .modelContainer(PreviewContainer.sample)
}
