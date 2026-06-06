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

### [2026-05-20] SwiftData @Query predicates do NOT reach through relationships

**Discovery:** Added `@Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil })` to SearchView and assumed soft-deleted child entities (Subtasks, Reminders accessed via `task.subtasks`, `task.reminders`) would also disappear from views that rendered them. They don't. `@Query` only filters root-level collection queries. Relationship traversals (`parent.children`) yield the raw to-many array including tombstones, so a freshly soft-deleted subtask stays visible in TaskDetailView until the next full view refresh.

**Prevention:** For every model with `deletedAt`, apply the filter at BOTH layers:
- Root collection access → `@Query(filter: #Predicate<T> { $0.deletedAt == nil })`
- Relationship traversal → wrap the array in a computed `var visibleX: [T] { parent.children.filter { $0.deletedAt == nil }.sorted(...) }` and use that everywhere (ForEach, counts, badges). Never access `parent.children` directly in view code once the type is soft-deletable.

Concrete example landed in this branch: `TaskDetailView` now has `sortedSubtasks` and `visibleReminders` helpers that both filter `deletedAt == nil`; the section header count was switched from `task.subtasks.count` to `sortedSubtasks.count` so the "done/total" badge stays in sync after a swipe.

### [2026-05-20] Audit findings can overreach — verify supabaseId before applying soft-delete

**Discovery:** An audit flagged `BrowseView:173` (Filter), `TaskDetailView:417` (Comment), `TaskDetailView:469` (Attachment), and `FiltersAndLabelsView:52` (Filter) as "synced entities being hard-deleted" alongside the legitimate Subtask/Reminder/TaskLabel violations. None of them are actually synced. They have `deletedAt` fields in some cases, but no `supabaseId`, no entry in SupabaseSyncService's push/pull tables, and no entry in CLAUDE.md's synced-entity list. Converting them to soft-delete would have created phantom-tombstone records that never go away.

**Prevention:** Before applying CLAUDE.md sync-safety rules to an entity, check three signals in this order:
1. Does the model have a `supabaseId: String?` field? (Hard requirement — if no, it's local-only.)
2. Is the entity listed in CLAUDE.md's "synced entities" enumeration?
3. Does SupabaseSyncService push/pull it? (`grep -n "table: \"<name>\"" Gawin/Core/Services/SupabaseSyncService.swift`)

If any answer is no, hard-delete is the correct behavior — soft-delete just bloats the local DB.

The synced set in this codebase: `GawinTask`, `Project`, `TaskLabel`, `Subtask`, `Reminder`, `RecurringRule`. Everything else (Filter, Comment, Attachment, TaskTemplate, ActivityLog, Location) is local-only.

### [2026-05-20] Dead functions with `try?` patterns are footguns — delete, don't patch

**Discovery:** Found `SupabaseSyncService.deleteRemoteTask(supabaseId:)` — five `try? await deleteWhere(...)` calls in sequence. Zero callers across the codebase (`grep -rn "deleteRemoteTask" Gawin/` returned only the declaration). The `try?` pattern would have silently lost data on the first network failure if it were ever wired up.

**Prevention:** When responding to an audit, before patching a broken function with `try?` patterns:
1. `grep -rn <funcName>` for callers across the entire codebase
2. If zero callers → delete the function entirely. Dead code with broken patterns is a latent footgun waiting to be wired up.
3. If callers exist → fix the function AND add tests covering the error path

CLAUDE.md mandate: "If you are certain that something is unused, you can delete it completely." Lean into it.

### [2026-05-20] iOS sync layer must survive backend infra removal

**Discovery:** Gawin started with a Node/TS MCP server on Railway providing `/sync/check` and `/sync/time` endpoints for cursor management. The iOS `SupabaseSyncService` hard-coded `mcpBaseURL = "https://gawin-production.up.railway.app"` and called these endpoints unconditionally on every periodic tick. When the user decided to drop Railway entirely, these calls would 401/timeout/connect-refused forever — and the original `catch` block returned `true` from `checkForChanges`, which caused the 15-second periodic poller to hammer `syncAll()` continuously.

**Prevention:** Any optional backend integration in the iOS sync layer must satisfy three guards:
1. **Empty-credential short-circuit** — if the secret/key for the integration is unset (`Bundle.main.object(...) ?? ""`), skip the call entirely. Don't make a doomed-to-401 request.
2. **Degraded checkForChanges returns `false`, not `true`** — `false` makes the periodic poller a no-op. `true` makes it hammer sync. The semantics is "I don't know if there are changes, so don't sync speculatively"; the safer default is no work, since event-driven sync (foreground, task create/complete) still triggers `syncAll` directly.
3. **`pullRemote` must tolerate nil serverTime** — fall back to client `.now` as the sync cursor (`if let serverTime { saveLastSync(serverTime) } else { saveLastSync(.now) }`). The clock-skew buffer applied later absorbs the difference.

The Gawin/Core/Services/SupabaseSyncService.swift implementation now satisfies all three guards. The MCP server code in `gawin-mcp/` is retained for possible future redeployment, but the iOS app no longer requires it to function — Supabase REST is the actual source of truth, MCP is just a latency optimization for "are there changes since X" checks.

### [2026-06-06] Sync push must upsert on the natural key, not blindly INSERT when supabaseId is nil

**Bug:** `RecurringRule` sync got permanently stuck in `Profile > Sync issues` with `Server error 409: duplicate key value violates unique constraint "recurring_rules_task_id_key"`. Retry never resolved it.

**Root cause:** `recurring_rules.task_id` is `UNIQUE` remotely (one rule per task — supabase-schema.sql:65). `pushPendingRecurringRules` did `if let sid = rule.supabaseId { upsert-by-id } else { insert }`. Any locally-recreated `RecurringRule` (e.g. `TaskDetailView.removeRecurrence()` soft-deletes + detaches the old rule, then `saveRecurrence()` always builds a brand-new one with `supabaseId == nil`) collided on insert with the still-present remote row for that `task_id` — and it stays present forever, because `pushTombstones` only ever *soft*-deletes remotely (`upsert ... deleted_at`, never a hard DELETE). A plain `UNIQUE` constraint doesn't exclude soft-deleted rows, so the 409 recurs on every retry — permanent failure.

**Prevention:** For ANY synced entity whose remote table enforces `UNIQUE` on a foreign/natural key (a 1:1 relationship — e.g. `recurring_rules.task_id`), the push-when-`supabaseId == nil` branch must NOT be a blind `INSERT`. Use a real upsert keyed on that natural key instead: PostgREST `POST <table>?on_conflict=<column>` + `Prefer: resolution=merge-duplicates,return=representation`, and explicitly include `"deleted_at": NSNull()` in the body so merging into a stale soft-deleted row resurrects it as active. Capture the returned `id` back into `supabaseId` so subsequent pushes take the cheap PATCH-by-id path.

Before adding a `UNIQUE` constraint on anything other than `id` to a synced table, ask: "can the client ever construct a fresh local row for an entity that already has — or once had — a remote counterpart?" If yes (recreate-after-delete, multi-device races, snapshot/clone flows), the push path for that table needs `on_conflict` upsert, not `insert`. `Reminder`/`Subtask`/`TaskLabel` are safe today because their `task_id`/relationship columns are NOT unique (1:many) — this only bites 1:1 relationships.

Test seam added for this: `SupabaseSyncService.init` now takes injectable `session: URLSession = .shared` and `baseURL: String? = nil` (default-valued, no existing call site changes needed) + `GawinTests/MockURLProtocol.swift` — use these to assert on actual request shape (URL/headers/body) for any future sync-path test rather than relying on "does it crash against a fake backend".
