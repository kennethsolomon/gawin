# Investigation: Undo Button

**Date:** 2026-04-12
**Scope:** Map existing task completion and deletion flows, existing toast/feedback UI, and where an undo mechanism can hook in
**Status:** complete

---

## Entry Points

### Task Completion

| Type | Name | File | Handler |
|------|------|------|---------|
| Swipe (.leading) | "Done" | `Features/Inbox/InboxView.swift:52-59` | `completionService?.completeTask(task)` |
| Swipe (.trailing) | "Done" | `Features/Today/TodayView.swift:143-146,177-180` | `completionService?.completeTask(task)` |
| Swipe (.leading) | "Done" | `Features/Upcoming/UpcomingView.swift:88-95,132-139` | `completionService?.completeTask(task)` |
| Button (circle tap) | CheckButton | `Core/Components/TaskRowView.swift:11-26` | `onComplete?()` (callback) |
| Form button | "Mark Complete" | `Features/TaskDetail/TaskDetailView.swift:74-82` | `completionService?.toggleCompletion(task)` |
| Toolbar | "Complete" (bulk) | `Features/Inbox/InboxView.swift:111-116` | per-task `completeTask()` |
| Toolbar | "Complete" (bulk) | `Features/Today/TodayView.swift:94-96` | per-task `completeTask()` |
| Swipe (.leading) | "Undo" | `Features/Browse/CompletedTasksView.swift:69-76` | `completionService?.uncompleteTask(task)` |

### Task Deletion

| Type | Name | File | Handler |
|------|------|------|---------|
| Swipe (.trailing) | "Delete" | `Features/Inbox/InboxView.swift:45-51` | `deleteTask(task)` (local view method) |
| Swipe (.trailing) | "Delete" | `Features/Today/TodayView.swift:147-151,181-185` | `deleteTask(task)` (local view method) |
| Swipe (.trailing) | "Delete" | `Features/Upcoming/UpcomingView.swift:81-87,125-131` | `deleteTask(task)` (local view method) |
| Swipe (.trailing) | "Delete" | `Features/Browse/CompletedTasksView.swift:77-83` | `completionService?.deleteTask(task)` |
| Toolbar | "Delete" (bulk) | `Features/Inbox/InboxView.swift:129-134` | `deleteSelected()` |
| Toolbar | "Delete" (bulk) | `Features/Today/TodayView.swift:104-107` | `deleteSelected()` |

---

## Data Model

| Field | File | Notes |
|-------|------|-------|
| `isCompleted: Bool` | `Core/Models/GawinTask.swift:12` | Completion flag |
| `completedAt: Date?` | `Core/Models/GawinTask.swift:10` | Set on complete, nil on uncomplete |
| `deletedAt: Date?` | `Core/Models/GawinTask.swift:19` | Soft-delete tombstone |
| `syncStatus` | `Core/Models/GawinTask.swift:21-24` | .pending / .synced / .failed |
| `updatedAt: Date?` | `Core/Models/GawinTask.swift:18` | Updated on every state change |

---

## Service Layer

**`TaskCompletionService.swift`** — All state mutations go through this class.

| Method | State Changes | Calls triggerSync? | File:line |
|--------|--------------|-------------------|-----------|
| `completeTask()` | `isCompleted=true`, `completedAt=.now`, `syncStatus=.pending`, `updatedAt=.now` | YES (immediately) | :17-33 |
| `uncompleteTask()` | `isCompleted=false`, `completedAt=nil`, `syncStatus=.pending`, `updatedAt=.now` | YES (immediately) | :37-49 |
| `deleteTask()` | `deletedAt=.now`, `updatedAt=.now`, `syncStatus=.pending` | **NO** (callers save) | :63-70 |

**Critical:** `completeTask()` calls `triggerSync()` immediately after completion (line 32). Undo-complete still works post-sync because `uncompleteTask()` sends a new update to Supabase (not a reversal, just a new write). `deleteTask()` does NOT call `triggerSync()` — callers set `deletedAt` and save, sync fires later via the periodic 15s poller or app re-foreground. There is a soft-delete window.

---

## Existing Feedback UI

**Sync toast** — `GawinApp.swift:79-104` — This is a PERFECT template to reuse:
- Capsule shape, `.ultraThinMaterial` background, shadow
- `.move(edge: .top).combined(with: .opacity)` transition
- Spring animation in, easeOut animation out
- Auto-dismisses after 3 seconds via `Task.sleep`
- Positioned at the top of the screen via `ZStack(alignment: .top)`

No existing undo/action toast. No UndoManager anywhere in the codebase.

---

## Existing Tests

No tests for task completion or deletion found. `GawinTests/` contains 7 files (parser, export, insights, speech, polish, intents, datepill) — none cover completion/deletion.

---

## Load-Bearing Files Read

- `Core/Services/TaskCompletionService.swift` — owns all state transitions
- `GawinApp.swift` — sync toast pattern (lines 79-104) is the reuse target
- `Core/Components/TaskRowView.swift` — shared row, `onComplete` callback
- `Features/Browse/CompletedTasksView.swift` — already has "Undo" swipe for uncomplete
- `Core/Models/GawinTask.swift` — no undo/snapshot fields; soft-delete via `deletedAt`

---

## God Nodes

- `TaskCompletionService.swift` — all 4+ list views depend on it; undo must go through this service
- `GawinApp.swift` — hosts the sync toast pattern; a global undo toast manager fits here

---

## Unknowns / Open Questions

1. **Should undo-delete delay the sync trigger?** `deleteTask()` doesn't call `triggerSync()` so there is a window, but the 15s periodic poller will eventually fire. If we show a 3s undo toast and cancel the pending sync for that task, undo is safe. If we let sync fire before the user taps Undo, we'd need to re-create the task (more complex). → Simplest: cancel pending sync for the task during the undo window, then trigger on dismiss.
2. **Bottom vs top toast placement?** The sync toast is at `.top`. An undo toast with a button should be at `.bottom` (above the tab bar) for thumb reach — no collision with sync toast.
3. **Bulk actions** — completing/deleting multiple selected tasks. Undo-bulk would be "undo all N"? Simpler to exclude bulk undo in v1.

---

## Suggested Questions

1. How does the sync toast avoid conflicting with the undo toast if both fire in quick succession? (Placement: top vs bottom solves this.)
2. Do we want undo for both complete AND delete, or just delete?
3. Should the undo toast be a shared environment object (one instance, dequeued) or per-view state?

---

## Entry Point for Brainstorm

The sync toast in `GawinApp.swift:79-104` is the exact visual pattern to clone for an undo toast. The key architectural decision is: **single global `UndoToastManager` in the environment (mirrors how `syncToastView` lives in GawinApp) vs. local state in each list view**. Global is simpler — one ZStack, one dismiss timer, works across all 4 list views without per-view wiring.
