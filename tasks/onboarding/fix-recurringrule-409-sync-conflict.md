# Task: Permanently fix recurring rule sync issue: Server error 409 - duplicate key value violates unique constraint "recurring_rules_task_id_key" when syncing RecurringRule to Supabase. Shown in Profile > Sync issues on iOS app.
Date: 2026-06-06 10:30
Branch: main (not yet branched for this task)
Flow: debug
Mode: autopilot
Agents: solo

## Codebase State
- Recent commits:
  - a7b055e refactor(upcoming): extract markRescheduled helper and fix moveSelected save
  - ac094ba fix(review): guard nav context against clobber + soft-deleted projects
  - 00bd574 feat(addtask): auto-select project context when adding inside a project
- Modified files:
  - M Gawin.xcodeproj/xcshareddata/xcschemes/GawinWatch.xcscheme
  - M tasks/progress.md
  - (untracked TemporaryDirectory.*/, swiftpm lock, node-compile-cache/, swift-generated-sources/ — build artifacts, not part of this task)

## Detected Context
- Stack: Swift 5.9+/SwiftUI (iOS), SwiftData + Supabase (PostgREST), per project CLAUDE.md
- Scope: backend/sync (SupabaseSyncService.swift, RecurringRule model)
- Missing context flagged: none — error message gives exact constraint name (recurring_rules_task_id_key) and HTTP status (409/code 23505), which is a known-cause anchor

## Entry Point
Routed to: /sk:debug
