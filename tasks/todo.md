# TODO — Stability + High-ROI Features (No Apple Developer Account Required)

## Goal
Ship sync completeness (reminders, recurring rules, labels, retry), interactive/lock screen widgets, bulk edit in Today/Upcoming, NLP date improvements, CSV/JSON export, onboarding, and MCP enhancements — in priority order by stability impact and user value.

---

## Milestone 1: Sync Completeness

> Fixes silent data loss and makes existing features work cross-device.

#### Wave 1 — Schema migrations (parallel, no Swift changes)
- [x] Write Supabase migration: `reminders` table (id, task_id, user_id, date, type, created_at, updated_at, deleted_at)
- [x] Write Supabase migration: `recurring_rules` table (id, task_id, user_id, frequency, interval, days_of_week[], end_date, created_at, updated_at, deleted_at)
- [x] Write Supabase migration: add `updated_at` + `deleted_at` to `task_labels` junction table

#### Wave 2 — Swift sync methods (depends on Wave 1 migrations applied)
- [x] `SupabaseSyncService`: add `pushReminders()` + `pullReminders()` — push `.pending` local reminders, pull remote changes since cursor
- [x] `SupabaseSyncService`: add `pushRecurringRules()` + `pullRecurringRules()` — same pattern
- [x] `SupabaseSyncService`: fix `task_labels` pull — currently only pushes; add pull that fetches associations updated since cursor and applies locally
- [x] Wire reminders + recurring rules into `syncAll()` alongside existing tables

#### Wave 3 — Retry + visibility (depends on Wave 2)
- [x] `SupabaseSyncService`: add `retryFailed()` — find all `.failed` records across all 6 synced types, reset to `.pending`, call `syncAll()`
- [x] `ProfileView`: show sync status badge — "N items failed to sync" + "Retry" button when `failedCount > 0` (already existed, extended for Reminder + RecurringRule)

---

## Milestone 2: Widget Upgrade

> Interactive + lock screen widgets — no entitlements needed, pure WidgetKit.

#### Wave 1 — Interactive widgets (parallel)
- [x] Define `CompleteTaskIntent: AppIntent` in GawinWidget target — takes `taskSupabaseID: String`, fetches from SwiftData, marks complete
- [x] Update `TodayWidgetEntryView` medium: wrap task rows in `Button(intent: CompleteTaskIntent(...))` for iOS 17+

#### Wave 2 — Lock screen widgets (parallel, independent of Wave 1)
- [x] Define `LockScreenWidget` — `.accessoryCircular`, `.accessoryRectangular`, `.accessoryInline` families
- [x] Register in `GawinWidgetBundle`

#### Wave 3 — Polish (depends on Wave 1 + 2)
- [x] Add `widgetURL` deep links so tapping a widget opens the relevant tab

---

## Milestone 3: UX Polish

> Bulk edit consistency + smarter date parsing.

#### Wave 1 (parallel)
- [x] `TodayView`: add edit mode toggle + multi-select (Select/Done button, bulk complete/move/delete bar)
- [x] `UpcomingView`: add edit mode toggle + multi-select (same pattern)
- [x] `TaskInputParser`: extend NLP date parsing — "everyday", "in N days/weeks/months", "end of week", "end of month", "next month"

#### Wave 2 — Tests (depends on Wave 1)
- [x] Unit tests for all new NLP date patterns (at least 2 cases per pattern)

---

## Milestone 4: Export

> Data ownership. Pure local, zero risk.

#### Wave 1 (parallel)
- [x] `TaskExportService`: CSV + JSON formatters with RFC-4180 escaping, pipe-delimited multi-value fields
- [x] `BrowseView`: "Export Data" button → `UIActivityViewController` sharing both CSV + JSON files

#### Wave 2 (depends on Wave 1)
- [x] Unit test: CSV output for a task with all fields populated, a task with nil fields (no project, no due date)

---

## Milestone 5: Onboarding

> First-launch experience before sharing the app with others.

#### Wave 1 (parallel)
- [x] `OnboardingView`: 4 slides (Welcome, Smart Input, Projects + Labels, Claude Co-work) with TabView page style
- [x] `GawinApp`: `@AppStorage("hasCompletedOnboarding")` + `.fullScreenCover` on first launch — Skip/Get Started both dismiss permanently

---

## Milestone 6: MCP Enhancements

> Claude Co-work power tools.

#### Wave 1 (parallel, all in `gawin-mcp/src/server.ts`)
- [x] Add `complete_tasks` tool — accepts `{ ids: string[] }`, bulk-completes up to 50 tasks
- [x] Add `add_reminder` tool — accepts `{ taskId, date, type }` (type: atTime | beforeDue)
- [x] Update `add_task` tool — add optional `recurrence` param `{ frequency, interval, daysOfWeek?, endDate? }`
- [x] Add `add_recurring_rule` tool — standalone tool to add recurrence to existing task

#### Wave 2 — Deploy (depends on Wave 1)
- [ ] Build + deploy updated MCP server to Railway (`railway up` from `gawin-mcp/`)
- [ ] Verify tools via MCP inspector or curl test against Railway endpoint

---

## Verification

```bash
# Build check (run after each milestone)
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build

# Full test suite
xcodebuild test -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'

# MCP server (after Milestone 6)
cd gawin-mcp && npm run build && node dist/index.js
```

---

## Acceptance Criteria

### Milestone 1
- Reminders created on device A appear on device B after sync
- Recurring rules survive app reinstall (pulled from Supabase on fresh install)
- Label associations sync bidirectionally — adding a label on device A appears on device B
- Failed sync badge appears in Profile when any record is in `.failed` state; Retry button resolves it

### Milestone 2
- Tapping a task checkbox in a Today widget completes the task and updates the widget
- Lock screen shows task count, next task, and inline summary
- Tapping any widget deep-links to the correct tab

### Milestone 3
- Today and Upcoming tabs have Edit button → multi-select → bulk delete/move
- "next monday" / "in 3 days" / "end of month" parse correctly in AddTaskSheet
- NLP unit tests pass 100%

### Milestone 4
- Export produces valid CSV and JSON for all tasks
- Nil fields render as empty string (CSV) or null (JSON), not crashes
- Share sheet opens with file attachment

### Milestone 5
- First launch shows onboarding; subsequent launches skip it
- Skip and Get Started both dismiss and never show again

### Milestone 6
- `complete_tasks(["id1","id2"])` marks both complete in Supabase
- `add_task` with recurrence creates both the task and its recurring rule
- All new tools appear in MCP tool list on Railway

---

## Risks / Unknowns

- **Supabase RLS for new tables** — `reminders` and `recurring_rules` need the same `user_id = auth.uid()` RLS policies as existing tables. Must be included in migration SQL.
- **SwiftData new optional properties** — Any new stored properties added to existing models (e.g., if Reminder/RecurringRule get new sync fields) must be `Optional` per lessons learned (migration crash risk).
- **Widget AppIntent SwiftData access** — WidgetKit runs in a separate process; needs shared `ModelContainer` via App Group or `WidgetDataProvider`. Verify existing `WidgetDataProvider` supports write operations for `CompleteTaskIntent`.
- **task_labels junction sync ordering** — Task + label must both exist in Supabase before the junction row is inserted. Pull must respect this order.
- **Railway deployment** — Requires Railway CLI and valid session. If session is expired, user must run `railway login` interactively.
