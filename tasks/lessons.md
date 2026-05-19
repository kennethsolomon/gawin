# Lessons Learned

<!-- Append-only. Never overwrite. -->

### [2026-03-25] SmartTextView shouldFocus must be a one-shot, not persistent state

**Bug:** Description field focus kept jumping back to title whenever the user typed a character.
**Root cause:** `shouldFocus: Bool` in SmartTextView is checked on every `updateUIView` call. If it stays `true` after initial focus, any SwiftUI re-render (e.g. from `@State` changes) will re-steal focus.
**Prevention:** `shouldFocus` (or any UIViewRepresentable focus trigger) must be reset to `false` after firing. Use `@FocusState` on sibling fields and an `onChange` handler to clear the trigger when focus moves away intentionally.

### [2026-03-25] SwiftData migration crash with non-optional new fields

**Bug:** App crashed on launch on a device after adding `syncStatusRaw: String` and `updatedAt: Date` to existing models. SwiftData's inferred migration adds the columns as NULL in SQLite, and fetching those records crashes when NULL is assigned to a non-optional Swift property.

**Root cause:** SwiftData has no `@Attribute(defaultValue:)` like Core Data. Non-optional properties added to existing models will have NULL in existing rows.

**Prevention:** When adding new stored properties to existing SwiftData models, make them **optional** (`String?`, `Date?`) unless you provide a full `VersionedSchema` migration plan with explicit defaults.

### [2026-03-25] Missing Gawin scheme — always define schemes in project.yml

**Bug:** Only `GawinWidgetExtension` scheme appeared in Xcode after regenerating. The main app scheme was absent, making it impossible to run or deploy the app.

**Root cause:** xcodegen does not create shared `xcshareddata/xcschemes/*.xcscheme` files unless a `schemes:` block is defined in `project.yml`. Without it, Xcode auto-creates user schemes on first open but they can disappear after regeneration.

**Prevention:** Always define explicit `schemes:` entries in `project.yml` for every runnable target. Run `xcodebuild -list` after every `xcodegen generate` to verify schemes are present.

### [2026-03-29] Picker tag names must not collide with seeded project names

**Bug:** `projectPicker` used a generic name-based setter (`allProjects.first { $0.name == name }`). The hardcoded "Inbox" tag matched the seeded "Inbox" Project record, causing it to set `task.project = InboxProject` instead of nil.
**Root cause:** Seeded Project records are included in all `@Query(filter: #Predicate<Project> { $0.deletedAt == nil })` fetches unless explicitly filtered.
**Prevention:** When adding a hardcoded option to a picker that maps to "no selection" (nil), handle that tag explicitly in the setter — don't rely on the lookup returning nil. Also, apply the same `$0.name != "Inbox"` filter in `TaskDetailView` that BrowseView and InboxView already use.

### [2026-03-24] Optional ViewModel with .task causes blank pages
**Mistake:** Used `@State private var viewModel: SomeViewModel?` with `.task { viewModel = ... }` pattern. Views rendered blank because the optional was nil and `Group { if let vm = viewModel { ... } }` showed nothing.
**Root cause:** The `.task` modifier may not fire reliably in all SwiftUI lifecycle scenarios (TabView lazy loading, sheet presentation). The optional ViewModel pattern is fragile.
**Prevention:** Use `@Query` for data fetching in SwiftData views. It's reactive, always available, and the idiomatic SwiftData approach. Only use ViewModels for complex stateful logic (parsing, autocomplete), and initialize them eagerly, not optionally.

### [2026-05-19] App Intent cold-launch race: NotificationCenter alone is unreliable

**Mistake:** An `AppIntent` with `openAppWhenRun = true` that only posts a `NotificationCenter` notification from `perform()` will silently fail on cold launches — the notification fires before any SwiftUI view mounts its `.onReceive`, so listeners miss it.

**Root cause:** When iOS cold-launches the host app in response to an intent, `perform()` runs early in the app lifecycle (often before `WindowGroup`'s body has rendered). `NotificationCenter` does not buffer — late subscribers never see prior posts.

**Prevention:** Use a dual-path pattern for any intent that needs to drive UI state.
1. A `@MainActor @Observable` singleton "pending action" service with `requestX()` / `consumeX()` semantics (`consumeX()` returns the flag value and resets it atomically).
2. The intent calls **both** `Service.shared.requestX()` AND `NotificationCenter.default.post(.x)`.
3. The target view listens via `.onReceive(.x)` for warm-launch AND drains the pending flag in `.onAppear` for cold-launch.
4. The `consume()` pattern guarantees the action fires exactly once across all view appearances.

Reference: `PendingActionService.swift` + `QuickAddTaskIntent.perform()` + `TabRootView.onAppear` for the canonical implementation.

### [2026-05-19] Never string-interpolate IntentDialog into the dialog parameter

**Bug:** Shortcuts confirmation modal showed raw Swift debug dump (`IntentDialog(storage: AppIntents.IntentDialog.Storage.dialog(<LNStaticDeferredLocalizedString: …>))`) instead of the intended message.

**Root cause:** `.result(dialog: "\(IntentDialog(stringLiteral: text))")` interpolates the IntentDialog instance into a string, which produces the default `description` of the storage struct. That string then gets re-converted back into an IntentDialog via `ExpressibleByStringInterpolation` — but the resulting dialog contains the debug dump, not the original text.

**Prevention:** Always pass `IntentDialog` directly, never wrapped in interpolation.
- Wrong: `.result(dialog: "\(IntentDialog(stringLiteral: text))")`
- Right: `.result(dialog: IntentDialog(stringLiteral: text))`
- Also right: `.result(dialog: "\(text)")` — the dialog parameter is `ExpressibleByStringInterpolation`, so a plain string literal interpolation works.

### [2026-05-19] Drop `ProvidesDialog` from action intents — keep it for query intents

**Mistake:** All AppIntents declared `func perform() async throws -> some IntentResult & ProvidesDialog` and returned `.result(dialog: …)`. In Shortcuts, this rendered a blocking modal with a "Done" button after every save/complete action — terrible for a hands-free Back Tap → Quick Add flow.

**Root cause:** `ProvidesDialog` tells Shortcuts to show a confirmation modal that the user must dismiss. This is the right UX when the intent's purpose is to surface information (Today, Inbox, Summary). It's the wrong UX for actions that should be fire-and-forget (Add Task, Complete Task).

**Prevention:** Categorize intents and pick the return type accordingly.
- Action intents (Add, Complete, Delete, Update, etc.) → `func perform() async throws -> some IntentResult` returning `.result()`. Shortcuts shows a brief auto-dismissing checkmark.
- Query intents (List, Show, Get, Summary) → keep `& ProvidesDialog` and return `.result(dialog: …)`. The dialog IS the value.
- For auth/error early-returns inside an action intent, just `return .result()` silently — don't add ProvidesDialog back just to surface "please sign in".

### [2026-05-19] App Shortcuts don't appear in Back Tap until added to Shortcuts library

**Discovery:** Even when an app registers `AppShortcutsProvider` correctly, the intents do NOT appear in Settings → Accessibility → Touch → Back Tap → Triple Tap → Shortcuts UNTIL the user has added them to their personal Shortcuts library via the Shortcuts app.

**Prevention:** When telling users how to wire Back Tap to an App Intent, the steps are:
1. Open the Shortcuts app
2. Find your app's section under "From Your Apps" (or scroll All Shortcuts)
3. Tap the desired intent → tap "Add Shortcut" / "+"
4. THEN go to Settings → Back Tap and bind it.

Document this in the in-app setup instructions ("Siri & Back Tap" section in Profile) — users will not figure it out on their own.
