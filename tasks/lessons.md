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
