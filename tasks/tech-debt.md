
## 2026-04-12 — Reschedule sync fix review deferrals

- ~~**Extract `markRescheduled()` helper**~~ — Resolved 2026-05-23. Added private helper in `UpcomingView.swift`; collapsed 8 triplet call sites.
- **Add regression test for sync invariant** — No test asserts that `dueDate` mutation sets `syncStatusRaw == "pending"`. Prevents silent future regressions on the same bug class.
- **`.onChange` form consistency** — `TaskDetailView.swift:102` uses zero-arg form; line 110 uses two-arg form. Normalize to two-arg for consistency.
- ~~**`moveSelected()` missing `updatedAt` + save**~~ — Resolved 2026-05-23 alongside helper extraction. Now sets `updatedAt = .now` per task and calls `try? modelContext.save()` once after the loop.
- ~~**Soft-delete on Subtask/Reminder**~~ — Stale as of 2026-05-23. Both call sites (now `TaskDetailView.swift:282-290` Subtask and `:371-380` Reminder) already use soft-delete. No remaining hard-delete on synced entities anywhere in `Gawin/Features` (verified via codebase sweep).
- **Guard `completeAllOverdue()` against double-tap** — `TodayView.swift:344`: "Mark All Done" button has no in-progress guard. Synchronous `completeTask` means double-tap currently no-ops on already-completed tasks (low risk), but if `completeTask` ever becomes async this becomes a real bug. Add an `isMarkingAllDone` state flag or disable the button after first tap.

## 2026-05-21 — NavigationContextService review deferrals

- **Integration test for ProjectDetailView ↔ NavigationContextService** — Current `NavigationContextServiceTests` only exercises the service in isolation (set/clear/init). No test covers (a) the identity-check in `ProjectDetailView.onDisappear` that prevents nav-push clobber, or (b) the `deletedAt` guard in `TabRootView.contextualInitialProject`. Testing requires XCUITest or a SwiftUI hosting harness — not currently set up in the project. Logic is small and verified manually; add when XCUITest infra exists.
- **Tests use uninserted SwiftData objects** — `test_setCurrentProject_storesProject` creates `Project(...)` without inserting into a ModelContext. Works for this case (identity-only check) but brittle if Project init grows side-effects. Migrate to in-memory ModelContainer when other SwiftData tests do.
