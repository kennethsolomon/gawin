# Gawin — Improvement Audit (2026-05-20)

Four parallel read-only audits: code review, performance, security, UX/accessibility. Findings only — no code changed.

---

## P0 — Critical (fix before any other work)

### Security

1. **MCP `/mcp` endpoint has zero auth** — `gawin-mcp/src/http.ts:60`
   `app.all("/mcp", ...)` is publicly reachable on Railway. Combined with #2, anyone on the internet can read/modify all your tasks.
   Fix: shared-secret middleware (`Authorization: Bearer $GAWIN_MCP_SECRET`) on `/mcp`, `/sync/check`, `/sync/time`. Add secret to iOS client.

2. **MCP uses Supabase service-role key** — `gawin-mcp/src/http.ts:7`, `server.ts:6`
   Bypasses RLS. Acceptable only behind #1's auth wall.

### Sync data-integrity (CLAUDE.md sync-safety violations)

3. **`pushTombstones` destroys offline-created records** — `SupabaseSyncService.swift:781–827`
   When `supabaseId == nil`, remote upsert is skipped but `modelContext.delete(entity)` still runs → record vanishes forever, never reached Supabase.
   Fix: `guard let sid = entity.supabaseId else { continue }` before deleting locally.

4. **`deleteRemoteTask` swallows every error with `try?`** — `SupabaseSyncService.swift:863–867`
   All five `deleteWhere` calls use `try?`. If any fails (auth expiry, 5xx), function returns success and the row lingers in Supabase forever.
   Fix: use `try`, propagate failure, retry queue.

5. **UI hard-deletes synced entities (bypasses tombstones)**
   - `TaskDetailView.swift:283, 365, 417` — Subtask, Reminder, Attachment
   - `BrowseView.swift:148` — TaskLabel
   - `BrowseView.swift:173–175` (FiltersAndLabelsView) — Filter
   All use `modelContext.delete()`. After next pull, records reappear.
   Fix: `entity.deletedAt = .now; entity.syncStatus = .pending; try? modelContext.save()`.

6. **`@Query` in SearchView missing `deletedAt == nil`** — `SearchView.swift:6`
   Loads soft-deleted tombstones into memory. In-memory filter masks it for now, but breaks the moment any callsite uses `allTasks` directly.
   Fix: add `&& $0.deletedAt == nil` to the predicate.

---

## P1 — High

### Reliability

7. **Force-unwrap on `supabaseId` will crash** — `SupabaseSyncService.swift:446` and `:690`
   `compactMap { $0.supabaseId! }` and `label.supabaseId!`. Crashes whenever an offline-created label/task hasn't synced yet.
   Fix: `compactMap { $0.supabaseId?.addingPercentEncoding(...) }`.

8. **`isSyncing` flag isn't `defer`-protected** — `SupabaseSyncService.swift:67–123`
   `syncAll`/`pullAll`/`pushAll` set `isSyncing = true` without `defer { isSyncing = false }`. A future thrown error path permanently blocks all syncs.

9. **Fire-and-forget sync after complete/delete** — `TaskCompletionService.swift:141`
   `Task { await syncService.pushAll() }` swallows errors. No retry, no surfacing to user, no `syncStatus` rollback.

10. **Sync errors hidden from main views** — `lastSyncErrorMessage` is only visible in `ProfileView.swift:122`.
    Add a non-intrusive banner on Inbox/Today when `failedCount > 0` with tap-to-retry.

### Performance

11. **Sequential pulls in `pullRemote()`** — `SupabaseSyncService.swift:195–203`
    Six `try await` calls in series; projects/labels/subtasks/reminders/recurring-rules are independent.
    Fix: `async let` for the independents, then `tasks` once dependencies resolve. ~3–5× faster cold start.

12. **No `fetchLimit` on Inbox/Today/Insights `@Query`** — `InboxView.swift:8`, `TodayView.swift:8`, `InsightsView.swift:5`
    Unbounded SwiftData scan. Power users with 1000+ tasks will feel it.
    Fix: `fetchLimit: 200` + paginated load-more, or date-bound predicate for Insights.

13. **In-memory date filter on every render** — `TodayView.swift:28–33`
    `isOverdue` / `isDueToday` computed properties run `Calendar.current.startOfDay(.now)` per task per frame.
    Fix: inline the date math into the `@Query` predicate, or cache `startOfDay` once.

14. **MCP `list_tasks` has no enforced max** — `gawin-mcp/src/server.ts:65–73`
    Caller-supplied `limit` is unbounded server-side.
    Fix: `const safeLimit = Math.min(limit ?? 50, 200)`.

15. **`InboxView` drag-reorder saves inside the loop** — `InboxView.swift:100–104`
    N saves per drag drop. Batch mutations, save once.

### Accessibility (blocks AX users)

16. **PriorityBadge / ProjectBadge convey state by color only** — `PriorityBadge.swift:7`, `ProjectBadge.swift:8`
    Daltonic users can't distinguish urgent vs medium. Add `.accessibilityLabel("Priority: …")`.

