# Bug Spec: Task Rescheduling Never Syncs to Supabase

## Root Cause
- **Suspect:** `rescheduleMenu()` in `UpcomingView.swift`, swipe action in `TodayView.swift`, and `dueDateRow` in `TaskDetailView.swift` — all change `task.dueDate` without setting `task.syncStatus = .pending`
- **Evidence:** 
  - Lane 1: No recent commits touched reschedule logic
  - Lane 2: `pushPendingTasks()` filters with `$0.syncStatusRaw == "pending"` — tasks that were previously synced have `syncStatusRaw = "synced"` and are excluded
  - Lane 3: Supabase data confirmed stale — e.g. "PayFlow Planner work session" still shows `due_date: 2026-04-01`, `updated_at: 2026-03-31` — 12 days behind
- **Confidence:** High

## Broken Locations (dueDate changed, syncStatus NOT set to .pending)
1. `UpcomingView.swift:260` — date picker sheet "Done" button  
2. `UpcomingView.swift:273` — quick "Today" in rescheduleMenu  
3. `UpcomingView.swift:277` — quick "Tomorrow"  
4. `UpcomingView.swift:282` — quick "Next Week"  
5. `UpcomingView.swift:293` — "Remove Date"  
6. `TodayView.swift:141` — swipe-leading "Today" action  
7. `TaskDetailView.swift:140` — DatePicker binding setter  
8. `TaskDetailView.swift:144` — "Remove date" button  
9. `TaskDetailView.swift:151` — "Add" button  

## Fix Scope
- **Minimal fix:** Add `task.syncStatus = .pending` (and `try? modelContext.save()` where missing) after every `task.dueDate` mutation
- **Regression risk:** None — pattern is identical to `deleteTask()` and `moveSelected()` which already set syncStatus correctly
- **Test to write first:** Test that rescheduling sets syncStatus = .pending
