# Spec: Habit Tab

## Metadata
- Interview rounds: 10
- Final ambiguity: 16%
- Status: PASSED
- Generated: 2026-04-12

## Goal
Add a dedicated Habits tab (6th tab) to Gawin with a new Habit entity that is fully separate from GawinTask. Users can create habits with full metadata, check in daily, view monthly calendar history with day-detail tap, and track streaks with a 1-miss-per-7-days freeze. Habits sync bidirectionally to Supabase and are accessible via 4 new MCP tools for Claude Co-work.

## Constraints
- Habit is a **separate SwiftData model** — not a GawinTask variant. No relationship to GawinTask.
- Frequency options: daily, weekly, monthly (no yearly).
- Streak forgiveness: 1 missed target day per 7 days does NOT break the streak (freeze logic).
- Each habit supports **one optional reminder time** (daily notification via UNUserNotificationCenter).
- Full Supabase sync: both `Habit` and `HabitCheckIn` require `supabaseId`, `syncStatus`, `deletedAt` (soft-delete), tombstones.
- Tab position: 6th tab between Browse and Insights.
- MCP server (Railway) must expose 4 new tools: `list_habits`, `check_in_habit`, `add_habit`, `get_habit_summary`.

## Non-Goals (explicitly excluded)
- No relationship between habits and tasks (no auto-generating tasks from habits).
- No yearly frequency.
- No multiple reminders per habit.
- No social/sharing features.
- No widgets for habits (out of scope for this feature).

## Acceptance Criteria
- [ ] User can create a habit with: name, frequency (daily/weekly/monthly), color (hex), icon (SF Symbol), cue note, reward note, target count per day (default 1), optional reminder time.
- [ ] Habit tab appears as the 6th tab in the app tab bar.
- [ ] Tapping check-in today marks the habit complete for today; streak counter increments.
- [ ] Monthly calendar grid shows completion state for each day of the current month; tapping a day opens a detail sheet with that day's check-in info.
- [ ] Streak freeze logic: 1 missed target day within any 7-day window does not break the streak.
- [ ] Current streak and longest streak are displayed per habit.
- [ ] Habits and check-ins sync bidirectionally to Supabase (push on create/edit/delete, pull on app launch/foreground).
- [ ] Soft-delete: deleting a habit sets `deletedAt` + `syncStatus = .pending`; tombstone is pushed before local hard-delete.
- [ ] Reminder: if set, a UNUserNotificationCenter notification fires at the configured time daily (or on target days for weekly/monthly).
- [ ] MCP tool `list_habits` returns all habits with name, frequency, current streak, today's completion status.
- [ ] MCP tool `check_in_habit` marks a habit complete for today (or a given date).
- [ ] MCP tool `add_habit` creates a habit by name, frequency, optional color/icon.
- [ ] MCP tool `get_habit_summary` returns streak stats, completion rate, longest streak.

## Assumptions Exposed
| Assumption | How surfaced | Resolution |
|---|---|---|
| Habits are distinct from recurring tasks | Round 1 | Confirmed: separate model, no GawinTask relationship |
| Full field set needed | Round 2 | Confirmed: name, frequency, color, icon, cue, reward, targetCount, journal per check-in |
| Sync required | Round 3 | Confirmed: full bidirectional Supabase sync for both Habit and HabitCheckIn |
| Claude Co-work access needed | Round 4 | Confirmed: 4 MCP tools required as part of done definition |
| Tab bar position | Round 5 | 6th tab (not replacing any existing tab) |
| Frequency scope | Round 6 | Daily + weekly + monthly only (no yearly) |
| Calendar history UI | Round 7 | Monthly calendar grid; tap day → detail sheet |
| Streak miss handling | Round 8 | Freeze: 1 miss per 7 days forgiven |
| Reminders | Round 9 | Yes — one optional reminder time per habit |
| MCP tool set | Round 10 | All 4: list_habits, check_in_habit, add_habit, get_habit_summary |

## Technical Context
- **SwiftData models to create**: `Habit`, `HabitCheckIn`
- **Supabase tables to create**: `habits`, `habit_check_ins`
- **SupabaseSyncService**: add `pushPendingHabits`, `pullHabitsLWW`, `pushPendingCheckIns`, `pullCheckInsLWW`
- **Notifications**: reuse `UNUserNotificationCenter` pattern; schedule/cancel on habit save
- **Tab navigation**: add `.habits` case to `AppTab` enum in `Navigation/AppTab.swift`; add `HabitsView` to `TabRootView`
- **MCP server**: `gawin-mcp/src/server.ts` — register 4 new tools; add Supabase queries
- **Existing patterns to follow**: `Project` model for color/icon; soft-delete pattern from GawinTask; sync pattern from SupabaseSyncService
- **Streak calculation**: pure function in a new `HabitStreakEngine.swift` (mirrors RecurrenceEngine pattern)

## Ontology
Core entity: `Habit` (new SwiftData model, independent of GawinTask)
Supporting concepts: `HabitCheckIn` (one per habit per day), `HabitStreakEngine` (pure streak calculator), `HabitsView` (main tab UI), `HabitDetailView` (monthly calendar + check-in sheet)
