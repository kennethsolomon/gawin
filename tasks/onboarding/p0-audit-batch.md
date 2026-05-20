# Task: P0 fixes from audit-improvements.md
Date: 2026-05-20
Branch: not yet created (target: fix/p0-audit-batch)
Flow: debug
Mode: autopilot
Agents: solo

## Codebase State
- Recent commits:
  - ea9d64b chore: retro for ux-quick-wins bundle (2026-05-20)
  - ec8ade5 fix(review): qualify Label as SwiftUI.Label in SearchView
  - 0d8b1ff Merge feat/ux-quick-wins: UX quick wins bundle (7 improvements)
- Modified files: tasks/progress.md, tasks/audit-improvements.md (untracked)

## Detected Context
- Stack: Swift 5.9+/SwiftUI/SwiftData + Node/TS MCP server on Railway
- Scope: backend (iOS sync services + MCP HTTP)
- Missing context flagged: none — every fix has explicit file:line anchors

## Scope (5 items, all from tasks/audit-improvements.md)
1. MCP shared-secret auth — `gawin-mcp/src/http.ts` + iOS client header
2. `pushTombstones` nil-guard — `Gawin/Core/Services/SupabaseSyncService.swift:781–827`
3. `deleteRemoteTask` `try?`→`try` — `SupabaseSyncService.swift:863–867`
4. UI soft-delete conversion:
   - `Gawin/Features/TaskDetail/TaskDetailView.swift:283, 365, 417` (Subtask, Reminder, Attachment)
   - `Gawin/Features/Browse/BrowseView.swift:148, 173` (TaskLabel, Filter)
5. `SearchView.swift:6` — add `deletedAt == nil` to @Query

## Out of Scope
- Performance findings (P1) — separate batch
- UX/accessibility (P1+P2) — separate batch
- Railway env var configuration (user does this)
- Pushing to remote (requires explicit confirmation)

## Entry Point
Routed to: /sk:autopilot
