# TODO — Back Tap → Quick Add Task

## Goal

Make iOS triple-tap-back-of-phone open Gawin's AddTaskSheet by wiring the existing `QuickAddTaskIntent` to actually present the sheet, and add a "Siri & Back Tap" Profile section that explains the one-time setup. Ship as a single PR.

## Context

- `QuickAddTaskIntent.perform()` (`Gawin/Core/Services/AppIntents.swift:285-293`) currently does nothing — opens the app via `openAppWhenRun = true` and returns. The AddTaskSheet never appears.
- `gawin://add` URL + `.showAddTask` notification + TabRootView listener are all wired (GawinApp.swift:6, 172; TabRootView.swift:86).
- Cold-launch race: an intent invoked while the app is suspended posts the notification before TabRootView's `.onReceive` attaches → notification is lost.
- Both intent variants already exist: `QuickAddTaskIntent` (open sheet) and `AddTaskIntent` (silent + parameterized).
- `AppIntentsTests.swift` already exists in `GawinTests/`.

## Constraints (from CLAUDE.md + lessons.md)

- New SwiftData stored properties must be Optional. (N/A here — no model changes.)
- Sync safety rules apply if any new entity is touched. (N/A — no synced entity changes.)
- `@MainActor` for any UI-touching code path.
- TDD: write the regression test first (RED), then implement (GREEN). 100% coverage on new code.
- No `--no-verify`. Follow brainstorm → plan → branch → write-tests + execute-plan → scope-check → commit → gates → finish-feature.

---

## Wave 0 — Regression Tests FIRST (TDD RED)

- [ ] **Extend `GawinTests/AppIntentsTests.swift`** with new cases — must fail before any production code change lands.
  - Test 1: `test_pendingActionService_isInitiallyEmpty` — fresh `PendingActionService` instance has `pendingAddTask == false`.
  - Test 2: `test_pendingActionService_setAndConsume` — set `pendingAddTask = true`; `consumePendingAddTask()` returns `true` AND resets to `false`; second call returns `false`.
  - Test 3: `test_quickAddTaskIntent_setsPendingFlag` — call `QuickAddTaskIntent().perform()`, assert `PendingActionService.shared.pendingAddTask == true` afterwards. (Reset before/after to avoid test pollution.)
  - Test 4: `test_quickAddTaskIntent_postsShowAddTaskNotification` — subscribe to `.showAddTask`, call `perform()`, assert notification fires (use `XCTestExpectation`).
  - Test 5 (regression): `test_addTaskIntent_silentWithDictatedText` — call `AddTaskIntent().perform()` with `taskName = "Buy milk tomorrow !!2"` and assert: a task is inserted with `title == "Buy milk"`, `dueDate` set to tomorrow, `priority == .medium`. (Verifies the silent variant still works for Back Tap dictation use.)

---

## Wave 1 — `PendingActionService` (new)

- [ ] **Create `Gawin/Core/Services/PendingActionService.swift`** — small `@Observable` singleton for cross-cutting "the app should do X next time the UI mounts" signals.
  - `@MainActor @Observable final class PendingActionService`
  - `static let shared = PendingActionService()`
  - `private(set) var pendingAddTask: Bool = false`
  - `func requestAddTask() { pendingAddTask = true }`
  - `func consumePendingAddTask() -> Bool { let v = pendingAddTask; pendingAddTask = false; return v }`
  - `private init() {}`

## Wave 2 — Wire `QuickAddTaskIntent.perform()`

- [ ] **Edit `Gawin/Core/Services/AppIntents.swift:285-293`** — `QuickAddTaskIntent.perform()`:
  - Mark `@MainActor`.
  - Call `PendingActionService.shared.requestAddTask()`.
  - Post `NotificationCenter.default.post(name: .showAddTask, object: nil)` (covers warm-launch case where TabRootView is already mounted).
  - Return `.result()` unchanged.
  - Keep `openAppWhenRun = true`.

## Wave 3 — TabRootView consumes pending action on appear

- [ ] **Edit `Gawin/Navigation/TabRootView.swift`** — add `.onAppear` that drains pending intent (covers cold-launch race).
  - Inside `var body` after the existing `.onReceive(.showSearch)` modifier, add:
    ```swift
    .onAppear {
        if PendingActionService.shared.consumePendingAddTask() {
            withAnimation(.easeOut(duration: 0.3)) {
                showAddTask = true
            }
        }
    }
    ```
  - Behaviour: when TabRootView mounts after a cold-launch triggered by `QuickAddTaskIntent`, the pending flag is consumed and the sheet opens. Warm-launch already covered by the existing `.onReceive(.showAddTask)`.

## Wave 4 — "Siri & Back Tap" Profile section

- [ ] **Edit `Gawin/Features/Profile/ProfileView.swift`** — insert a new `Section("Siri & Back Tap")` between the existing "Appearance" section and whatever follows (Sync/About — confirm position at edit time). Section contents:
  - Short intro: `Text("Trigger Gawin shortcuts hands-free — triple-tap the back of your iPhone or say a Siri command.")`
  - Subsection header `Text("Set up Back Tap").font(.subheadline.weight(.semibold))` followed by a numbered VStack:
    1. Open the Settings app.
    2. Go to Accessibility → Touch → Back Tap.
    3. Tap Double Tap or Triple Tap.
    4. Choose Shortcut → "Quick Add" (or "Add Task" for dictated text).
  - Button `Label("Open Settings", systemImage: "gear")` → `UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)`.
  - Subsection `Text("Available Shortcuts").font(.subheadline.weight(.semibold))` followed by a `VStack(alignment: .leading)` listing: Quick Add, Add Task, Today's Tasks, Inbox, Overdue, Complete Task, Summary — each one a row with `SwiftUI.Label(name, systemImage: icon)` matching the icons in `GawinShortcuts.appShortcuts`.
  - Keep the section body in a `@ViewBuilder` private method (`siriBackTapSection`) per CLAUDE.md "break complex SwiftUI bodies into private @ViewBuilder methods" rule.

---

## Wave 5 — Verify `project.yml` includes new files

- [ ] **Check `project.yml`** — `Gawin/Core/Services/` is glob-included, so `PendingActionService.swift` will auto-pick up. Run `xcodegen generate` to regenerate the pbxproj. Verify build succeeds.

---

## Definition of Done

- All Wave 0 tests pass (`xcodebuild test -scheme Gawin`).
- Build clean for `iPhone 17 Pro Max` simulator.
- `/sk:scope-check` clean (no scope creep into MCP, sync, or unrelated areas).
- `/sk:gates` green end-to-end. No `--no-verify`.
- Manual smoke (autopilot will defer to user at PR-push gate):
  - From Shortcuts app → run "Quick Add" → AddTaskSheet appears.
  - From Shortcuts app → run "Add Task" with text "Buy milk tomorrow !!2" → task appears in Inbox, no UI presented.
- One PR opened against `main`. Do NOT merge — Kenneth merges.
- Branch name: `feat/back-tap-quick-add`.
- `/sk:learn` and `/sk:retro` run before closing.

## Acceptance Self-Check (run before opening PR)

```bash
# QuickAddTaskIntent now uses the pending-action service:
rg "PendingActionService\.shared\.requestAddTask|PendingActionService\.shared\.consumePendingAddTask" Gawin --type swift

# Profile section landed:
rg "Siri & Back Tap" Gawin/Features/Profile --type swift

# Tests landed:
rg "test_pendingActionService_|test_quickAddTaskIntent_|test_addTaskIntent_silentWithDictatedText" GawinTests --type swift
```
