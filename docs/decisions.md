# Architecture Decision Records

A cumulative log of key design decisions made across features. Append-only — never overwrite.

## [2026-04-14] Recurrence CRUD + Subtask Carry-Forward

**Context:** TaskDetailView had no way to add or edit recurrence after task creation, and spawned recurring task occurrences did not clone subtasks.
**Decision:** Extract a standalone `RecurrenceEditorSheet`, always show the recurrence section in TaskDetailView, add `nextSpawnRule: RecurringRule?` on `GawinTask` for "this task only" branching, and add `isRecurring: Bool?` on `Subtask` to control per-subtask carry-forward.
**Rationale:** Lazy spawn model means editing the current rule already propagates to all future tasks; "this task only" is handled by snapshotting the old rule into `nextSpawnRule` and consuming it once on next spawn. All new SwiftData fields are Optional to avoid migration crashes (lessons.md constraint).
**Consequences:** Two new optional SwiftData fields (safe migration). `spawnNextRecurrence` now also clones subtasks. Action sheet on save gives explicit user awareness of change scope.
**Status:** accepted
