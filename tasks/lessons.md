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

### [2026-03-24] Optional ViewModel with .task causes blank pages
**Mistake:** Used `@State private var viewModel: SomeViewModel?` with `.task { viewModel = ... }` pattern. Views rendered blank because the optional was nil and `Group { if let vm = viewModel { ... } }` showed nothing.
**Root cause:** The `.task` modifier may not fire reliably in all SwiftUI lifecycle scenarios (TabView lazy loading, sheet presentation). The optional ViewModel pattern is fragile.
**Prevention:** Use `@Query` for data fetching in SwiftData views. It's reactive, always available, and the idiomatic SwiftData approach. Only use ViewModels for complex stateful logic (parsing, autocomplete), and initialize them eagerly, not optionally.
