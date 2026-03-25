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

- [x] Write migration SQL: add `user_id uuid` to tasks, projects, labels, task_labels, subtasks
- [x] Write migration SQL: update RLS policies to filter by `auth.uid()`
- [x] Apply migration to Supabase via REST API (curl)
- [x] Add `updated_at` trigger to subtasks table (already on tasks/projects/labels)

### Phase 2 — Swift Model + Sync Engine

- [x] Add `SyncStatus` enum (.pending, .synced, .failed) to Core/Models/
- [x] Add `syncStatus: SyncStatus` + `updatedAt: Date` to GawinTask
- [x] Add `syncStatus: SyncStatus` + `updatedAt: Date` to Project
- [x] Add `syncStatus: SyncStatus` + `updatedAt: Date` to TaskLabel
- [x] Add `syncStatus: SyncStatus` + `updatedAt: Date` to Subtask
- [x] Create `NetworkMonitor.swift` — NWPathMonitor service (@Observable, singleton)
- [x] Update `SupabaseSyncService`: mark records .pending on local write, .synced on success, .failed on error
- [x] Update `SupabaseSyncService`: add user_id to all push payloads
- [x] Update `SupabaseSyncService`: filter pulls by user_id
- [x] Update `SupabaseSyncService`: conflict resolution — skip remote record if local updatedAt is newer
- [x] Update `GawinApp.swift`: observe NetworkMonitor, trigger sync on connectivity restore
- [x] Update `TaskCompletionService`: mark tasks .pending before pushAll

### Phase 3 — Supabase Auth (URLSession, no SDK)

- [x] Create `KeychainService.swift` — read/write/delete JWT + refresh token via Security framework
- [x] Create `SupabaseAuthService.swift` — signIn, signUp, signOut, refreshToken via URLSession
- [x] Create `AuthStateManager.swift` — @Observable, holds currentUser, isAuthenticated, userId
- [x] Create `LoginView.swift` — email/password login screen (dark-mint theme, tab-safe)
- [x] Create `SignupView.swift` — email/password signup with confirmation (or tab in LoginView)
- [x] Update `GawinApp.swift` — gate navigation on AuthStateManager.isAuthenticated
- [x] On first login: mark all local tasks .pending, trigger full pushAll (initial sync to Supabase)

### Phase 4 — MCP User-ID Gating + New Tools

- [x] Add `GAWIN_USER_ID` env var support to gawin-mcp (read from process.env)
- [x] Update `list_tasks`: add `.eq("user_id", userId)` filter
- [x] Update `add_task`: include `user_id` in insert payload
- [x] Update `complete_task`: add user_id guard (`.eq("user_id", userId)`)
- [x] Update `uncomplete_task`: add user_id guard
- [x] Update `delete_task`: add user_id guard
- [x] Update `update_task`: add user_id guard + project lookup scoped to user_id
- [x] Update `list_projects`: filter by user_id
- [x] Update `list_labels`: filter by user_id
- [x] Update `get_summary`: all counts filtered by user_id
- [x] Add `add_project` tool (name, colorHex, icon, isFavorite)
- [x] Add `add_label` tool (name, colorHex)
- [x] Add `list_subtasks` tool (taskId required)
- [x] Add `update_subtask` tool (id, title?, isCompleted?)
- [x] Deploy updated MCP to Railway (`railway up`)

### Phase 5 — UI Polish

- [x] Add named color assets to Assets.xcassets: GawinDark (#1C2E2B), GawinPrimary (#3D6B5E), GawinSecondary (#7BA898), GawinMint (#C5DED5)
- [x] Task row: slide-in animation on insert (.transition(.move(edge: .top).combined(with: .opacity)))
- [x] Task row: checkmark animation on complete (scale + opacity)
- [x] FloatingAddButton: spring bounce on tap
- [x] Empty state views: add illustration/icon + copy for Inbox, Today, Upcoming
- [x] Haptic refinements: distinct patterns for complete vs delete vs add
- [x] ProfileView: add account section (email, sign out button) when authenticated

### Phase 6 — Info.plist + Metadata Audit

- [x] Review NSPrivacyUsageDescription keys in Info.plist (not needed — no camera/location/photos access)
- [x] Review CFBundleDisplayName, CFBundleVersion, CFBundleShortVersionString
- [x] Add NSUserActivityTypes if needed for Handoff/Spotlight (not needed currently)
- [x] Document skipped App Store steps (signing, provisioning, TestFlight, submission)

---

## Feature Expansion

### Phase A — High Value

- [x] A1: Fix notification taskId (use persistentModelID instead of title)
- [x] A2: Task comments/notes — new Comment model + section in TaskDetailView
- [x] A3: Drag to reschedule — long-press task in Upcoming to change due date
- [x] A4: Bulk actions — multi-select mode with complete/move/delete toolbar

### Phase B — Medium Effort

- [x] B1: Kanban board view — To Do / In Progress / Done columns with drag
- [x] B2: Focus mode — Pomodoro timer for a single task
- [x] B3: Natural language input improvements — "in 3 days", "end of month", "every other week"
- [x] B4: Widget data sharing — App Group scaffold (needs Apple Developer Account)

### Phase C — Bigger Features

- [x] C1: Smart filters — saved custom queries with UI builder
- [x] C2: File attachments UI — photo picker + file import + preview

### Phase D — Documentation

- [x] D1: Document all features in docs/features.md + README.md

---

## Skipped (Apple Developer Account Required)

- App Store submission + TestFlight upload
- Signing & provisioning profiles
- App Group entitlement registration (required for widget ↔ app SwiftData sharing)
- Push notification certificates (APNs)
- `/sk:release --ios` final submission step
