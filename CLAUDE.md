# Gawin - iOS Task Manager

## Stack
- **Language**: Swift 5.9+, SwiftUI
- **Persistence**: SwiftData (local) + Supabase (cloud sync)
- **Architecture**: Feature-based MVVM with `@Observable`
- **Target**: iOS 18.0+ (iPhone 14 Pro Max primary, iPad adaptable)
- **Concurrency**: `async/await`, `@MainActor`
- **Build**: Xcode via `xcodegen` (`project.yml`)
- **MCP**: Node.js + TypeScript on Railway

## Project Structure
`Gawin/` (80 Swift files): `Core/{Models,Services,Extensions,Components}`, `Features/{Inbox,Today,Upcoming,Browse,AddTask,TaskDetail,Search,Profile}`, `Navigation/`
`GawinWidget/`: Today + Upcoming widgets
`gawin-mcp/src/`: MCP server (`server.ts`, `http.ts`, `index.ts`)

## Cloud Infrastructure
- **Supabase** (required): `https://hejumcjrxmoovscpnhge.supabase.co` — PostgreSQL cloud database. All persisted state lives here; the iOS app talks to it via PostgREST.
- **MCP server** (optional, currently undeployed): `gawin-mcp/` is a Node/TS server that provides a `/sync/check` "are-there-changes-since-X" endpoint and exposes 9 Claude Co-work tools. When deployed it speeds up the periodic-poll path. When NOT deployed, the iOS app degrades gracefully — periodic polling becomes a no-op (foreground/event-driven sync still works) and the sync cursor falls back to client `.now`. To deploy, set `GAWIN_MCP_SECRET` on both server and `Gawin/Secrets.xcconfig` (the server is fail-closed without it).
- **Claude Co-work tools** (gated on MCP deployment): list_tasks, add_task, complete_task, uncomplete_task, delete_task, update_task, list_projects, list_labels, get_summary
- **Credentials**: `Gawin/Secrets.xcconfig` (gitignored) via Info.plist
- **Sync triggers**: App launch, foreground return, task create/complete/delete. Periodic 15s polling is wired but is a no-op when `GAWIN_MCP_SECRET` is empty.

## Conventions

### Naming
- `GawinTask` (not `Task` — Swift concurrency collision)
- `TaskLabel` (not `Label` — SwiftUI collision)
- `SwiftUI.Label(...)` when using Label view to avoid ambiguity with TaskLabel

### Architecture
- ViewModels: `@Observable @MainActor` (not `ObservableObject`)
- ViewModels receive `ModelContext` via initializer injection
- Views create ViewModel in `.task {}` modifier via `@State`
- Use `#Predicate` for queries, `FetchDescriptor` for fetching
- Use `Color.accentColor` (not `.accentColor`) in `.foregroundStyle()`

