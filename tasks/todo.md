# TODO — Recurrence CRUD + Subtask Carry-Forward

## Goal

Always show a Recurrence section in TaskDetailView with full CRUD (add/edit/delete). Editing recurrence shows an action sheet so the user can choose "This task only" or "This and all future tasks." Subtasks are cloned when a recurring task spawns its next occurrence, with a per-subtask toggle to opt out.

---

## Constraints (from lessons.md)

- All new SwiftData stored properties must be `Optional` — no non-optional fields on existing models (migration crash risk)
- Sync safety: always set `syncStatus = .pending` + `updatedAt = .now` on any mutated entity
- UI deletes on synced entities must use soft-delete (`deletedAt = .now`) not `modelContext.delete()`
- Never use `try?` on remote calls that precede local deletes — use `try` so network failure aborts the local delete
- Break complex SwiftUI bodies into `private @ViewBuilder` methods to avoid type-checker timeouts

---

## Wave 1 — Model Changes (parallel, no dependencies)

- [x] **`Subtask.swift`**: Add `var isRecurring: Bool?`
  - File: `Gawin/Core/Models/Subtask.swift`
  - Add after existing stored properties: `var isRecurring: Bool?`
  - nil or true = carry forward on spawn; false = one-time only

- [x] **`GawinTask.swift`**: Add `nextSpawnRule: RecurringRule?` relationship
  - File: `Gawin/Core/Models/GawinTask.swift`
  - Add: `@Relationship(deleteRule: .cascade) var nextSpawnRule: RecurringRule?`
  - Used to snapshot the old rule when user picks "This task only"

---

## Wave 2 — RecurrenceEditorSheet (depends on Wave 1)

- [x] **Create `Gawin/Features/AddTask/RecurrenceEditorSheet.swift`**
  - Signature: `struct RecurrenceEditorSheet: View`
  - Init params: `current: RecurringRule?`, `onSave: (SelectedRecurrence?, Bool) -> Void`
    - `Bool` = `applyToFuture` (true = this + all future, false = this task only)
  - State: `@State private var isRecurring: Bool`, `@State private var frequency: RecurrenceFrequency`, `@State private var selectedDays: Set<Int>`, `@State private var showApplyDialog: Bool = false`
  - `@Environment(\.dismiss) private var dismiss`
  - On appear: if `current != nil`, set `isRecurring = true`, `frequency = current.frequency`, `selectedDays = Set(current.daysOfWeek)`
  - Body: `NavigationStack` wrapping `ScrollView` with:
    - `recurrenceSection` (toggle "Repeat" + frequency picker + weekday picker — same UI as `DateRecurrenceSheet.recurrenceSection`)
    - If `isRecurring && current != nil`: footer `Text("Changes apply to this task and all future occurrences").font(.caption).foregroundStyle(.secondary)`
    - If `current != nil`: destructive `Button("Remove Recurrence")` at bottom → calls `onSave(nil, true)` then `dismiss()`
  - Toolbar: Cancel (dismiss without saving), Done button:
    - If `current == nil` (adding new): call `onSave(selection, true)` directly, dismiss
    - If `current != nil` (editing): set `showApplyDialog = true`
  - `.confirmationDialog("Apply Changes To", isPresented: $showApplyDialog)`:
    - `Button("This and all future tasks") { onSave(selection, true); dismiss() }`
    - `Button("This task only") { onSave(selection, false); dismiss() }`
    - `Button("Cancel", role: .cancel) {}`
  - Helper: `private var selection: SelectedRecurrence? { isRecurring ? SelectedRecurrence(frequency: frequency, daysOfWeek: frequency == .weekly ? Array(selectedDays).sorted() : []) : nil }`

---

## Wave 3 — TaskDetailView Updates (depends on Wave 2)

- [x] **Add state vars** to `TaskDetailView`:
  - `@State private var showRecurrenceEditor = false`
  - `@State private var showRemoveRecurrenceAlert = false`

- [x] **Replace conditional recurrence section** with always-visible `Section("Recurrence")`:
  - File: `Gawin/Features/TaskDetail/TaskDetailView.swift:51-60`
  - When `task.recurringRule != nil`:
    - Row: `HStack { Image(systemName: "repeat"); Text(describeRule(rule)); Spacer(); Button { showRecurrenceEditor = true } label: { Image(systemName: "pencil").foregroundStyle(Color.accentColor) } }`
    - Destructive row: `Button(role: .destructive) { showRemoveRecurrenceAlert = true } label: { Label("Remove Recurrence", systemImage: "xmark.circle") }`
  - When `task.recurringRule == nil`:
    - `Button { showRecurrenceEditor = true } label: { Label("Add Recurrence", systemImage: "repeat").foregroundStyle(Color.accentColor) }`

