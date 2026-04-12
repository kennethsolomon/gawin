# TODO — Habit Tab

## Goal

Add a dedicated Habits tab (6th tab) to Gawin with a new `Habit` SwiftData model fully separate from `GawinTask`. Users create habits, check in daily, view a monthly calendar history (tap day → detail sheet), and track streaks with a 1-miss-per-7-day freeze. Habits sync bidirectionally to Supabase. Claude Co-work gets 4 new MCP tools.

Spec: `tasks/spec.md`

---

## Wave 1 — Data Models

- [ ] Create `Gawin/Core/Models/HabitFrequency.swift`
  - `enum HabitFrequency: String, Codable, CaseIterable { case daily, weekly, monthly }`
  - `var label: String` — "Daily", "Weekly", "Monthly"

- [ ] Create `Gawin/Core/Models/Habit.swift` — `@Model final class Habit`
  - `var name: String`
  - `var frequencyRaw: String` — backed by `HabitFrequency`
  - `var colorHex: String` — hex string, same pattern as Project
  - `var icon: String` — SF Symbol name
  - `var cueNote: String?`
  - `var rewardNote: String?`
  - `var targetCount: Int` — default 1 (times per target period)
  - `var reminderTime: Date?` — optional daily notification time
  - `var supabaseId: String?`
  - `var syncStatusRaw: String?` — backed by `SyncStatus`
  - `var updatedAt: Date?`
  - `var deletedAt: Date?`
  - `@Relationship(deleteRule: .cascade) var checkIns: [HabitCheckIn]`
  - Computed `frequency: HabitFrequency`, `syncStatus: SyncStatus`
  - Init sets `syncStatusRaw = SyncStatus.pending.rawValue`, `updatedAt = .now`

- [ ] Create `Gawin/Core/Models/HabitCheckIn.swift` — `@Model final class HabitCheckIn`
  - `var date: Date` — start of day (normalized)
  - `var completedCount: Int` — how many times completed that day (default 1)
  - `var notes: String?` — journal note for the day
  - `var supabaseId: String?`
  - `var syncStatusRaw: String?`
  - `var updatedAt: Date?`
  - `var deletedAt: Date?`
  - `var habit: Habit?` — inverse relationship
  - Computed `syncStatus: SyncStatus`

- [ ] Register both models in `GawinApp.swift` `ModelContainer` schema array

---

## Wave 2 — Streak Engine

- [ ] Create `Gawin/Core/Services/HabitStreakEngine.swift` — pure struct, no state
  - `static func currentStreak(checkIns: [Date], frequency: HabitFrequency, today: Date) -> Int`
  - `static func longestStreak(checkIns: [Date], frequency: HabitFrequency) -> Int`
  - `static func isCompletedToday(checkIns: [Date], today: Date) -> Bool`
  - `static func completionRate(checkIns: [Date], frequency: HabitFrequency, since: Date) -> Double`
  - Freeze logic: within any 7-day window, 1 missed target day does NOT break the streak (only 2+ consecutive missed days or 2+ in a 7-day window breaks it)
  - Target days per frequency: daily = every day, weekly = once per ISO week, monthly = once per calendar month

---

## Wave 3 — Supabase Sync

- [ ] Add `pushPendingHabits()` to `SupabaseSyncService`
  - Fetch `Habit` where `syncStatusRaw == "pending"` and `deletedAt == nil`
  - UPSERT to `/rest/v1/habits` (by `supabaseId` or insert new)
  - On success: set `syncStatusRaw = "synced"`, `save()`
  - Push tombstones for habits with `deletedAt != nil` and `syncStatusRaw == "pending"`, then hard-delete locally (use `try`, not `try?`)

- [ ] Add `pullHabitsLWW()` to `SupabaseSyncService`
  - GET `/rest/v1/habits` with `deleted_at=is.null`
  - For each remote record: upsert locally by `supabaseId`, set `syncStatusRaw = "synced"`
  - Soft-delete local habits not in remote response (set `deletedAt`, `syncStatusRaw = "pending"`)

- [ ] Add `pushPendingCheckIns()` to `SupabaseSyncService`
  - Same pattern as pushPendingHabits but for `HabitCheckIn` → `/rest/v1/habit_check_ins`

- [ ] Add `pullCheckInsLWW()` to `SupabaseSyncService`
  - Same pattern as pullHabitsLWW but for `HabitCheckIn`

- [ ] Wire into `syncAll()`: call all 4 methods in pull-then-push order
  - `pullHabitsLWW()` → `pullCheckInsLWW()` → `pushPendingHabits()` → `pushPendingCheckIns()`

---

## Wave 4 — Notifications

- [ ] Create `Gawin/Core/Services/HabitNotificationService.swift`
  - `static func scheduleReminder(for habit: Habit)` — schedule a repeating daily `UNCalendarNotificationTrigger` at `habit.reminderTime`; notification id = `"habit-\(habit.id)"`
  - `static func cancelReminder(for habit: Habit)` — remove pending notification by id
  - `static func rescheduleAll(habits: [Habit], context: ModelContext)` — called on app launch to sync notification state

---

## Wave 5 — Navigation

- [ ] Update `Gawin/Navigation/AppTab.swift`
  - Add `case habits = "Habits"` between `.browse` and `.insights`
  - Add `icon` for habits: `"checkmark.gobackward"` or `"figure.walk"` (TBD in implementation)

- [ ] Update `Gawin/Navigation/TabRootView.swift`
  - Add `Tab("Habits", systemImage: AppTab.habits.icon, value: .habits) { NavigationStack { HabitsView() } }` between Browse and Insights tabs

---

