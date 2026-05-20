
## 2026-04-12 — Reschedule sync fix review deferrals

- **Extract `markRescheduled()` helper** — `UpcomingView.swift` repeats `syncStatus = .pending; updatedAt = .now; try? modelContext.save()` in 6 places. A shared helper eliminates future omission risk (the exact origin of this bug).
- **Add regression test for sync invariant** — No test asserts that `dueDate` mutation sets `syncStatusRaw == "pending"`. Prevents silent future regressions on the same bug class.
- **`.onChange` form consistency** — `TaskDetailView.swift:102` uses zero-arg form; line 110 uses two-arg form. Normalize to two-arg for consistency.
- **`moveSelected()` missing `updatedAt` + save** — `UpcomingView.swift:317-326`: sets `syncStatus = .pending` but not `updatedAt = .now` or save. Pre-existing; same pattern as this fix.
- **Soft-delete on Subtask/Reminder** — `TaskDetailView.swift:225,307` calls `modelContext.delete()` directly on synced entities. Should use soft-delete pattern per CLAUDE.md.
- **Guard `completeAllOverdue()` against double-tap** — `TodayView.swift:344`: "Mark All Done" button has no in-progress guard. Synchronous `completeTask` means double-tap currently no-ops on already-completed tasks (low risk), but if `completeTask` ever becomes async this becomes a real bug. Add an `isMarkingAllDone` state flag or disable the button after first tap.
