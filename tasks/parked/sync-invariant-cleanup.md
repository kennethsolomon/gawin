# TODO — Ship #1: Sync Invariant Cleanup

## Goal

Close the entire silent-data-loss bug class in one PR. Every `@Query`/`FetchDescriptor` on a synced entity must filter `deletedAt == nil`, every UI delete on a synced entity must use soft-delete, and the regression must land first as a test so it can never silently regress again.

**Source:** Morgan's read-only survey at `/Users/kennethsolomon/Herd/second-brain-ai/Owner's Inbox/Reports/gawin-improvement-breakdown.md` (P0-1, P0-2, P0-3, P0-5, P1-1, P1-2, P2-3).

**Out of scope:** MCP server (`gawin-mcp/`), Speech findings (P0-6), all P2/P3 not listed below. Those are separate ships.

---

## Constraints (from CLAUDE.md + lessons.md)

- All new SwiftData stored properties must be `Optional` (migration safety).
- Sync safety rule #1 — `@Query`/`FetchDescriptor` predicates on synced entities (`GawinTask`, `Project`, `TaskLabel`, `Subtask`, `Reminder`, `RecurringRule`) MUST include `deletedAt == nil`.
- Sync safety rule #2 — UI deletes on synced entities use soft-delete: `entity.deletedAt = .now; entity.syncStatus = .pending; try? modelContext.save()`. Never `modelContext.delete()`.
- Sync safety rule #3 — Remote-call-then-local-delete uses `try`, not `try?`.
- TDD — write the regression test first (RED), then implement (GREEN). 100% coverage on new code per `/sk:gates`.
- Workflow — Follow CLAUDE.md flow: brainstorm → plan → branch → write-tests + execute-plan → scope-check → smart-commit → gates → finish-feature → learn → retro. Do NOT skip gates. Do NOT use `--no-verify`.

---

## Wave 0 — Regression Test FIRST (TDD RED)

- [ ] **Create `GawinTests/SyncInvariantTests.swift`** — must fail before any production code change lands.
  - Test 1: `test_softDeletedTask_isExcludedFromActiveQuery` — insert task, soft-delete (`deletedAt = .now`), assert `FetchDescriptor<GawinTask>(predicate: #Predicate { $0.deletedAt == nil })` does not return it.
  - Test 2: `test_uiDelete_setsTombstoneAndPendingStatus` — call the soft-delete helper on a Subtask, assert `deletedAt != nil && syncStatus == .pending`.
  - Test 3: `test_softDeletedSubtask_excludedFromTaskSubtasksProjection` — task with 2 subtasks, soft-delete one, assert the view-facing projection (sorted/filtered subtasks) returns 1.
  - Test 4: `test_softDeletedLabel_excludedFromActiveLabelQuery` — same pattern for TaskLabel.
  - Test 5: `test_softDeletedReminder_excludedFromTaskRemindersProjection` — same pattern for Reminder.
  - Test 6: `test_markDirty_setsPendingAndUpdatedAt` — call `markDirty()` helper, assert `syncStatus == .pending && updatedAt` is recent.
  - Test 7: `test_pushTombstones_doesNotHardDeleteOnRemoteFailure` — already covered? Check existing tests; if missing, mock the remote failure path and assert local record stays with `deletedAt != nil`.
  - Use in-memory `ModelContainer` via `ModelConfiguration(isStoredInMemoryOnly: true)`.

---

## Wave 1 — `markDirty()` helper (P1-1)

- [ ] **Add `markDirty()` extension** — one canonical mutation marker.
  - File: `Gawin/Core/Models/GawinTask+Sync.swift` (new file) or extend the existing model file. Prefer a new `Sync` extension file scoped to all synced entities so future models pick it up.
  - Protocol approach: define `protocol SyncTrackable { var syncStatus: SyncStatus { get set }; var updatedAt: Date { get set } }` and add `extension SyncTrackable { mutating func markDirty() { syncStatus = .pending; updatedAt = .now } }`.
  - Conform: `GawinTask`, `Project`, `TaskLabel`, `Subtask`, `Reminder`, `RecurringRule` (only those that already have both properties — verify via Read first, do NOT add new properties).
  - Add `markDeleted()` companion: `mutating func markDeleted() { deletedAt = .now; syncStatus = .pending; updatedAt = .now }` for the soft-delete pattern.

---

## Wave 2 — `@Query` / `FetchDescriptor` filter additions (P0-1, P0-2)

All sites verified by Morgan against current `main` (HEAD as of 2026-05-09). Cross-check at implementation time.

### P0-1 Widget (`GawinWidget/WidgetDataProvider.swift`)
- [ ] **Line 42-44** (`fetchTodayTasks`) — add `&& task.deletedAt == nil` to predicate.
- [ ] **Line 60-62** (`fetchOverdueCount`) — add `&& task.deletedAt == nil`.
- [ ] **Line 77-79** (`fetchUpcomingTasks`) — add `&& task.deletedAt == nil`.
- [ ] **Line 101** (`fetchTotalActiveCount`) — change `#Predicate { !$0.isCompleted }` to `#Predicate { !$0.isCompleted && $0.deletedAt == nil }`.
- [ ] **Line 113** (`fetchNextTask`) — add `&& $0.deletedAt == nil`.

### P0-2 Main app `@Query` views
- [ ] **`Gawin/Features/Search/SearchView.swift:6`** — Already filters `deletedAt == nil` in-memory at L14, but the `@Query` still loads soft-deleted rows into memory. Push the filter into the predicate: `@Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil }, sort: \GawinTask.createdAt, order: .reverse)`. Then the L14 `$0.deletedAt == nil` check in `filteredTasks` becomes redundant — remove it for clarity.
- [ ] **`Gawin/Features/Kanban/KanbanView.swift:6-9`** — `activeTasks`: change predicate to `#Predicate<GawinTask> { !$0.isCompleted && $0.deletedAt == nil }`.
- [ ] **`Gawin/Features/Kanban/KanbanView.swift:12-15`** — `completedTasks`: change predicate to `#Predicate<GawinTask> { $0.isCompleted && $0.deletedAt == nil }`.
- [ ] **`Gawin/Features/Browse/FilterResultsView.swift:8`** — Currently `@Query private var allTasks: [GawinTask]` (no predicate). Init at L13 sets only sort. Change to: `_allTasks = Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil }, sort: \GawinTask.dueDate)`.
- [ ] **`Gawin/Features/Browse/BrowseView.swift:336`** — `ProjectRowView.activeTasks` already includes `&& $0.deletedAt == nil` at L342. Verify, no change needed. Note this in the plan.

---

## Wave 3 — UI hard-delete → soft-delete (P0-3)

Use `markDeleted()` helper from Wave 1.

- [ ] **`Gawin/Features/TaskDetail/TaskDetailView.swift:240`** — Subtask `.onDelete`: replace `modelContext.delete(sorted[index])` with `sorted[index].markDeleted(); try? modelContext.save()`. Also update `sortedSubtasks` (find its definition) to filter `$0.deletedAt == nil`.
- [ ] **`Gawin/Features/TaskDetail/TaskDetailView.swift:322`** — Reminder `.onDelete`: keep `NotificationService.cancelReminder(...)`, then replace `modelContext.delete(reminder)` with `reminder.markDeleted(); try? modelContext.save()`. Update the L307 `task.reminders.sorted(...)` projection to filter `deletedAt == nil` first.
- [ ] **`Gawin/Features/Browse/BrowseView.swift:148`** — TaskLabel swipe delete: replace `modelContext.delete(label); try? modelContext.save()` with `label.markDeleted(); try? modelContext.save()`. Update `favoriteLabels` projection to filter soft-deletes.
- [ ] **`Gawin/Features/Browse/FiltersAndLabelsView.swift:106`** — TaskLabel swipe delete: replace `modelContext.delete(label)` with `label.markDeleted(); try? modelContext.save()`. Verify the surrounding `@Query` for labels filters `deletedAt == nil` — if not, add it.

**Note:** `Filter` (BrowseView:173) is local-only — leave as `modelContext.delete()`. Confirm `Filter` model has no `supabaseId/deletedAt/syncStatus` before leaving alone.

---

## Wave 4 — Kill `deleteRemoteTask` dead code (P0-5)

- [ ] **`Gawin/Core/Services/SupabaseSyncService.swift:861-868`** — Delete the entire `deleteRemoteTask(supabaseId:)` function and its `// MARK: - Delete (Tombstone-based)` section comment if no other code lives under it. Verify zero callers via project-wide search before removing. The actual delete path goes through `pushTombstones()` which is correct.

---

## Wave 5 — `moveSelected()` save fix (P2-3)

- [ ] **`Gawin/Features/Upcoming/UpcomingView.swift:337-346`** — `moveSelected(to:)` mutates `task.project`, `task.isInbox`, `task.syncStatus = .pending` but never sets `updatedAt` or saves. Replace the per-task block with `task.project = project; task.isInbox = (project == nil); task.markDirty()`. After the loop, add `try? modelContext.save()`.

## Wave 6 — Apply `markDirty()` across UpcomingView (P1-1 follow-through)

- [ ] **`Gawin/Features/Upcoming/UpcomingView.swift`** — Find all 6 repeats of `syncStatus = .pending; updatedAt = .now; try? modelContext.save()` (per `tasks/tech-debt.md` 2026-04-12). Replace per-task assignments with `task.markDirty()`, leaving the `try? modelContext.save()` at the call boundary. Do NOT change behavior; only collapse the duplication.

---

## Wave 7 — Doc note (P2-3)

- [ ] **`docs/decisions.md`** — Add a short "Sync invariants" section (or pointer) referencing CLAUDE.md sync rules and pointing future agents at `markDirty()` / `markDeleted()` as the canonical mutation API. One paragraph max — CLAUDE.md is the source of truth.

---

## Definition of Done

- All boxes above checked.
- `GawinTests/SyncInvariantTests.swift` exists and passes.
- `xcodebuild test` is green for the Gawin scheme.
- `/sk:scope-check` clean (no scope creep into MCP/Speech).
- `/sk:gates` green end-to-end. No `--no-verify`.
- One PR opened against `main`. Do NOT merge — Kenneth merges.
- Branch name follows project convention (suggest: `feat/sync-invariant-cleanup`).
- `/sk:learn` and `/sk:retro` run before closing.

## Acceptance Self-Check (run before opening PR)

Run these greps to confirm no regression slipped through:

```bash
# Should return ZERO matches in production code (only test fixtures and Filter/Template/Comment/Attachment/ActivityLog/Location are local-only — verify each remaining hit is a local-only model):
rg "modelContext\.delete\(" Gawin/Features Gawin/Core --type swift

# Every @Query / FetchDescriptor on a synced entity should mention deletedAt:
rg "@Query|FetchDescriptor<GawinTask>|FetchDescriptor<Project>|FetchDescriptor<TaskLabel>|FetchDescriptor<Subtask>|FetchDescriptor<Reminder>" --type swift -A 4 | rg -B 1 "deletedAt" | head -100
```
