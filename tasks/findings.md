# Findings

## Feature: Recurrence CRUD + Subtask Carry-Forward — 2026-04-14

**Problem:** TaskDetailView hides the recurrence section when no rule was set at creation. Existing recurring tasks have no edit UI. Spawned task occurrences don't clone subtasks. No UX confirmation when recurrence changes affect future tasks.

**Chosen approach:** Approach A — Extract `RecurrenceEditorSheet` (no date binding), wire into TaskDetailView for full CRUD. Add `nextSpawnRule: RecurringRule?` to `GawinTask` for "This task only" branching. Add `isRecurring: Bool?` to `Subtask` for per-subtask carry-forward control.

**Key decisions:**
- Always render `Section("Recurrence")` in TaskDetailView — "Add" when nil, description + Edit/Remove when set
- `RecurrenceEditorSheet`: standalone sheet reusing `SelectedRecurrence` type and weekday picker from `DateRecurrenceSheet`
- Save action sheet: "This and all future tasks" (default) vs "This task only" (stores old rule in `nextSpawnRule`)
- `spawnNextRecurrence` consumes `nextSpawnRule` once (then clears it), otherwise clones `recurringRule`
- `spawnNextRecurrence` clones subtasks where `isRecurring != false` (nil = carry forward by default)
- Subtask rows: loop icon toggle for `isRecurring` flag
- "Remove Recurrence": alert → soft-delete `RecurringRule` (`deletedAt = .now`, `syncStatus = .pending`)
- All new SwiftData fields are `Optional` (migration safety per lessons.md)

**New SwiftData fields (both Optional):**
- `GawinTask.nextSpawnRule: RecurringRule?` — stores old rule snapshot for "this task only" spawn
- `Subtask.isRecurring: Bool?` — nil/true = carry forward; false = one-time subtask

**Files:**
1. `Gawin/Features/AddTask/RecurrenceEditorSheet.swift` — new standalone recurrence editor
2. `Gawin/Features/TaskDetail/TaskDetailView.swift` — always-show section, CRUD wiring, subtask loop icons
3. `Gawin/Core/Services/TaskCompletionService.swift` — clone subtasks, consume nextSpawnRule
4. `Gawin/Core/Models/Subtask.swift` — add `isRecurring: Bool?`
5. `Gawin/Core/Models/GawinTask.swift` — add `nextSpawnRule: RecurringRule?` relationship

**Open questions:** None.

## Feature: Speech-to-Text Input — 2026-03-30

**Problem:** Users must type every task. Voice input lets them capture tasks hands-free (driving, cooking, walking) and feeds directly into the smart parsing pipeline.

**Chosen approach:** Microphone button in AddTaskSheet bottom bar (Approach A). Tap to start on-device dictation → voice streams into SmartTextView as live text → token detection fires in real-time → tap again or pause to stop. Uses Apple Speech framework only — no 3rd party.

**Key decisions:**
- On-device only (`requiresOnDeviceRecognition = true`) — privacy + offline
- Mic button placed left of send button in AddTaskSheet bottom bar, same 36x36pt circular style
- Streaming partial results into SmartTextView binding for real-time token highlighting
- Two permissions required: `NSSpeechRecognitionUsageDescription` + `NSMicrophoneUsageDescription`
- Permission requested on first mic tap, not at launch
- Stop on: second tap, 2s silence, or sheet dismissal

**Constraints (from lessons):**
- SmartTextView `shouldFocus` must be one-shot — speech text insertion must not trigger focus theft
- New stored properties must be Optional (not applicable here — no new SwiftData fields)

**Requirements Checklist:**
1. [ ] Create `SpeechRecognitionService` — wraps `SFSpeechRecognizer` + `AVAudioEngine` for streaming on-device dictation
2. [ ] Request permissions on first mic tap — `SFSpeechRecognizer.requestAuthorization()` + `AVAudioSession` microphone access
3. [ ] Add `NSSpeechRecognitionUsageDescription` + `NSMicrophoneUsageDescription` to Info.plist via `project.yml`
4. [ ] Add mic button to AddTaskSheet bottom bar (left of send button) — SF Symbol `mic.fill`, same 36x36pt circular style
5. [ ] Animate mic button active state — pulsing/glowing accent color while recording
6. [ ] Stream partial transcription results into SmartTextView's `inputText` binding in real-time
7. [ ] Token detection fires live as speech text streams in (existing SmartTextView behavior)
8. [ ] Stop recording on: second mic tap, 2-second silence timeout, or sheet dismissal
9. [ ] Handle permission denied state — show alert explaining why speech needs permission, link to Settings
10. [ ] Handle unavailable state — hide mic button if `SFSpeechRecognizer.isAvailable == false` or device lacks on-device model
11. [ ] On-device only — set `requiresOnDeviceRecognition = true` for privacy and offline support
12. [ ] Unit tests for SpeechRecognitionService (permission states, start/stop lifecycle, delegate callbacks)
13. [ ] Ensure existing SmartTextView focus management is not disrupted — speech inserts text without triggering focus theft

**Open questions:** None.

## Feature Plan: Stability + High-ROI — 2026-03-29

**Problem:** App has 6 local models never synced (reminders, recurring rules, comments, attachments, activity logs, locations), silent sync failure with no recovery, inconsistent bulk-edit UX, and no data portability. First-time UX is cold.

**Chosen approach:** 6 milestones in ROI order — sync completeness first (trust), then widget upgrade, UX polish, export, onboarding, MCP enhancements. No Apple Developer account features.

**Constraints:**
- New SwiftData stored properties must be `Optional` (lessons: migration crash if non-optional)
- Widget AppIntent needs shared ModelContainer via App Group or WidgetDataProvider (write access required)
- Supabase new tables need `user_id = auth.uid()` RLS policies in migration SQL
- task_labels pull must respect insert order (task + label before junction row)

**Requirements Checklist:**
1. [x] Reminders sync bidirectionally (Supabase table + push/pull)
2. [x] Recurring rules sync bidirectionally (Supabase table + push/pull)
3. [x] task_labels pull (currently push-only)
4. [x] Retry failed sync records with user-visible badge in ProfileView
5. [x] Interactive widgets (iOS 17+ AppIntent for task completion)
6. [x] Lock screen widgets (accessoryCircular, accessoryRectangular, accessoryInline)
7. [x] Bulk edit in TodayView (matching InboxView pattern)
8. [x] Bulk edit in UpcomingView (matching InboxView pattern)
9. [x] NLP date parsing: "next [weekday]", "in N days/weeks", "end of week/month", "next month"
10. [x] CSV + JSON export via ShareSheet
11. [x] Onboarding flow (4 slides, AppStorage flag, skip + get started)
12. [x] MCP: complete_tasks (batch), add_reminder, add_task with recurrence, add_recurring_rule

**Open questions:**
- Comments, attachments, activity logs, locations — deferred to future milestone (need Supabase tables + storage decisions)
- Collaboration (shared projects) — deferred; requires multi-user schema design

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
