# Findings

## Bug: Duplicate "Inbox" + count inconsistency — 2026-03-29

**Symptom 1:** Task detail project picker showed "Inbox" twice.
**Root cause:** `TaskDetailView.projectPicker` hardcoded `Text("Inbox")` AND `ForEach(allProjects)` included the seeded "Inbox" Project record (not filtered out unlike BrowseView/InboxView).

**Symptom 2:** Insights showed "1/3 Inbox" but Browse > Inbox showed 0.
**Root cause:** The picker's `set` closure used `allProjects.first { $0.name == name }` for ALL tags including "Inbox". Since the Inbox Project record exists, selecting hardcoded "Inbox" set `task.project = InboxProject` (not nil) → `task.isInbox = false`. Tasks lost from `isInbox`-based queries (Browse, InboxView) but appeared in InsightsEngine's `task.project?.name` grouping.

**Fix:**
1. `TaskDetailView.projectPicker`: filter `allProjects.filter { $0.name != "Inbox" }` in ForEach; handle "Inbox" tag explicitly in setter (`project = nil, isInbox = true`).
2. `GawinApp.repairInboxTasks()`: on-launch repair for tasks already corrupted (project.name == "Inbox" → nil + isInbox = true).

**Status:** RESOLVED — BUILD SUCCEEDED

## Stack Detection (2026-03-24)
- **Language**: Swift 5.9+
- **UI**: SwiftUI
- **Persistence**: SwiftData
- **Architecture**: Feature-based MVVM with @Observable
- **Target**: iOS 17.0+, iPhone 14 Pro Max primary
- **Project type**: Greenfield iOS app (task manager inspired by Todoist)

## Bug: App crash on launch (device) — 2026-03-25

**Symptom:** App immediately closes when tapped on physical device after update.

**Root cause 1:** SwiftData schema migration crash — `syncStatusRaw: String` and `updatedAt: Date` (non-optional) were added to GawinTask, Project, TaskLabel, Subtask without a VersionedSchema migration plan. Existing SQLite rows got NULL for these columns. `seedDataIfNeeded()` triggered a fetch that crashed trying to assign NULL → String.

**Root cause 2:** Missing Gawin scheme — xcodegen was not producing shared `.xcscheme` files (no `schemes:` block in `project.yml`). Only the widget extension scheme was visible in Xcode.

**Fix 1:** Made `syncStatusRaw: String?` and `updatedAt: Date?` in all 4 models. Computed `syncStatus` getter updated to use `flatMap` for nil-safe init. This allows SwiftData's inferred migration to add NULL columns without crashing.

**Fix 2:** Added explicit `schemes:` block to `project.yml` → `xcodegen generate` now produces shared `xcshareddata/xcschemes/Gawin.xcscheme`.

**Status:** RESOLVED — BUILD SUCCEEDED

## Feature: Productivity Insights — 2026-03-26

**Problem:** No analytics surface in the app. Users have no visibility into their productivity habits.

**Chosen approach:** 5th tab (`AppTab.insights`) with a dedicated `InsightsView`. Browse tab already has 7 items; a tab gives Insights first-class visibility and is within iOS HIG's 5-tab limit.

**Architecture decision:** `InsightsEngine` is a pure struct with static methods that accept `[GawinTask]`. InsightsView uses `@Query` for reactivity and passes results to InsightsEngine for computation. No `@Observable` service needed — data is read-only.

**Metrics (launch set):**
1. Daily streak — consecutive days ending today with ≥1 `completedAt`
2. This week vs last week completions (Mon–Sun buckets)
3. Completion rate this week — completed ÷ (completed + incomplete due this week)
4. By-project breakdown — completion % + count per project
5. Busiest day of week — which weekday has the most all-time completions

**Key data facts:**
- `GawinTask.completedAt: Date?` — set by TaskCompletionService on complete, cleared on uncomplete
- `GawinTask.createdAt: Date` — always present
- Soft-deleted tasks filtered via `deletedAt == nil`
- Date predicates on optional `Date?` are fragile in `#Predicate` — use in-memory filtering

**No new SwiftData stored properties** — all metrics computed from existing fields.

**Missing infrastructure:** No test target exists. Must add `GawinTests` to `project.yml` before InsightsEngine unit tests can be written.

**Open questions:** None.

## Bug: AddTaskSheet focus theft + sheet gap — 2026-03-25

**Symptom 1:** Typing in Description field jumps focus back to Task name.
**Root cause:** `SmartTextView.updateUIView` (line 59) fires on every SwiftUI re-render. `isInputFocused` stayed `true` forever, so every re-render triggered by `taskDescription` changing caused `becomeFirstResponder()` to fire on the title UITextView and steal focus.
**Fix:** Added `@FocusState var isDescriptionFocused`. When description gains focus, `isInputFocused = false` via `onChange` — SmartTextView stops competing.

**Symptom 2:** Large gap between keyboard top and "New Task" title.
**Root cause:** Sheet defaults to `.large` detent, placing navigation bar at top of full-screen sheet.
**Fix:** `.presentationDetents([.medium, .large])` — sheet opens compact at medium height.

**Status:** RESOLVED — BUILD SUCCEEDED
