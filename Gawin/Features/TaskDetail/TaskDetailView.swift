import PhotosUI
import SwiftData
import SwiftUI

struct TaskDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }, sort: \Project.name) private var allProjects: [Project]
    @Query(filter: #Predicate<TaskLabel> { $0.deletedAt == nil }, sort: \TaskLabel.name) private var allLabels: [TaskLabel]

    @Bindable var task: GawinTask

    @State private var completionService: TaskCompletionService?
    @State private var newSubtaskTitle = ""
    @State private var newCommentText = ""
    @State private var showReminderPicker = false
    @State private var reminderDate = Date.now
    @State private var showFocusTimer = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showFilePicker = false
    @State private var showRecurrenceEditor = false
    @State private var showRemoveRecurrenceAlert = false

    var body: some View {
        Form {
            Section {
                TextField("Task name", text: $task.title, axis: .vertical)
                    .font(.title3)
                    .lineLimit(1...5)

                TextField("Description", text: $task.taskDescription, axis: .vertical)
                    .lineLimit(2...5)
            }

            subtasksSection

            Section {
                dueDateRow
                priorityPicker
            }

            Section {
                projectPicker
            }

            labelsSection

            remindersSection

            commentsSection

            attachmentsSection

            recurrenceSection

            activityLogSection

            Section {
                Button {
                    showFocusTimer = true
                } label: {
                    SwiftUI.Label("Focus Mode", systemImage: "timer")
                        .foregroundStyle(Color.accentColor)
                }
            }

            Section {
                Button {
                    completionService?.toggleCompletion(task)
                } label: {
                    SwiftUI.Label(
                        task.isCompleted ? "Mark Incomplete" : "Mark Complete",
                        systemImage: task.isCompleted ? "circle" : "checkmark.circle"
                    )
                }
            }
        }
        .navigationTitle("Task Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: taskShareText)
                    .accessibilityLabel("Share task")
                Button {
                    duplicateTask()
                } label: {
                    Image(systemName: "square.on.square")
                }
                .accessibilityLabel("Duplicate task")
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .tint(.red)
                .accessibilityLabel("Delete task")
            }
        }
        .confirmationDialog(
            "Delete \"\(task.title)\"?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                task.deletedAt = .now
                task.updatedAt = .now
                task.syncStatus = .pending
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
        .onDisappear {
            try? modelContext.save()
            completionService?.updateBadgeCount()
        }
        .onChange(of: task.dueDate) {
            task.syncStatus = .pending
            task.updatedAt = .now
            try? modelContext.save()
        }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
        .fullScreenCover(isPresented: $showFocusTimer) {
            FocusTimerView(task: task)
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let compressed = ImageCompressor.compress(data) {
                    let attachment = Attachment(type: .image, data: compressed)
                    task.attachments.append(attachment)
                    modelContext.insert(attachment)
                }
                selectedPhotoItem = nil
            }
        }
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result {
                guard url.startAccessingSecurityScopedResource() else { return }
                defer { url.stopAccessingSecurityScopedResource() }
                if let data = try? Data(contentsOf: url) {
                    let fileName = url.lastPathComponent
                    let attachment = Attachment(type: .file, urlString: fileName, data: data)
                    task.attachments.append(attachment)
                    modelContext.insert(attachment)
                }
            }
        }
        .sheet(isPresented: $showRecurrenceEditor) {
            RecurrenceEditorSheet(current: task.recurringRule) { selection, applyToFuture in
                saveRecurrence(selection: selection, applyToFuture: applyToFuture)
            }
        }
        .alert("Remove Recurrence", isPresented: $showRemoveRecurrenceAlert) {
            Button("Remove", role: .destructive) { removeRecurrence() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The recurrence rule will be removed from this task.")
        }
    }

    @ViewBuilder
    private var dueDateRow: some View {
        HStack {
            SwiftUI.Label("Due Date", systemImage: "calendar")
            Spacer()
            if let dueDate = task.dueDate {
                DatePicker("", selection: Binding(
                    get: { dueDate },
                    set: { task.dueDate = $0 }
                ), displayedComponents: [.date])
                .labelsHidden()

                Button { task.dueDate = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove due date")
            } else {
                Button("Add") { task.dueDate = Date.now.startOfDay }
            }
        }
    }

    private var priorityPicker: some View {
        HStack {
            SwiftUI.Label("Priority", systemImage: "flag")
            Spacer()
            HStack(spacing: 6) {
                ForEach(Priority.allCases) { p in
                    Button {
                        task.priority = p
                    } label: {
                        Image(systemName: p.iconName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(p == .none ? .secondary : p.color)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(task.priority == p ? p.color.opacity(0.18) : Color.clear)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(task.priority == p ? p.color : Color.clear, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Priority \(p.label)")
                    .accessibilityAddTraits(task.priority == p ? [.isSelected] : [])
                }
            }
        }
    }

    private var projectPicker: some View {
        Picker(selection: Binding(
            get: { task.project?.name ?? "Inbox" },
            set: { name in
                if name == "Inbox" {
                    task.project = nil
                    task.isInbox = true
                } else {
                    task.project = allProjects.first { $0.name == name }
                    task.isInbox = false
                }
            }
        )) {
            Text("Inbox").tag("Inbox")
            ForEach(allProjects.filter { $0.name != "Inbox" }) { project in
                SwiftUI.Label(project.name, systemImage: project.icon).tag(project.name)
            }
        } label: {
            SwiftUI.Label("Project", systemImage: "folder")
        }
    }

    // MARK: - Subtasks

    private var sortedSubtasks: [Subtask] {
        task.subtasks
            .filter { $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    @ViewBuilder
    private var subtasksSection: some View {
        Section {
            ForEach(sortedSubtasks) { subtask in
                HStack(spacing: 10) {
                    Button {
                        HapticManager.light()
                        withAnimation(.snappy(duration: 0.25)) {
                            subtask.isCompleted.toggle()
                        }
                    } label: {
                        Image(systemName: subtask.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(subtask.isCompleted ? .green : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(subtask.isCompleted ? "Mark subtask incomplete" : "Mark subtask complete")

                    Text(subtask.title)
                        .strikethrough(subtask.isCompleted)
                        .foregroundStyle(subtask.isCompleted ? .secondary : .primary)

                    Spacer()

                    Button {
                        subtask.isRecurring = subtask.isRecurring == false ? nil : false
                    } label: {
                        Image(systemName: subtask.isRecurring == false ? "repeat.circle" : "repeat.circle.fill")
                            .foregroundStyle(subtask.isRecurring == false ? Color.secondary : Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(subtask.isRecurring == false ? "Include in future recurrences" : "Exclude from future recurrences")
                    .opacity(task.recurringRule != nil ? 1 : 0)
                }
            }
            .onDelete { offsets in
                let sorted = sortedSubtasks
                for index in offsets {
                    let subtask = sorted[index]
                    subtask.deletedAt = .now
                    subtask.syncStatus = .pending
                }
                try? modelContext.save()
            }

            HStack(spacing: 10) {
                Image(systemName: "plus.circle")
                    .foregroundStyle(Color.accentColor)
                TextField("Add subtask", text: $newSubtaskTitle)
                    .onSubmit {
                        addSubtask()
                    }
            }
        } header: {
            HStack {
                Text("Subtasks")
                Spacer()
                if !sortedSubtasks.isEmpty {
                    let done = sortedSubtasks.filter(\.isCompleted).count
                    Text("\(done)/\(sortedSubtasks.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func addSubtask() {
        let title = newSubtaskTitle.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let subtask = Subtask(title: title, sortOrder: task.subtasks.count)
        task.subtasks.append(subtask)
        modelContext.insert(subtask)
        newSubtaskTitle = ""
    }

    private var labelsSection: some View {
        Section("Labels") {
            ForEach(allLabels) { label in
                let isSelected = task.labels.contains { $0.id == label.id }
                Button {
                    if isSelected {
                        task.labels.removeAll { $0.id == label.id }
                    } else {
                        task.labels.append(label)
                    }
                } label: {
                    HStack {
                        Image(systemName: "tag")
                            .foregroundStyle(Color(hex: label.colorHex))
                        Text(label.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Reminders

    private var visibleReminders: [Reminder] {
        task.reminders
            .filter { $0.deletedAt == nil }
            .sorted(by: { $0.date < $1.date })
    }

    @ViewBuilder
    private var remindersSection: some View {
        Section("Reminders") {
            ForEach(visibleReminders) { reminder in
                HStack {
                    Image(systemName: "bell.fill")
                        .foregroundStyle(reminder.date < .now ? .secondary : Color.accentColor)
                        .font(.caption)
                    Text(reminder.date, style: .date)
                    Text(reminder.date, style: .time)
                    Spacer()
                }
            }
            .onDelete { offsets in
                let sorted = visibleReminders
                for index in offsets {
                    let reminder = sorted[index]
                    NotificationService.cancelReminder(taskId: task.supabaseId ?? task.persistentModelID.hashValue.description, at: reminder.date)
                    reminder.deletedAt = .now
                    reminder.syncStatus = .pending
                }
                try? modelContext.save()
            }

            if showReminderPicker {
                DatePicker("Reminder", selection: $reminderDate)
                    .datePickerStyle(.compact)

                HStack {
                    Button("Cancel") {
                        showReminderPicker = false
                    }
                    Spacer()
                    Button("Add") {
                        let reminder = Reminder(date: reminderDate, type: .atTime)
                        task.reminders.append(reminder)
                        modelContext.insert(reminder)
                        NotificationService.scheduleReminder(taskTitle: task.title, taskId: task.supabaseId ?? task.persistentModelID.hashValue.description, at: reminderDate)
                        showReminderPicker = false
                    }
                    .fontWeight(.semibold)
                }
            } else {
                Button {
                    reminderDate = task.dueDate ?? Calendar.current.date(byAdding: .hour, value: 1, to: .now)!
                    showReminderPicker = true
                } label: {
                    SwiftUI.Label("Add Reminder", systemImage: "bell.badge.plus")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    // MARK: - Comments

    @ViewBuilder
    private var commentsSection: some View {
        Section {
            ForEach(task.comments.sorted(by: { $0.createdAt > $1.createdAt })) { comment in
                VStack(alignment: .leading, spacing: 4) {
                    Text(comment.text)
                        .font(.subheadline)
                    Text(comment.createdAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            .onDelete { offsets in
                let sorted = task.comments.sorted(by: { $0.createdAt > $1.createdAt })
                for index in offsets {
                    modelContext.delete(sorted[index])
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "text.bubble")
                    .foregroundStyle(Color.accentColor)
                TextField("Add comment", text: $newCommentText, axis: .vertical)
                    .lineLimit(1...4)
                    .onSubmit { addComment() }
                if !newCommentText.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button { addComment() } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send comment")
                }
            }
        } header: {
            HStack {
                Text("Comments")
                Spacer()
                if !task.comments.isEmpty {
                    Text("\(task.comments.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func addComment() {
        let text = newCommentText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let comment = Comment(text: text)
        task.comments.append(comment)
        modelContext.insert(comment)
        newCommentText = ""
    }

    // MARK: - Attachments

    @ViewBuilder
    private var attachmentsSection: some View {
        Section {
            if !task.attachments.isEmpty {
                ForEach(task.attachments) { attachment in
                    attachmentRow(attachment)
                }
                .onDelete { offsets in
                    for index in offsets {
                        modelContext.delete(task.attachments[index])
                    }
                }
            }

            HStack(spacing: 16) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    SwiftUI.Label("Photo", systemImage: "photo")
                        .foregroundStyle(Color.accentColor)
                }

                Button {
                    showFilePicker = true
                } label: {
                    SwiftUI.Label("File", systemImage: "doc")
                        .foregroundStyle(Color.accentColor)
                }
            }
        } header: {
            HStack {
                Text("Attachments")
                Spacer()
                if !task.attachments.isEmpty {
                    Text("\(task.attachments.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func attachmentRow(_ attachment: Attachment) -> some View {
        HStack(spacing: 10) {
            if attachment.type == .image, let data = attachment.data,
               let thumb = ImageCompressor.thumbnail(data, maxDimension: 44) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: attachment.type == .image ? "photo" : "doc")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .background(Color(.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(attachment.urlString.isEmpty ? "Image" : attachment.urlString)
                    .font(.subheadline)
                    .lineLimit(1)
                if let data = attachment.data {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Activity Log

    @ViewBuilder
    private var activityLogSection: some View {
        if !task.activityLogs.isEmpty {
            Section {
                ForEach(task.activityLogs.sorted(by: { $0.createdAt > $1.createdAt }).prefix(10), id: \.id) { log in
                    HStack(spacing: 8) {
                        Image(systemName: iconForAction(log.action))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log.action)
                                .font(.subheadline)
                            if !log.detail.isEmpty {
                                Text(log.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(log.createdAt, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            } header: {
                Text("Activity")
            }
        }
    }

    private func iconForAction(_ action: String) -> String {
        switch action {
        case "Completed": return "checkmark.circle"
        case "Reopened": return "arrow.uturn.backward"
        case "Deleted": return "trash"
        case "Created": return "plus.circle"
        case "Rescheduled": return "calendar.badge.clock"
        default: return "pencil"
        }
    }

    private var taskShareText: String {
        var parts = [task.title]
        if task.priority != .none { parts.append("Priority: \(task.priority.label)") }
        if let dueDate = task.dueDate {
            parts.append("Due: \(dueDate.formatted(date: .abbreviated, time: .omitted))")
        }
        if let project = task.project { parts.append("Project: \(project.name)") }
        if !task.taskDescription.isEmpty { parts.append(task.taskDescription) }
        return parts.joined(separator: "\n")
    }

    private func duplicateTask() {
        let copy = GawinTask(
            title: task.title,
            taskDescription: task.taskDescription,
            dueDate: task.dueDate,
            priority: task.priority,
            isInbox: task.isInbox
        )
        copy.project = task.project
        copy.labels = task.labels
        modelContext.insert(copy)
        HapticManager.taskAdded()
    }

    // MARK: - Recurrence

    @ViewBuilder
    private var recurrenceSection: some View {
        Section("Recurrence") {
            if let rule = task.recurringRule {
                HStack {
                    Image(systemName: "repeat")
                    Text(describeRule(rule))
                    Spacer()
                    Button {
                        showRecurrenceEditor = true
                    } label: {
                        Image(systemName: "pencil")
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }

                Button(role: .destructive) {
                    showRemoveRecurrenceAlert = true
                } label: {
                    SwiftUI.Label("Remove Recurrence", systemImage: "xmark.circle")
                }
            } else {
                Button {
                    showRecurrenceEditor = true
                } label: {
                    SwiftUI.Label("Add Recurrence", systemImage: "repeat")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func saveRecurrence(selection: SelectedRecurrence?, applyToFuture: Bool) {
        if selection == nil {
            removeRecurrence()
            return
        }
        guard let selection else { return }

        if let existing = task.recurringRule {
            if !applyToFuture {
                // Snapshot current (old) rule for next spawn
                let snapshot = RecurringRule(
                    frequency: existing.frequency,
                    interval: existing.interval,
                    daysOfWeek: existing.daysOfWeek,
                    endDate: existing.endDate
                )
                modelContext.insert(snapshot)
                task.nextSpawnRule = snapshot
            } else {
                task.nextSpawnRule = nil
            }
            existing.frequency = selection.frequency
            existing.daysOfWeek = selection.daysOfWeek
            existing.syncStatus = .pending
            existing.updatedAt = .now
        } else {
            let rule = RecurringRule(
                frequency: selection.frequency,
                daysOfWeek: selection.daysOfWeek
            )
            modelContext.insert(rule)
            task.recurringRule = rule
        }

        task.syncStatus = .pending
        task.updatedAt = .now
        try? modelContext.save()
    }

    private func removeRecurrence() {
        guard let rule = task.recurringRule else { return }
        rule.deletedAt = .now
        rule.syncStatus = .pending
        task.recurringRule = nil
        task.syncStatus = .pending
        task.updatedAt = .now
        try? modelContext.save()
    }

    private func describeRule(_ rule: RecurringRule) -> String {
        switch rule.frequency {
        case .daily: return "Every day"
        case .weekly:
            if rule.daysOfWeek.isEmpty { return "Weekly" }
            let names = rule.daysOfWeek.map { DateHelper.weekdayName(from: $0) }
            return "Every \(names.joined(separator: ", "))"
        case .monthly: return "Monthly"
        case .yearly: return "Yearly"
        }
    }
}

#Preview {
    NavigationStack {
        TaskDetailView(
            task: GawinTask(title: "Sample task", dueDate: .now, priority: .high)
        )
    }
    .modelContainer(PreviewContainer.sample)
}