17. **TaskRowView not combined for VoiceOver** — `TaskRowView.swift:9–82`
    VO swipes through 6+ elements per task. Add `.accessibilityElement(children: .combine)` and an `.accessibilityValue` summary.

18. **Tiny remove-pill hit targets** — `ParsedMetadataView.swift:83–89`
    8×8 pt xmark, no AX label. WCAG requires 44×44pt. Add bigger tappable area + `accessibilityLabel("Remove \(text)")`.

19. **Floating + outside AX sort order** — `TabRootView.swift:57–65`
    Most important action lands last in VO order. Add `.accessibilitySortPriority(2)` and scale bottom inset with Dynamic Type.

---

## P2 — Medium

### Correctness

20. **Recurrence weekday math assumes Sunday=1** — `RecurrenceEngine.swift:67`
    `nextWeekdayOccurrence` ignores `calendar.firstWeekday`. Off-by-one for Monday-first locales.

21. **`occurrences(rule:in:)` has no iteration cap** — `RecurrenceEngine.swift:29–43`
    If `nextOccurrence` returns the same date (DST edge), infinite loop. Add max-iterations guard.

22. **`try? modelContext.save()` swallows persistence failures** — `TaskCompletionService.swift:28, 44`, `SupabaseSyncService.swift:856`
    Disk-full / model-corruption appears as success.

### Performance

23. **`pullRemote` swallows error message strings to client** — `gawin-mcp/http.ts:51`, `server.ts:101+`
    Leaks Supabase internals (table/column names, constraint detail). Map to generic messages, log detail server-side.

24. **`ProjectDetailView.activeTasks` filters in-memory** — `Gawin/Features/Browse/ProjectDetailView.swift:10–13`
    Use a scoped `@Query` instead of `project.tasks.filter`.

25. **Widget does 3 separate fetches per timeline reload** — `GawinWidget/LockScreenWidget.swift:36–39`
    Combine into one `FetchDescriptor`.

26. **`TodayView.todayGrouped` rebuilds dictionary every render** — `TodayView.swift:36`
    Move grouping into ViewModel or cache on `allDueTasks` identity.

### UX polish

27. **Full-swipe delete with no confirm** — `InboxView.swift:51`, `TodayView.swift:152`, `UpcomingView.swift:147`, `BrowseView.swift:213`
    Undo exists (good), but accidental deletes are easy. Either disable full-swipe or require a second-tap confirm. Project delete has no confirm at all.

28. **No iPad `NavigationSplitView`** — `TabRootView.swift:25`
    iPad is a stretched iPhone. Add sidebar/content/detail layout.

29. **`AddTaskSheet` keyboard handling brittle on iPad/SE** — `TabRootView.swift:80`, `SmartTextView.swift:74`, `AddTaskSheet.swift:220`
    Manual keyboard offset breaks on floating keyboard / external keyboard / SE. Use native `.sheet { } .presentationDetents([.medium, .large])`.

30. **Animations ignore Reduce Motion / Reduce Transparency** — `AddTaskSheet.swift:418`, `TaskRowView.swift:12`, `AddTaskSheet.swift:130`
    No `@Environment(\.accessibilityReduceMotion)` anywhere.

31. **Dynamic Type clipping** — `SmartTextView.swift:74` hard 80pt cap, `TaskRowView.swift:39` `.lineLimit(2)` on description, `.caption`/`.caption2` chips throughout don't scale.

32. **No cold-start loading state** — `InboxView.swift:29`, `TodayView.swift:50`
    User sees "Inbox is empty" then tasks pop in. Show a skeleton during initial pull.

---

## P3 — Notes

- **Zero test coverage on the three riskiest services**: `RecurrenceEngine`, `SupabaseSyncService`, `TaskCompletionService`. Only `TaskInputParserNLPTests.swift` exists.
- `SearchView.swift:43,51` and `ProfileView.swift:51` — un-qualified `Label`. CLAUDE.md mandates `SwiftUI.Label(...)` to avoid `TaskLabel` collision.
- `TaskDetailView.swift:170–174` — `DatePicker` with `labelsHidden()` but no `accessibilityLabel("Due date")`.
- `InsightsEngine.swift:89–90`, `TodayView.swift:43` — force-unwraps after `nil` guard. Safe today, fragile later.
- `select=*` everywhere in `SupabaseSyncService`. Low urgency, but enumerate columns as schema grows.

---

## Suggested fix order

1. **MCP auth (#1–2)** — single biggest exposure, fixable in one afternoon.
2. **Sync-safety violations (#3–6)** — silent data loss on multi-device users. Do these next.
3. **Force-unwraps + sequential pulls (#7, #11)** — crash fixes and a noticeable speedup.
4. **AX combine + labels (#16–19)** — small diffs, big impact for VO users.
5. Everything else can flow through the normal `/sk:start` → feature/bugfix queue.