## Wave 6 — Views

- [ ] Create `Gawin/Features/Habits/HabitsView.swift`
  - `@Query` fetching `Habit` where `deletedAt == nil`, sorted by name
  - List of `HabitRowView` per habit (name, icon, color accent, streak count, today's completion status)
  - Tap row → navigate to `HabitDetailView`
  - Floating `+` button → sheet `AddHabitSheet`
  - Check-in button per row: tap → create `HabitCheckIn` for today, set `syncStatus = .pending`, save, trigger sync

- [ ] Create `Gawin/Features/Habits/HabitDetailView.swift`
  - Header: habit name, icon, color, current streak, longest streak
  - Monthly calendar grid: 7-column grid (Sun–Sat), each cell shows day number + completion indicator
  - Tap a day → sheet `HabitDayDetailSheet` showing that day's check-in notes and count
  - Month navigation: prev/next month buttons
  - Edit button → `AddHabitSheet` in edit mode

- [ ] Create `Gawin/Features/Habits/AddHabitSheet.swift`
  - Fields: name (TextField), frequency (Picker), color (color palette, same as Project), icon (SF Symbol picker grid), cue note, reward note, target count (Stepper, min 1), reminder time (DatePicker toggle)
  - Save: create/update `Habit`, set `syncStatus = .pending`, save, schedule/cancel notification, trigger sync
  - Delete (edit mode): soft-delete (`deletedAt = .now`, `syncStatus = .pending`), cancel notification, save, trigger sync

- [ ] Create `Gawin/Features/Habits/HabitDayDetailSheet.swift`
  - Shows: date, completion count, notes (editable)
  - Save note → update `HabitCheckIn`, set `syncStatus = .pending`, save, trigger sync

---

## Wave 7 — MCP Server

- [ ] Add `list_habits` tool to `gawin-mcp/src/server.ts`
  - Query `habits` table (non-deleted), join `habit_check_ins` for today's completion
  - Compute current streak in-memory (batch fetch all check-ins)
  - Return: `[{ id, name, frequency, colorHex, icon, currentStreak, isCompletedToday }]`

- [ ] Add `add_habit` tool
  - Params: `name: z.string()`, `frequency: z.enum(["daily","weekly","monthly"])`, `color: z.string().optional()`, `icon: z.string().optional()`
  - Insert into `habits` table with `sync_status = "synced"`, `updated_at = now()`
  - Return confirmation with created habit id

- [ ] Add `check_in_habit` tool
  - Params: `habit_id: z.string()`, `date: z.string().optional()` (ISO date, defaults to today)
  - Upsert into `habit_check_ins` table
  - Return: updated streak count

- [ ] Add `get_habit_summary` tool
  - Params: `habit_id: z.string()`
  - Fetch all check-ins for habit, compute: currentStreak, longestStreak, completionRate (last 30 days), totalCheckIns
  - Return summary object

---

## Wave 8 — Tests

- [ ] Unit tests for `HabitStreakEngine`:
  - `test_currentStreak_allDailyConsecutive()`
  - `test_currentStreak_oneMissIn7DaysDoesNotBreak()`
  - `test_currentStreak_twoMissesBreak()`
  - `test_longestStreak_multipleRuns()`
  - `test_isCompletedToday_true()`
  - `test_isCompletedToday_false()`
  - `test_completionRate_partial()`
  - `test_weeklyStreak_onePerWeek()`
  - `test_monthlyStreak_onePerMonth()`

- [ ] Unit tests for `HabitNotificationService`:
  - `test_scheduleReminder_requestsAuthorization()`
  - `test_cancelReminder_removesIdentifier()`

---

## Supabase Schema (apply manually in Supabase dashboard)

```sql
create table habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  name text not null,
  frequency text not null check (frequency in ('daily','weekly','monthly')),
  color_hex text not null default '#34C759',
  icon text not null default 'checkmark.circle',
  cue_note text,
  reward_note text,
  target_count int not null default 1,
  reminder_time timestamptz,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  deleted_at timestamptz
);

create table habit_check_ins (
  id uuid primary key default gen_random_uuid(),
  habit_id uuid references habits(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  date date not null,
  completed_count int not null default 1,
  notes text,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  deleted_at timestamptz,
  unique (habit_id, date)
);

alter table habits enable row level security;
alter table habit_check_ins enable row level security;

create policy "users own habits" on habits for all using (auth.uid() = user_id);
create policy "users own check-ins" on habit_check_ins for all using (auth.uid() = user_id);
```

---

## Verification

```bash
# Build check
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build

# Test suite
xcodebuild test -project Gawin.xcodeproj -scheme GawinTests -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

---

## Acceptance Criteria

- [ ] Create a habit → appears in Habits tab immediately
- [ ] Tap check-in → streak increments, calendar cell fills for today
- [ ] Tap a calendar day → detail sheet shows that day's check-in
- [ ] Miss 1 of 7 target days → streak does NOT reset
- [ ] Miss 2+ → streak resets to 0
- [ ] Habits sync to Supabase on create/edit/delete/check-in
- [ ] Soft-delete: swipe delete sets `deletedAt`, pushes tombstone before local hard-delete
- [ ] Reminder time set → notification fires at that time daily
- [ ] `list_habits` MCP tool returns correct streak + today's status
- [ ] `check_in_habit` marks habit done for today via Claude

---

## Workflow Status

- [x] Spec written (tasks/spec.md)
- [ ] Plan written
- [ ] Branch created
- [ ] Tests written (RED)
- [ ] Implementation complete (GREEN)
- [ ] Scope check passed
- [ ] Committed
- [ ] Gates passed
- [ ] PR created
