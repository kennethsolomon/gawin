# Gawin — Task Manager iOS App

## Current Sprint

- [x] Project scaffolding (git, CLAUDE.md, tasks/, .claude/)
- [x] Create Xcode project with xcodegen
- [x] Phase 1: Foundation (models, enums, extensions, preview data)
- [x] Phase 2: Navigation shell (tabs + stub views)
- [x] Phase 3: Core reusable components
- [x] Phase 4: Inbox feature
- [x] Phase 5: Today feature
- [x] Phase 6: Add Task sheet + smart parser
- [x] Phase 7: Upcoming feature
- [x] Phase 8: Browse feature
- [x] Phase 9: Task Detail + Search
- [x] Phase 10: Recurrence engine
- [x] Phase 11: Build verification

---

## Active Feature: Offline-First Auth + Sync Engine + MCP Overhaul

Branch: `feature/offline-first-auth-sync`

### Phase 1 — SQL Schema Migration

- [ ] Write migration SQL: add `user_id uuid` to tasks, projects, labels, task_labels, subtasks
- [ ] Write migration SQL: update RLS policies to filter by `auth.uid()`
- [ ] Apply migration to Supabase via REST API (curl)
- [ ] Add `updated_at` trigger to subtasks table (already on tasks/projects/labels)

### Phase 2 — Swift Model + Sync Engine

- [ ] Add `SyncStatus` enum (.pending, .synced, .failed) to Core/Models/
- [ ] Add `syncStatus: SyncStatus` + `updatedAt: Date` to GawinTask
- [ ] Add `syncStatus: SyncStatus` + `updatedAt: Date` to Project
- [ ] Add `syncStatus: SyncStatus` + `updatedAt: Date` to TaskLabel
- [ ] Add `syncStatus: SyncStatus` + `updatedAt: Date` to Subtask
- [ ] Create `NetworkMonitor.swift` — NWPathMonitor service (@Observable, singleton)
- [ ] Update `SupabaseSyncService`: mark records .pending on local write, .synced on success, .failed on error
- [ ] Update `SupabaseSyncService`: add user_id to all push payloads
- [ ] Update `SupabaseSyncService`: filter pulls by user_id
- [ ] Update `SupabaseSyncService`: conflict resolution — skip remote record if local updatedAt is newer
- [ ] Update `GawinApp.swift`: observe NetworkMonitor, trigger sync on connectivity restore
- [ ] Update `TaskCompletionService`: mark tasks .pending before pushAll

### Phase 3 — Supabase Auth (URLSession, no SDK)

- [ ] Create `KeychainService.swift` — read/write/delete JWT + refresh token via Security framework
- [ ] Create `SupabaseAuthService.swift` — signIn, signUp, signOut, refreshToken via URLSession
- [ ] Create `AuthStateManager.swift` — @Observable, holds currentUser, isAuthenticated, userId
- [ ] Create `LoginView.swift` — email/password login screen (dark-mint theme, tab-safe)
- [ ] Create `SignupView.swift` — email/password signup with confirmation (or tab in LoginView)
- [ ] Update `GawinApp.swift` — gate navigation on AuthStateManager.isAuthenticated
- [ ] On first login: mark all local tasks .pending, trigger full pushAll (initial sync to Supabase)

### Phase 4 — MCP User-ID Gating + New Tools

- [ ] Add `GAWIN_USER_ID` env var support to gawin-mcp (read from process.env)
- [ ] Update `list_tasks`: add `.eq("user_id", userId)` filter
- [ ] Update `add_task`: include `user_id` in insert payload
- [ ] Update `complete_task`: add user_id guard (`.eq("user_id", userId)`)
- [ ] Update `uncomplete_task`: add user_id guard
- [ ] Update `delete_task`: add user_id guard
- [ ] Update `update_task`: add user_id guard + project lookup scoped to user_id
- [ ] Update `list_projects`: filter by user_id
- [ ] Update `list_labels`: filter by user_id
- [ ] Update `get_summary`: all counts filtered by user_id
- [ ] Add `add_project` tool (name, colorHex, icon, isFavorite)
- [ ] Add `add_label` tool (name, colorHex)
- [ ] Add `list_subtasks` tool (taskId required)
- [ ] Add `update_subtask` tool (id, title?, isCompleted?)
- [ ] Deploy updated MCP to Railway (`railway up`)

### Phase 5 — UI Polish

- [ ] Add named color assets to Assets.xcassets: GawinDark (#1C2E2B), GawinPrimary (#3D6B5E), GawinSecondary (#7BA898), GawinMint (#C5DED5)
- [ ] Task row: slide-in animation on insert (.transition(.move(edge: .top).combined(with: .opacity)))
- [ ] Task row: checkmark animation on complete (scale + opacity)
- [ ] FloatingAddButton: spring bounce on tap
- [ ] Empty state views: add illustration/icon + copy for Inbox, Today, Upcoming
- [ ] Haptic refinements: distinct patterns for complete vs delete vs add
- [ ] ProfileView: add account section (email, sign out button) when authenticated

### Phase 6 — Info.plist + Metadata Audit

- [ ] Review NSPrivacyUsageDescription keys in Info.plist (camera, location, notifications)
- [ ] Review CFBundleDisplayName, CFBundleVersion, CFBundleShortVersionString
- [ ] Add NSUserActivityTypes if needed for Handoff/Spotlight
- [ ] Document skipped App Store steps (signing, provisioning, TestFlight, submission)

---

## Skipped (Apple Developer Account Required)

- App Store submission + TestFlight upload
- Signing & provisioning profiles
- App Group entitlement registration (required for widget ↔ app SwiftData sharing)
- Push notification certificates (APNs)
- `/sk:release --ios` final submission step
