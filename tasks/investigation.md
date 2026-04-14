# Investigation: Recurrence UI in TaskDetailView

**Date:** 2026-04-14
**Scope:** Recurrence display/edit in task detail, and "update future occurrences" capability
**Status:** complete

---

## Entry Points

| Type | Name | File | Handler |
|------|------|------|---------|
| View | `TaskDetailView` | `Gawin/Features/TaskDetail/TaskDetailView.swift:51` | Recurrence section (conditional on `task.recurringRule != nil`) |
| Sheet | `DateRecurrenceSheet` | `Gawin/Features/AddTask/DateRecurrenceSheet.swift` | Recurrence picker during task creation only |
| View | `AddTaskSheet` | `Gawin/Features/AddTask/AddTaskSheet.swift:584` | Creates RecurringRule on save |
| Service | `TaskCompletionService.spawnNextRecurrence` | `Gawin/Core/Services/TaskCompletionService.swift:80` | Clones rule into new task on completion |

---

## Data Model

| Model | File | Key fields | Relationships |
|-------|------|-----------|---------------|
| `RecurringRule` | `Gawin/Core/Models/RecurringRule.swift` | `frequency`, `interval`, `daysOfWeek: [Int]`, `endDate?`, `supabaseId?`, `syncStatusRaw?`, `updatedAt?`, `deletedAt?` | `task: GawinTask?` (inverse, one-to-one) |
| `GawinTask` | `Gawin/Core/Models/GawinTask.swift` | `recurringRule: RecurringRule?` | cascade delete |

### RecurrenceFrequency enum
`daily` | `weekly` | `monthly` | `yearly`

### Key architectural fact — lazy spawn model
`spawnNextRecurrence` (called on task completion) creates **one** new `GawinTask` + **one** new `RecurringRule` (a full clone). There is **no chain ID**, no parent task reference, no template. Future task instances don't exist in the DB until the current task is marked complete. This means:

> Editing a task's `recurringRule` IS effectively "update this and all future occurrences" — the next occurrence hasn't been spawned yet, and when it is, it clones the current (now-updated) rule.

---

## Existing Tests

| Layer | File | Style | Notes |
|-------|------|-------|-------|
| Unit | `GawinTests/TaskInputParserNLPTests.swift` | XCTest | NLP parsing only — "everyday" keyword |

No tests for `RecurrenceEngine`, `TaskCompletionService.spawnNextRecurrence`, or TaskDetailView recurrence UI.

---

## Load-Bearing Files Read

- `TaskDetailView.swift:51-60` — Recurrence section guarded by `if task.recurringRule != nil`; read-only text, no edit button
- `DateRecurrenceSheet.swift` — Full recurrence editor (toggle + frequency picker + weekday picker); only used from `AddTaskSheet`
- `TaskCompletionService.swift:80-104` — `spawnNextRecurrence` clones the entire rule; no chain link
- `tasks/lessons.md` — SwiftData migration warning: new non-optional properties crash on existing rows

---

## Gaps Found

### Gap 1 — Recurrence section hidden when rule is nil (Issue 1)
`TaskDetailView.swift:51`: `if task.recurringRule != nil { Section("Recurrence") { ... } }`

Tasks created without recurrence never show this section. User has no way to add recurrence after creation.

**Fix needed:** Always render the section. When `recurringRule == nil`, show an "Add" button row. Tapping opens a recurrence editor sheet.

### Gap 2 — No edit UI for existing recurrence (Issue 2)
The section only renders `Text(describeRule(rule))` — no edit button, no action. `DateRecurrenceSheet` (the only recurrence editor) is tightly coupled to `AddTaskSheet` and requires `@Binding var selectedDate: Date?` — it can't be reused standalone for edit-only use.

**Fix needed:** A standalone `RecurrenceEditorSheet` that doesn't require a date binding. Add an edit button to the recurrence row in `TaskDetailView`. On save, update `task.recurringRule` fields + set `syncStatus = .pending` + `updatedAt = .now`.

### Gap 3 — "Update future occurrences" UX expectation vs. reality
The user expects an explicit "apply to future" confirmation. In reality (lazy spawn model), editing the current task's rule IS already "update all future" — but there's no UI copy explaining this. The edit sheet should include a label: *"Changes apply to this task and all future occurrences"* so user intent is confirmed without a dialog.

---

## God Nodes

- `TaskCompletionService.swift` — owns completion + spawn; changes here affect recurrence chain creation
- `RecurringRule.swift` — model used by everything recurrence-related; adding fields requires migration care (see lessons.md)
- `DateRecurrenceSheet.swift` — only existing recurrence editor; must be refactored or its recurrence section extracted

---

## Prior Decisions Referenced

- `tasks/lessons.md` [2026-03-25]: Non-optional new SwiftData properties crash on existing rows — any new fields on `RecurringRule` must be `Optional`

---

## Unknowns / Open Questions

1. Should the "Add Recurrence" action in task detail also prompt to set/update the due date? (RecurrenceEngine requires `dueDate` to spawn the next occurrence.)
2. If a task has recurrence but no `dueDate`, `spawnNextRecurrence` silently no-ops. Should the editor warn the user?

---

## Entry Points for the Brainstorm

The simplest correct approach: extract `DateRecurrenceSheet`'s `recurrenceSection` into a new `RecurrenceEditorSheet` (no date binding), then wire it into `TaskDetailView` for both add and edit flows. No model changes needed — the lazy spawn model makes "update all future" free.
