# TODO — P0 Audit Batch

## Goal

Land the P0 findings from `tasks/audit-improvements.md` on `fix/p0-audit-batch`:
MCP shared-secret auth, sync-safety fixes in `SupabaseSyncService`, soft-delete
conversion in UI handlers for synced entities only, and a SearchView predicate
fix. No new features. No infrastructure changes (Railway config stays in user's
hands).

## Acceptance Criteria

- [x] AC1 — `/mcp`, `/sync/check`, `/sync/time` return 401 without bearer header
- [x] AC2 — Same endpoints return 200 with valid `Authorization: Bearer $GAWIN_MCP_SECRET`
- [x] AC3 — `/health` remains unauthenticated (so Railway monitoring keeps working)
- [x] AC4 — `pushTombstones` skips local delete when `supabaseId == nil` (record preserved for safety)
- [x] AC5 — Dead `deleteRemoteTask` removed entirely (no callers)
- [x] AC6 — Subtask, Reminder, TaskLabel UI deletes use soft-delete pattern
- [x] AC7 — SearchView `@Query` predicate excludes `deletedAt != nil` at the DB layer
- [x] AC8 — All new behavior covered by tests (TDD red→green)
- [x] AC9 — `xcodebuild` clean build passes; `npm run build` in `gawin-mcp` passes
- [x] AC10 — `/sk:gates` clean (lint, deps-audit, test, security, review)

## Tasks

### MCP Server — Bearer Auth (1 commit, server only)

- [x] **1. Add bearer auth middleware** — `gawin-mcp/src/http.ts`
  - Read `GAWIN_MCP_SECRET` from `process.env`
  - If missing/empty at startup: log a warning, refuse to start (fail-closed)
  - Middleware: extract `Authorization` header → expect `Bearer <secret>` → 401 if absent or mismatched (constant-time compare)
  - Apply to `/mcp`, `/sync/check`, `/sync/time`
  - Skip on `/health` (Railway uses this for liveness probes)

- [x] **2. Add server tests** — `gawin-mcp/tests/auth.test.ts` (new file)
  - 401 without `Authorization` header
  - 401 with wrong scheme (e.g. `Basic xxx`)
  - 401 with wrong secret
  - 200 with valid `Bearer $secret`
  - 200 on `/health` with no header
  - Wire into existing test runner (vitest if present, otherwise add node:test setup)

### iOS — MCP Auth Header (same commit as MCP server change)

- [x] **3. Plumb secret into Info.plist** — `project.yml` + `Gawin/Secrets.xcconfig`
  - `project.yml`: add `GAWIN_MCP_SECRET = $(GAWIN_MCP_SECRET)` to Info.plist mapping
  - `Gawin/Secrets.xcconfig.example` (commit) — document the key with a placeholder
  - `Gawin/Secrets.xcconfig` (gitignored) — user fills the real value before build
  - `xcodegen generate` to regenerate `Gawin.xcodeproj` Info.plist binding

- [x] **4. Add header to MCP calls** — `Gawin/Core/Services/SupabaseSyncService.swift`
  - `init()`: read `GAWIN_MCP_SECRET` from `Bundle.main.object(forInfoDictionaryKey:)` into a private constant
  - `checkForChanges()` (line 162-178): set `req.setValue("Bearer \(mcpSecret)", forHTTPHeaderField: "Authorization")`
  - `pullRemote()` `/sync/time` fetch (line 186-192): same header
  - If `mcpSecret.isEmpty`: skip the MCP calls and degrade gracefully (return true from `checkForChanges`, return nil serverTime from `/sync/time`). Don't crash.

- [x] **5. iOS tests** — `GawinTests/SupabaseSyncServiceTests.swift` (new or extend)
  - `checkForChanges` sets the bearer header when secret is non-empty (use `URLProtocol` stub)
  - `checkForChanges` skips the network call and returns `true` when secret is empty

### SupabaseSyncService — Sync Safety

- [x] **6. pushTombstones nil-guard** — `SupabaseSyncService.swift:773-831`
  - For each of the 6 entity loops (tasks, projects, labels, subtasks, reminders, rules):
    - Replace the unconditional `modelContext.delete(entity)` with `guard let _ = entity.supabaseId else { continue }; modelContext.delete(entity)`
  - Semantics: if supabaseId is nil, record was never synced — keep it in local DB so a future fix (or manual remediation) can decide. Hard-deleting unsynced soft-deleted records is the audit's stated concern.

- [x] **7. Remove dead `deleteRemoteTask`** — `SupabaseSyncService.swift:859-868`
  - Verified zero callers via grep
  - Delete the entire function block
  - Remove the `// MARK: - Delete (Tombstone-based)` header