### SwiftData
- Colors as hex strings (`colorHex: String`), convert via `Color(hex:)`
- Filter criteria as JSON string → deserialize to build predicates
- Cascade delete for owned children, nullify for associations
- `[Int]` arrays as JSON blobs (can't be used in `#Predicate`)
- Computed properties (e.g. `isOverdue`) can't be used in `#Predicate` — inline the logic
- `supabaseId: String?` on GawinTask, Project, TaskLabel, Subtask

### Sync Safety — Mandatory Checks

Every new view or sync method must satisfy all three:

1. **`@Query` must filter soft-deletes** — Always include `&& $0.deletedAt == nil` in predicates on synced entities (GawinTask, Project, TaskLabel, Subtask, Reminder, RecurringRule). Omitting it causes soft-deleted records to reappear in views until the tombstone is pushed.

2. **UI deletes must use soft-delete** — Never call `modelContext.delete()` on synced entities from swipe actions or buttons. Use `entity.deletedAt = .now; entity.syncStatus = .pending; try? modelContext.save()` so the deletion is queued for sync.

3. **"Remote call then local delete" must use `try`, not `try?`** — In `pushTombstones` and any similar pattern, use `try await remoteCall()` so that a network failure throws and the local hard-delete is skipped. `try?` silently discards the error and destroys the record locally without it ever reaching Supabase.

### MCP Server Conventions
- Per-entity counts (tasks per project, etc.) must use a single batch fetch + in-memory `Record<id, count>` dictionary — never a per-item query loop (N+1)
- Percent-encode dynamic values before injecting into PostgREST URL filter strings: `.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)`

### UI
- Tab-based: Inbox, Today, Upcoming, Browse
- Floating + button bottom-right; bottom sheet (`.medium`/`.large`) for task creation
- Break complex SwiftUI bodies into private `@ViewBuilder` methods to avoid type-checker timeouts

## Code Navigation
- Prefer LSP over Grep (go-to-definition, find-references, hover, diagnostics)
- Use `rg` only when LSP is unavailable or for arbitrary text/pattern matching

## Workflow — Follow This Order

**Flow:** Explore → Design → Plan → Branch → Write Tests + Implement → Commit → Gates → Finalize

| # | Step | Command | Type |
|---|------|---------|------|
| 1 | Explore | `/sk:brainstorm` | required |
| 2 | Design | `/sk:frontend-design` or `/sk:api-design` | optional (auto-skip) |
| 3 | Plan | `/sk:write-plan` | required |
| 4 | Branch | `/sk:branch` | required |
| 5 | Write Tests + Implement | `/sk:write-tests` then `/sk:execute-plan` | required |
| 5.5 | Scope Check | `/sk:scope-check` | required |
| 6 | Commit | `/sk:smart-commit` | required |
| 7 | Gates | `/sk:gates` | required (hard gate) |
| 8 | Finalize | `/sk:finish-feature` | required |
| 8.5 | Learn | `/sk:learn` | required |
| 8.6 | Retro | `/sk:retro` | required |

### Workflow Rules

1. **Auto-advance by default.** Pause only at: plan approval (step 3), PR push (step 8), release confirmation.

2. **Conditional summary.** Output step summary only when `skipped`, `partial`, or required fixes. Clean passes move on silently.

3. **Auto-skip detection.** After plan (step 3), scan `tasks/todo.md`:
   - **Design**: skip if NO frontend keywords (component, view, page, CSS, template, vue, react, svelte, UI, form, modal, button) AND NO API keywords
   - **Migrate**: skip if NO database keywords (migration, schema, table, column, model, database, foreign key, index, seed)
   - **Performance**: skip if NO frontend AND NO database keywords
   - **Release**: NEVER auto-skipped — always ask

4. **Gates are a hard gate.** Step 7 BLOCKS all forward progress. Auto-fix and re-run internally — never ask user to re-run.

5. **Squash gate commits.** One commit per gate pass: `fix(<gate>): resolve <gate> issues`.

6. **Never write code during steps 1–3.** Explore/design/plan only — no file edits except `tasks/`.

7. **Requirements change?** Stop and run `/sk:change` immediately.

### Fix & Retest Protocol

When a gate requires a fix:
- **Format/style/config** → squash into gate commit, re-run. No test update needed.
- **Logic change** → update/add failing tests → `/sk:test` at 100% → commit (tests + fix) → re-run gate from scratch.
- **Exception**: Lint formatter auto-fixes bypass protocol.

### Alternative Flows

| Flow | Steps |
|------|-------|
| Bug Fix | `/sk:debug` → branch → `/sk:write-tests` → fix → `/sk:smart-commit` → `/sk:gates` → `/sk:finish-feature` |
| Hotfix | `/sk:debug` → branch → fix → `/sk:smart-commit` → `/sk:gates` → `/sk:finish-feature` |
| Requirement change | `/sk:change` → Tier 1: re-enter step 5 / Tier 2: re-enter step 3 / Tier 3: re-enter step 1 |
| Quick | `/sk:start` (auto-classify) or `/sk:fast-track` (skip planning) |

## Build Commands

```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project Gawin.xcodeproj -scheme Gawin clean
xcodegen generate
```

## Key Files

- `Gawin/Core/Models/GawinTask.swift` — Central entity, all relationships radiate from here
- `Gawin/Core/Services/TaskInputParser.swift` — Smart parsing (`#project`, `@label`, `!!priority`, NLP dates)
- `Gawin/Core/Services/RecurrenceEngine.swift` — Recurring task calculator
- `Gawin/Core/Services/SupabaseSyncService.swift` — Supabase REST sync (push/pull)
- `Gawin/Core/Services/TaskCompletionService.swift` — Complete/uncomplete/delete + sync
- `Gawin/Features/AddTask/AddTaskSheet.swift` — Primary task creation UI with autocomplete
- `Gawin/GawinApp.swift` — App entry, ModelContainer + sync triggers
- `project.yml` — xcodegen spec
- `gawin-mcp/src/server.ts` — MCP tool registrations (9 tools)

## Data Models

| Model | Purpose |
|-------|---------|
| `GawinTask` | Core task — title, dueDate, priority, completion, supabaseId |
| `Project` | Task grouping — name, color, icon, favorite, supabaseId |
| `TaskLabel` | Tags — name, color, many-to-many with tasks, supabaseId |
| `Subtask` | Checklist items — title, isCompleted, supabaseId |
| `TaskTemplate` | Reusable templates — name, title, priority, project |
| `Filter` | Smart filters — criteria as JSON |
| `Reminder` | Scheduled reminders — date, type |
| `RecurringRule` | Recurrence — frequency, daysOfWeek, interval |
| `Attachment` | File/image/link |
| `Location` | Named coordinates |

Enums: `Priority` (none/low/medium/high/urgent), `RecurrenceFrequency` (daily/weekly/monthly/yearly), `AttachmentType` (image/file/link), `ReminderType` (atTime/beforeDue/location)

## Sub-Agent Patterns

- **Exploration**: launch 3 parallel Explore agents (models, views/components, services) before implementing
- **Quality checks**: run formatters sequentially first, then analyzers in parallel (xcodebuild + SwiftData review)
- **Risky refactors**: use `isolation: "worktree"` for an isolated copy

## Cross-Platform Tracking

Log to `tasks/cross-platform.md` any change affecting both iOS and MCP: Supabase schema changes, API contract changes, shared business logic.

## Project Memory

Read at task start: `tasks/findings.md`, `tasks/lessons.md`, `tasks/todo.md`
Write continuously: `tasks/progress.md`, `tasks/findings.md`
**Never overwrite**: `tasks/lessons.md`, `tasks/security-findings.md`

| File | Purpose |
|------|---------|
| `tasks/todo.md` | Plan checkboxes + workflow progress |
| `tasks/findings.md` | Discoveries + decisions |
| `tasks/progress.md` | Chronological work log |
| `tasks/lessons.md` | Permanent corrections (append-only) |
| `tasks/security-findings.md` | Security audit results (append-only) |
| `tasks/cross-platform.md` | iOS ↔ MCP schema/contract changes |

## Testing — TDD, 100% Coverage Required

1. `/sk:write-tests` — write failing tests based on the plan (RED)
2. `/sk:execute-plan` — implement to make tests pass (GREEN)
3. `/sk:test` — verify 100% coverage on new code (runs inside `/sk:gates`)

## Lessons Capture

`tasks/lessons.md` is append-only. Triggers:
- **Explicit**: "lesson:" / "remember:" / "don't do this again:" → append immediately
- **Implicit**: correction language detected → ask first, then append on confirmation

## 3-Strike Protocol

Log every failure (error + attempt # + resolution). Same approach fails twice → change approach. After 3 failures → stop and ask the user.

## Commands

| Command | Purpose |
|---------|---------|
| `/sk:start` | Smart entry point — classifies task, routes to workflow |
| `/sk:context` | Load context files + session brief |
| `/sk:brainstorm` | Explore requirements and design before implementation |
| `/sk:api-design` | Design API contracts before implementation |
| `/sk:write-plan` | Decision-complete plan into todo.md |
| `/sk:execute-plan` | Execute todo.md checkboxes in batches |
| `/sk:write-tests` | TDD: write failing tests first |
| `/sk:test` | Auto-detect and run all test suites |
| `/sk:lint` | Auto-detect and run all linters |
| `/sk:debug` | Structured bug investigation |
| `/sk:review` | 7-dimension self-review |
| `/sk:scope-check` | Detect scope creep vs plan |
| `/sk:gates` | All quality gates in parallel batches |
| `/sk:finish-feature` | Changelog + PR creation |
| `/sk:fast-track` | Abbreviated workflow for small changes |
| `/sk:autopilot` | Hands-free workflow — all steps, auto-advance |
| `/sk:team` | Parallel domain agents (BE + FE + QA) |
| `/sk:learn` | Extract reusable patterns from session |
| `/sk:retro` | Post-ship retrospective |
| `/sk:save-session` | Save session state for continuity |
| `/sk:resume-session` | Resume previously saved session |
| `/sk:safety-guard` | Protect against destructive operations |
| `/sk:health` | Harness self-audit scorecard |
| `/sk:context-budget` | Audit context window token consumption |
| `/sk:setup-optimizer` | Diagnose + update workflow + enrich CLAUDE.md |
| `/sk:skill-creator` | Create or modify skills |
| `/sk:status` | Show workflow + task status |
| `/sk:change` | Handle mid-workflow requirement changes |
| `/sk:update-task` | Mark task done + log completion |
| `/sk:perf` | Performance audit |
| `/sk:schema-migrate` | Multi-ORM schema change analysis |
