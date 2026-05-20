import SwiftData
import SwiftUI

struct AddTaskSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.name) private var allProjects: [Project]
    @Query(filter: #Predicate<TaskLabel> { $0.deletedAt == nil }, sort: \TaskLabel.name) private var allLabels: [TaskLabel]
    @Query(sort: \Filter.name) private var allFilters: [Filter]

    @Binding var isPresented: Bool

    let initialDate: Date?
    let initialProject: Project?

    init(isPresented: Binding<Bool>, initialDate: Date? = nil, initialProject: Project? = nil) {
        self._isPresented = isPresented
        self.initialDate = initialDate
        self.initialProject = initialProject
        self._selectedDate = State(initialValue: initialDate)
        self._selectedProject = State(initialValue: initialProject)
    }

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
    @FocusState private var isDescriptionFocused: Bool

    // Speech recognition
    @State private var speechService = SpeechRecognitionService()
    @State private var showPermissionAlert = false
    @State private var speechInsertionOffset: Int?
    @State private var isRequestingPermission = false
    @State private var selectedAutocompleteIndex: Int = 0

    private var sortedFilters: [Filter] {
        allFilters.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
    }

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
        VStack(alignment: .leading, spacing: 0) {
            taskInputFields
                .padding(.bottom, 4)

            autocompleteSection

            metadataSection
                .padding(.bottom, 8)

            actionPillsRow
                .padding(.bottom, 6)

            Divider()

            bottomBar
                .padding(.vertical, 6)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
                .fill(.ultraThinMaterial)
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.5), .white.opacity(0.15)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.5
                        )
                }
        }
        .shadow(color: .black.opacity(0.12), radius: 16, y: -6)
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
        .onChange(of: speechService.transcribedText) { _, newValue in
            guard speechService.isRecording, !newValue.isEmpty else { return }
            if let offset = speechInsertionOffset, offset <= inputText.count {
                // Replace from insertion offset to end with latest partial result
                let prefix = String(inputText.prefix(offset))
                inputText = prefix + newValue
            } else {
                // First speech result — record insertion offset, append
                let separator = inputText.isEmpty ? "" : " "
                inputText = inputText + separator
                speechInsertionOffset = inputText.count
                inputText = inputText + newValue
            }
        }
        .onChange(of: speechService.isRecording) { _, recording in
            if !recording {
                speechInsertionOffset = nil
            }
        }
        .onDisappear {
            speechService.stopRecording()
        }
        .alert("Speech Recognition Unavailable", isPresented: $showPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Please enable Speech Recognition and Microphone access in Settings to use voice input.")
        }
    }

    // MARK: - Input Fields

    @ViewBuilder
    private var taskInputFields: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmartTextView(
                text: $inputText,
                placeholder: "Task name",
                tokens: textTokens,
                shouldFocus: isInputFocused,
                onReturn: { if !cleanTitle.isEmpty { saveAndDismiss() } },
                onTokenDeleted: { _ in },
                onTokenTapped: { token in
                    dismissedKeywords.insert(token.text.lowercased())
                },
                autocompleteActive: autocompleteState != nil && currentAutocompleteItemCount > 0,
                onArrowUp: { moveAutocompleteSelection(by: -1) },
                onArrowDown: { moveAutocompleteSelection(by: 1) },
                onAutocompleteConfirm: { confirmAutocompleteSelection() }
            )
            .padding(.top, 16)

            TextField("Description", text: $taskDescription, axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2...)
                .focused($isDescriptionFocused)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
                .padding(.top, 10)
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

    // MARK: - Action Pills (Todoist-style)

    @ViewBuilder
    private var actionPillsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickDatePill("Today", offset: 0)
                quickDatePill("Tomorrow", offset: 1)
                quickDatePill("Next Week", offset: 7)
                datePill
                priorityPill
                labelPill
            }
        }
    }

    private func quickDatePill(_ label: String, offset: Int) -> some View {
        let target = Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: .now))!
        let isActive = selectedDate.map { Calendar.current.isDate($0, inSameDayAs: target) } ?? false
        return Button {
            selectedDate = isActive ? nil : target
        } label: {
            Text(label)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(isActive ? Color.accentColor : .secondary)
                .background(Color(.systemGray5))
                .clipShape(Capsule())
        }
        .accessibilityLabel(isActive ? "\(label), selected. Tap to clear" : "Set due date to \(label)")
    }

    private var datePill: some View {
        let isActive = effectiveDate != nil || effectiveRecurrence != nil
        return Button { showDatePicker = true } label: {
            actionPillLabel(
                icon: isActive ? "calendar.circle.fill" : "calendar",
                text: datePillText,
                isActive: isActive
            )
        }
    }

    private var datePillText: String {
        if let date = effectiveDate { return date.formattedRelative }
        if effectiveRecurrence != nil { return "Recurring" }
        return "Date"
    }

    private var priorityPill: some View {
        Menu {
            ForEach(Priority.allCases) { p in
                Button {
                    selectedPriority = p
                    if let token = textTokens.first(where: { if case .priority = $0.type { return true }; return false }) {
                        dismissedKeywords.insert(token.text.lowercased())
                    }
                } label: {
                    SwiftUI.Label(p.label, systemImage: p.iconName)
                }
            }
        } label: {
            actionPillLabel(
                icon: effectivePriority == .none ? "flag" : "flag.fill",
                text: effectivePriority == .none ? "Priority" : effectivePriority.label,
                isActive: effectivePriority != .none,
                activeColor: effectivePriority.color
            )
        }
    }

    private var labelPill: some View {
        Menu {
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
            actionPillLabel(
                icon: "tag",
                text: effectiveLabels.isEmpty ? "Label" : effectiveLabels.map(\.name).joined(separator: ", "),
                isActive: !effectiveLabels.isEmpty
            )
        }
    }

    private func actionPillLabel(
        icon: String, text: String, isActive: Bool, activeColor: Color = Color.accentColor
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.footnote.weight(.medium))
            Text(text)
                .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .foregroundStyle(isActive ? activeColor : .secondary)
        .background(Color(.systemGray5))
        .clipShape(Capsule())
    }

    // MARK: - Bottom Bar (Project selector + Send)

    @ViewBuilder
    private var bottomBar: some View {
        HStack {
            projectSelector
            Spacer()
            if speechService.isAvailable {
                micButton
            }
            sendButton
        }
    }

    private var projectSelector: some View {
        let color: Color = effectiveProject.map { Color(hex: $0.colorHex) } ?? .primary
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
            HStack(spacing: 4) {
                Image(systemName: effectiveProject?.icon ?? "tray")
                Text(effectiveProject?.name ?? "Inbox")
                    .font(.subheadline)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .foregroundStyle(color)
        }
    }

    private var micButton: some View {
        Button {
            handleMicTap()
        } label: {
            Image(systemName: speechService.isRecording ? "mic.fill" : "mic")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(speechService.isRecording ? .white : .secondary)
                .frame(width: 36, height: 36)
                .background(speechService.isRecording ? Color.accentColor : Color(.systemGray5))
                .clipShape(Circle())
        }
        .animation(
            speechService.isRecording
                ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                : .default,
            value: speechService.isRecording
        )
        .scaleEffect(speechService.isRecording ? 1.08 : 1.0)
        .accessibilityLabel(speechService.isRecording ? "Stop dictation" : "Start dictation")
    }

    private func handleMicTap() {
        if speechService.isRecording {
            speechService.stopRecording()
            return
        }

        guard !isRequestingPermission else { return }

        let status = speechService.authorizationStatus
        if status == .authorized {
            speechService.startRecording()
        } else if status == .notDetermined {
            isRequestingPermission = true
            Task {
                let granted = await speechService.requestPermissions()
                isRequestingPermission = false
                if granted {
                    speechService.startRecording()
                } else {
                    showPermissionAlert = true
                }
            }
        } else {
            showPermissionAlert = true
        }
    }

    private var sendButton: some View {
        Button { saveAndDismiss() } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(cleanTitle.isEmpty ? Color(.systemGray4) : Color.accentColor)
                .clipShape(Circle())
        }
        .disabled(cleanTitle.isEmpty)
        .accessibilityLabel("Create task")
    }

    // MARK: - Autocomplete

    private enum AutocompleteType {
        case project, label, filter
    }

    private var autocompleteState: (type: AutocompleteType, query: String)? {
        if let range = inputText.range(of: "!!", options: .backwards) {
            let after = String(inputText[range.upperBound...])
            if !after.contains(" ") {
                let full = "!!" + after
                if !textTokens.contains(where: { $0.text.lowercased() == full.lowercased() }) {
                    return (.filter, after.lowercased())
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
        Group {
            if let state = autocompleteState {
                switch state.type {
                case .project:
                    AutocompleteOverlay(
                        items: filteredProjects(for: state.query), icon: "folder",
                        colorForItem: { Color(hex: $0.colorHex) },
                        titleForItem: { $0.name },
                        onSelect: { selectProject($0) },
                        selectedIndex: selectedAutocompleteIndex
                    )
                case .label:
                    AutocompleteOverlay(
                        items: filteredLabels(for: state.query), icon: "tag",
                        colorForItem: { Color(hex: $0.colorHex) },
                        titleForItem: { $0.name },
                        onSelect: { selectLabel($0) },
                        selectedIndex: selectedAutocompleteIndex
                    )
                case .filter:
                    AutocompleteOverlay(
                        items: filteredFilters(for: state.query), icon: "line.3.horizontal.decrease.circle",
                        colorForItem: { _ in Color.accentColor },
                        titleForItem: { $0.name },
                        onSelect: { selectFilter($0) },
                        selectedIndex: selectedAutocompleteIndex
                    )
                }
            }
        }
        .onChange(of: autocompleteState?.type) { _, _ in selectedAutocompleteIndex = 0 }
        .onChange(of: autocompleteState?.query) { _, _ in selectedAutocompleteIndex = 0 }
    }

    private func filteredProjects(for query: String) -> [Project] {
        query.isEmpty ? allProjects : allProjects.filter { $0.name.lowercased().hasPrefix(query) }
    }

    private func filteredLabels(for query: String) -> [TaskLabel] {
        query.isEmpty ? allLabels : allLabels.filter { $0.name.lowercased().hasPrefix(query) }
    }

    private func filteredFilters(for query: String) -> [Filter] {
        query.isEmpty ? sortedFilters : sortedFilters.filter { $0.name.lowercased().hasPrefix(query) }
    }

    private var currentAutocompleteItemCount: Int {
        guard let state = autocompleteState else { return 0 }
        switch state.type {
        case .project: return filteredProjects(for: state.query).count
        case .label: return filteredLabels(for: state.query).count
        case .filter: return filteredFilters(for: state.query).count
        }
    }

    private func moveAutocompleteSelection(by delta: Int) {
        let count = currentAutocompleteItemCount
        guard count > 0 else { return }
        let next = (selectedAutocompleteIndex + delta + count) % count
        selectedAutocompleteIndex = next
    }

    private func confirmAutocompleteSelection() {
        guard let state = autocompleteState else { return }
        switch state.type {
        case .project:
            let items = filteredProjects(for: state.query)
            guard selectedAutocompleteIndex < items.count else { return }
            selectProject(items[selectedAutocompleteIndex])
        case .label:
            let items = filteredLabels(for: state.query)
            guard selectedAutocompleteIndex < items.count else { return }
            selectLabel(items[selectedAutocompleteIndex])
        case .filter:
            let items = filteredFilters(for: state.query)
            guard selectedAutocompleteIndex < items.count else { return }
            selectFilter(items[selectedAutocompleteIndex])
        }
    }

    private func selectProject(_ project: Project) {
        if let range = inputText.range(of: "#", options: .backwards) {
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "#\(project.name) "
        }
        selectedProject = project
    }

    private func selectLabel(_ label: TaskLabel) {
        if let range = inputText.range(of: "@", options: .backwards) {
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "@\(label.name) "
        }
        if !selectedLabels.contains(where: { $0.id == label.id }) {
            selectedLabels.append(label)
        }
    }

    private func selectFilter(_ filter: Filter) {
        if let range = inputText.range(of: "!!", options: .backwards) {
            let index = (sortedFilters.firstIndex(where: { $0.id == filter.id }) ?? 0) + 1
            let before = String(inputText[..<range.lowerBound])
            inputText = before + "!!\(index) "
        }

        // Apply filter criteria to the task
        if let data = filter.criteriaJSON.data(using: .utf8),
           let criteria = try? JSONDecoder().decode(FilterCriteria.self, from: data) {
            if let raw = criteria.priorityRawValue, let p = Priority(rawValue: raw) {
                selectedPriority = p
            }
            if let projectName = criteria.projectName {
                selectedProject = allProjects.first { $0.name == projectName }
            }
            if let labelName = criteria.labelName {
                if let label = allLabels.first(where: { $0.name == labelName }),
                   !selectedLabels.contains(where: { $0.id == label.id }) {
                    selectedLabels.append(label)
                }
            }
        }
    }

    // MARK: - Save

    private func saveAndDismiss() {
        speechService.stopRecording()
        let title = cleanTitle
        guard !title.isEmpty else { return }
        HapticManager.taskAdded()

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

        let createLog = ActivityLog(action: "Created")
        task.activityLogs.append(createLog)
        modelContext.insert(createLog)
        modelContext.insert(task)
        try? modelContext.save()

        let completionService = TaskCompletionService(modelContext: modelContext)
        completionService.updateBadgeCount()

        let syncService = SupabaseSyncService(modelContext: modelContext)
        Task { await syncService.pushAll() }

        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.easeOut(duration: 0.3)) {
            isPresented = false
        }
    }
}

#Preview {
    AddTaskSheet(isPresented: .constant(true))
        .modelContainer(PreviewContainer.sample)
}
