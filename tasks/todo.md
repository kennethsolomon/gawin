# TODO — Polish: Haptic Gaps + Complete All Overdue + Duplicate/Share + No-Due-Date Filter

## Goal
5 low-effort, high-ROI polish additions — no new models, no schema changes, all pure Swift additions.

---

### Wave 1 (parallel)
- [ ] Fix haptic gaps: OverdueTasksView, LabelDetailView, ProjectDetailView, CompletedTasksView — replace inline `task.deletedAt = .now` with `completionService?.deleteTask(task)` + inject `TaskCompletionService`
- [ ] TodayView: add "Mark All Done" button in overdue section header → loop `overdueTasks` calling `completionService?.completeTask(task)`
- [ ] TaskDetailView: add `.toolbar` with `ShareLink` (plain text: title + due date + priority + project) and "Duplicate" button (`modelContext.insert` clone)
- [ ] GawinApp: seed locked "No Due Date" filter (`criteriaJSON: "{\"dueDateRange\":\"noDueDate\"}"`) in `seedDataIfNeeded()`

### Wave 2 (depends on Wave 1)
- [ ] Write unit tests: filter criteria round-trip for noDueDate, duplicate task field copy, share text formatting

---

## Verification
```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild test -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Acceptance Criteria
- Swiping delete in OverdueTasksView / LabelDetailView / ProjectDetailView / CompletedTasksView triggers haptic
- "Mark All Done" button appears in TodayView overdue section header; tapping completes all overdue tasks
- TaskDetailView toolbar has Share (formats task as text) and Duplicate (clones task into same context)
- "No Due Date" appears as a locked filter in Filters & Labels view
- All new unit tests pass
