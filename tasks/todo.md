# TODO — UX Quick Wins Bundle

## Goal

Ship 7 small high-impact UX improvements identified by the audit. Frontend-only, no schema changes, no sync changes.

## Tasks

- [x] **1. Increase AddTaskSheet pill hit-targets** — `Features/AddTask/AddTaskSheet.swift`
  - `quickDatePill` (line 251): padding `.horizontal, 10 → 14`, `.vertical, 6 → 9`
  - `actionPillLabel` (line 334): padding `.horizontal, 10 → 14`, `.vertical, 6 → 9`
  - Bump font from `.subheadline` to `.footnote` weight `.medium` to compensate for visual weight increase

- [x] **2. "Mark All Done" overdue button polish** — `Features/Today/TodayView.swift:195-205`
  - Wrap button label in pill: `.font(.caption.weight(.semibold))`, `.foregroundStyle(.red)`, `.padding(.horizontal, 8).padding(.vertical, 4)`, `.background(Color.red.opacity(0.12), in: Capsule())`
  - Add `.buttonStyle(.plain)` so background renders

- [x] **3. Context-aware FAB defaults** — `Navigation/TabRootView.swift` + `Features/AddTask/AddTaskSheet.swift`
  - AddTaskSheet gains optional init params: `initialDate: Date?`, `initialProject: Project?`
  - State `selectedDate`/`selectedProject` seed from those
  - TabRootView computes defaults from `selectedTab`:
    - `.today` → `initialDate = Date.now.startOfDay`
    - `.upcoming` → `initialDate = Date.now.startOfDay` (or none, undecided — pick `nil` to avoid surprise)
    - else → both nil
  - Pass into AddTaskSheet at presentation
  - Project context (e.g. inside ProjectDetailView) is out of scope for this round — FAB lives at root only

- [x] **4. Search empty-state hint** — `Features/Search/SearchView.swift:20-50`
  - When `searchText.isEmpty`: show `ContentUnavailableView` with magnifyingglass icon + "Search tasks" + "Find tasks by title or description"
  - When typed + no results: keep existing `ContentUnavailableView.search(text:)`
  - When typed + has results: show list

- [x] **5. Priority picker → visual grid** — `Features/TaskDetail/TaskDetailView.swift:188-196`
  - Replace `Picker` with row: `SwiftUI.Label("Priority", systemImage: "flag")` + Spacer + HStack of 5 buttons
  - Each button shows `Image(systemName: p.iconName)` tinted with `p.color` (gray for `.none`)
  - Selected priority gets filled background `p.color.opacity(0.18)` in Circle, others plain
  - Tap toggles selection (or sets if different); accessibilityLabel = "Priority \(p.label)"
  - Frame 32×32 hit target per button

- [x] **6. Standardize Select/Done label across task lists** — `Features/Upcoming/UpcomingView.swift:195`
  - Inbox + Today already use "Select"/"Done". Change Upcoming from `"Edit"`/`"Done"` → `"Select"`/`"Done"` since it enters multi-select mode (not editing/reordering)
  - Browse stays `"Edit"`/`"Done"` (it reorders projects — that's true editing)

- [x] **7. Empty-state CTA buttons** — `Core/Components/EmptyStateView.swift` + 3 callers
  - EmptyStateView gains optional `actionTitle: String?` + `action: (() -> Void)?`
  - When both provided, render `Button(actionTitle) { action() }.buttonStyle(.borderedProminent).controlSize(.regular)` under the description
  - Callers (Inbox, Today, Upcoming) pass "Add task" + closure that fires `NotificationCenter.default.post(name: .showAddTask, object: nil)`

## Verification

- [ ] `xcodegen generate` (no project.yml change but safe)
- [ ] `xcodebuild ... build` for iPhone 17 Pro Max — must compile clean
- [ ] Self-verify in simulator: open each surface, confirm hit targets feel right, priority grid works, empty-state CTAs fire AddTaskSheet
- [ ] Confirm context-aware FAB: tap FAB from Today tab → due date pre-set; tap from Inbox → no pre-set

## Out of scope

- Project-context FAB (deferred — FAB is at TabRoot, not inside ProjectDetailView)
- Animating week calendar scroll target (in audit but cut for now)
- Section collapse/expand (medium-effort, separate bundle)