- [x] **8. Tests** — `GawinTests/SupabaseSyncServiceTests.swift`
  - `pushTombstones` test: insert GawinTask with `supabaseId = nil, deletedAt = .now`. After `pushTombstones`, fetch — record is still present (not deleted from context).
  - `pushTombstones` test: insert GawinTask with `supabaseId = "abc", deletedAt = .now`. After `pushTombstones`, fetch — record is gone from context (tombstone pushed, local cleared). Stub the remote `upsert` to succeed.
  - `pushTombstones` test: same as above but stub `upsert` to throw. After `pushTombstones`, record is still present (failed remote keeps local).

### UI — Soft-Delete Conversion

Soft-delete pattern (apply to each site):
```swift
entity.deletedAt = .now
entity.syncStatus = .pending
try? modelContext.save()
```

- [x] **9. Subtask delete in TaskDetailView** — `Gawin/Features/TaskDetail/TaskDetailView.swift:280-285`
  - Replace `modelContext.delete(sorted[index])` with soft-delete pattern
  - Leave Comment (line 417) and Attachment (line 469) hard-deletes alone — they have no `supabaseId` / aren't synced

- [x] **10. Reminder delete in TaskDetailView** — `TaskDetailView.swift:360-367`
  - Replace `modelContext.delete(reminder)` with soft-delete pattern
  - Keep the existing `NotificationService.cancelReminder(...)` call (still correct)

- [x] **11. TaskLabel delete in BrowseView (favorites swipe)** — `Gawin/Features/Browse/BrowseView.swift:146-152`
  - Replace `modelContext.delete(label); try? modelContext.save()` with soft-delete pattern
  - Leave the Filter delete at line 173 alone (Filter is local-only)

- [x] **12. TaskLabel delete in FiltersAndLabelsView** — `Gawin/Features/Browse/FiltersAndLabelsView.swift:106`
  - Same soft-delete pattern. Leave Filter delete at line 52 alone.

- [x] **13. Tests** — `GawinTests/SoftDeleteUITests.swift` (new file, view-model-level not snapshot)
  - Subtask: simulate the onDelete handler logic → record has `deletedAt != nil`, `syncStatus == .pending`, still present in context
  - Reminder: same
  - TaskLabel (both sites): same
  - Filter: hard-delete still works (regression guard against accidentally converting it)
  - Comment, Attachment: hard-delete still works (regression guard)

### SearchView Predicate

- [x] **14. Add deletedAt filter to @Query** — `Gawin/Features/Search/SearchView.swift:6`
  - Change from `@Query(sort: \GawinTask.createdAt, order: .reverse)` to `@Query(filter: #Predicate<GawinTask> { $0.deletedAt == nil }, sort: \GawinTask.createdAt, order: .reverse)`
  - Remove `$0.deletedAt == nil &&` from `filteredTasks` (line 14) since the predicate now handles it
  - Behavior identical to user but tombstones no longer load into memory

- [x] **15. Test** — `GawinTests/SearchViewQueryTests.swift` (new)
  - Insert 3 tasks: 1 normal, 1 tombstoned (`deletedAt = .now`), 1 normal
  - Fetch via the same predicate `@Query` uses
  - Assert: only the 2 normal tasks come back

### Deploy Checklist (for user — not executed by me)

- [x] **16. Write deploy checklist** — `tasks/p0-deploy-checklist.md`
  - Secret generation command: `openssl rand -hex 32`
  - Step 1: Update `Gawin/Secrets.xcconfig` with the secret. Build iOS app locally — verify `checkForChanges` calls work against current (unprotected) server (sanity check).
  - Step 2: Set `GAWIN_MCP_SECRET` env var on Railway service. Trigger redeploy.
  - Step 3: From a different machine, `curl https://gawin-production.up.railway.app/mcp` — expect 401. `curl -H 'Authorization: Bearer $secret' …` — expect 200.
  - Step 4: Open iOS app with the new build — verify sync works (check Profile screen for `lastSyncErrorMessage`).
  - Step 5: If you have the MCP server registered in Claude desktop or claude.ai for Co-work tools, update the bearer header there too (Claude's MCP config now needs the auth header).
  - Rollback: unset `GAWIN_MCP_SECRET` on Railway → middleware refuses to start. Re-set the previous (or temporarily empty) value to restore.

## Out of Scope (explicit)

- Performance findings (P1) — separate batch
- UX/accessibility findings (P1/P2) — separate batch
- Hardening for Filter/Comment/Attachment promotion to synced entities — would need schema, sync push/pull, and is a feature, not a bug fix
- Railway env var configuration — user action only
- Claude desktop / claude.ai MCP integration update — user action (documented in deploy checklist)
