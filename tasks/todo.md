# TODO — Undo Button (Post-Action Toast)

## Goal

Show a capsule toast at the bottom of the screen after task completion or deletion with an "Undo" button. Tapping Undo within 3 seconds reverses the action. Toast auto-dismisses otherwise. Uses a global `UndoToastManager` in the environment — same visual pattern as the existing sync toast in GawinApp.

---

## Wave 1 — UndoToastManager + Toast View (no UI wiring yet)

- [ ] Create `Gawin/Core/Services/UndoToastManager.swift` — `@Observable @MainActor` class
  - `enum UndoAction { case completed(GawinTask), deleted(GawinTask) }`
  - `var isShowing: Bool`
  - `var pendingAction: UndoAction?`
  - `var message: String` — "Task completed" / "Task deleted"
  - `func show(action: UndoAction)` — cancels any running timer, stores action, sets `isShowing = true`, starts 3s dismiss timer
  - `func triggerUndo()` — cancels timer, executes reversal, sets `isShowing = false`
  - `func dismiss()` — called when timer fires, sets `isShowing = false`, clears `pendingAction`
  - Reversal for `.completed`: `task.isCompleted = false; task.completedAt = nil; task.syncStatus = .pending; task.updatedAt = .now`
  - Reversal for `.deleted`: `task.deletedAt = nil; task.syncStatus = .pending; task.updatedAt = .now`
  - Manager needs `ModelContext` to call `try? modelContext.save()` after reversal + trigger sync

- [ ] Create `Gawin/Core/Components/UndoToastView.swift` — capsule toast
  - `HStack`: lock icon (complete) or trash icon (delete) + message text + "Undo" `Button`
  - Same style as sync toast: `.ultraThinMaterial`, `Capsule()`, shadow, `.padding(.bottom, 88)` (above tab bar)
  - `transition(.move(edge: .bottom).combined(with: .opacity))`
  - "Undo" button calls `manager.triggerUndo()`

## Wave 2 — GawinApp Integration

- [ ] Inject `UndoToastManager` into `GawinApp` as `@State private var undoToastManager = UndoToastManager(...)`
- [ ] Add `.environment(undoToastManager)` alongside existing `.environment(authManager)`
- [ ] Add `UndoToastView` to GawinApp's root `ZStack` at `.bottom`, aligned below the sync toast's top position
  - Conditional on `undoToastManager.isShowing` (mirrors `showSyncToast` pattern)
  - `.zIndex(99)` (below sync toast's 100)
- [ ] Pass `container.mainContext` to `UndoToastManager` initializer

## Wave 3 — Wire Into Completion + Deletion Flows

- [ ] `TaskCompletionService.swift`: add `var undoToastManager: UndoToastManager?` (optional, injected)
  - In `completeTask()`: after state changes, call `undoToastManager?.show(action: .completed(task))`
  - In `deleteTask()`: after state changes, call `undoToastManager?.show(action: .deleted(task))`
  - **Remove `triggerSync()` call from `completeTask()` body** — move sync trigger to the manager's `dismiss()` so sync only fires after the undo window closes (or on `triggerUndo()` for the undo path)
  - `uncompleteTask()` and `toggleCompletion()` do NOT show undo toast (used from CompletedTasksView intentionally)

- [ ] Update all call sites that create `TaskCompletionService` to pass `undoToastManager`:
  - `InboxView`, `TodayView`, `UpcomingView`, `CompletedTasksView`, `TaskDetailView` — read from `@Environment`
  - `GawinApp.updateBadge()` — no undo needed there; pass `nil`

- [ ] View-level `deleteTask()` methods in `InboxView`, `TodayView`, `UpcomingView`:
  - These currently call `completionService?.deleteTask(task)` — that now triggers the toast via service
  - Ensure they do NOT separately call `triggerSync()` after deleteTask (sync is deferred to manager dismiss)

## Wave 4 — Tests

- [ ] Unit tests for `UndoToastManager`:
  - `test_showSetsIsShowingTrue()`
  - `test_timerDismissesAfter3Seconds()`
  - `test_triggerUndoCompletedRestoresTask()`
  - `test_triggerUndoDeletedRestoresTask()`
  - `test_secondShowCancelsPreviousTimer()`
  - `test_dismissAfterUndoDoesNotTriggerSync()` (smoke: no crash)

---

## Verification

```bash
# Build check
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build

# Test suite
xcodebuild test -project Gawin.xcodeproj -scheme GawinTests -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

---

## Acceptance Criteria

- [ ] After swiping to complete a task, a toast appears at bottom: "Task completed · Undo"
- [ ] Tapping Undo within 3 seconds marks the task incomplete and it reappears in the list
- [ ] After swiping to delete a task, a toast appears: "Task deleted · Undo"
- [ ] Tapping Undo within 3 seconds restores the task (clears `deletedAt`)
- [ ] Toast auto-dismisses after 3 seconds if Undo is not tapped
- [ ] A second action while toast is visible replaces the previous undo (no stacking)
- [ ] Sync is not triggered for the affected task during the 3s undo window

---

## Constraints (from lessons.md)

- New SwiftData stored properties must be Optional (not applicable — no new model fields)
- No UndoManager in SwiftUI environment — using custom manager pattern
- Sync safety: only use soft-delete pattern; never hard-delete synced entities from UI