- [x] **Wire `RecurrenceEditorSheet`** via `.sheet(isPresented: $showRecurrenceEditor)`:
  - Pass `current: task.recurringRule`
  - `onSave` callback logic:
    - If `selection == nil`: soft-delete rule (set `rule.deletedAt = .now`, `rule.syncStatus = .pending`, `task.recurringRule = nil`)
    - If `applyToFuture == false` AND existing rule: snapshot current rule as `task.nextSpawnRule = RecurringRule(frequency: rule.frequency, interval: rule.interval, daysOfWeek: rule.daysOfWeek, endDate: rule.endDate)`; insert it; then update existing rule with new values
    - If `applyToFuture == true` AND existing rule: update existing rule fields in-place; nil out `task.nextSpawnRule`
    - If new rule (task.recurringRule == nil): create `RecurringRule`, insert, assign to `task.recurringRule`
    - Always: set `rule.syncStatus = .pending`, `rule.updatedAt = .now`, `task.syncStatus = .pending`, `task.updatedAt = .now`, `try? modelContext.save()`

- [x] **Wire remove alert** via `.alert("Remove Recurrence", isPresented: $showRemoveRecurrenceAlert)`:
  - Confirm button (destructive): soft-delete rule (`rule.deletedAt = .now; rule.syncStatus = .pending; task.recurringRule = nil; task.syncStatus = .pending; task.updatedAt = .now; try? modelContext.save()`)
  - Cancel button

- [x] **Add subtask recurring toggle** to subtask rows in `subtasksSection`:
  - Only visible when `task.recurringRule != nil`
  - Trailing `Button` per subtask row:
    - Icon: `"repeat.circle.fill"` (accent) when `isRecurring != false`; `"repeat.circle"` (secondary) when `isRecurring == false`
    - Tap: `subtask.isRecurring = subtask.isRecurring == false ? nil : false`
  - Wrap in `.opacity(task.recurringRule != nil ? 1 : 0)` to hide when no rule

---

## Wave 4 — TaskCompletionService Updates (depends on Wave 1)

- [x] **Update `spawnNextRecurrence`** in `Gawin/Core/Services/TaskCompletionService.swift:80-104`:
  - Determine spawn rule: `let spawnRule = task.nextSpawnRule ?? task.recurringRule`
  - Guard on `spawnRule` (not just `task.recurringRule`)
  - After creating `newRule` and `newTask`: clear `task.nextSpawnRule = nil` (consume once)
  - Clone subtasks where `sub.isRecurring != false`:
    ```swift
    for sub in task.subtasks where sub.isRecurring != false {
        let clone = Subtask(title: sub.title, isCompleted: false)
        clone.isRecurring = sub.isRecurring
        newTask.subtasks.append(clone)
        modelContext.insert(clone)
    }
    ```
  - Insert `newTask` and `newRule` as before

---

## Verification

```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build 2>&1 | tail -5
```

Expected: `** BUILD SUCCEEDED **`

---

## Acceptance Criteria

- [ ] Recurrence section always visible in TaskDetailView (even for tasks with no rule)
- [ ] Tasks with no rule show "Add Recurrence" — tapping opens editor, saving creates and attaches a new `RecurringRule`
- [ ] Tasks with existing rule show description + pencil edit button + "Remove Recurrence" row
- [ ] Tapping Edit opens `RecurrenceEditorSheet` pre-filled with current rule
- [ ] Saving from editor shows action sheet: "This and all future tasks" / "This task only"
- [ ] "This and all future tasks" updates the rule in-place (next spawn picks it up automatically)
- [ ] "This task only" stores old rule in `task.nextSpawnRule`; `spawnNextRecurrence` uses it once then clears it
- [ ] "Remove Recurrence" alert → soft-deletes rule, sets `syncStatus = .pending`, clears from task
- [ ] Completing a recurring task clones all subtasks where `isRecurring != false` into the new task
- [ ] Subtask rows show loop icon when task has a recurrence rule; tapping toggles `isRecurring`
- [ ] Build succeeds with no errors

---

## Risks / Unknowns

- `task.nextSpawnRule` relationship: two `RecurringRule` objects attached to one `GawinTask` (via different relationship names). Ensure SwiftData handles this correctly — both must be inserted into context before save.
- Subtask soft-delete: existing tech debt (`tasks/tech-debt.md`) notes that `TaskDetailView` uses `modelContext.delete()` directly on subtasks. This plan does not change that pattern — noted as pre-existing.
- If user removes recurrence, the loop icons on subtasks should hide (opacity 0) — relies on `task.recurringRule == nil` after remove, which SwiftData should reflect reactively.
