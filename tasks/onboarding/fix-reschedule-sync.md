# Task: Fix task rescheduling not syncing to Supabase
Date: 2026-04-12 13:00
Branch: main
Flow: deep-dive → debug
Mode: autopilot
Agents: solo

## Codebase State
- Recent commits: 3cf3d1d chore: docs, ef1dab6 feat/undo-toast merge, 81dfcc4 fix(undo)
- Modified files: (clean at start)

## Detected Context
- Stack: Swift/SwiftUI + SwiftData + Supabase
- Scope: backend (sync)
- Missing context flagged: none

## Root Cause Found
rescheduleMenu(), TodayView swipe, and TaskDetailView dueDateRow all changed
task.dueDate without setting task.syncStatus = .pending.
pushPendingTasks() filters syncStatusRaw == "pending" → rescheduled tasks excluded.
Supabase confirmed stale (12 tasks 12+ days behind).

## Fix Applied
- UpcomingView.swift: rescheduleMenu() 5 actions + picker Done button
- TodayView.swift: swipe-leading Today action
- TaskDetailView.swift: .onChange(of: task.dueDate) handler

## Entry Point
Committed: fix(sync): mark task as pending sync when dueDate changes via reschedule
