# TODO — Productivity Insights (5th Tab)

## Goal
Add a dedicated Insights tab (5th tab) with productivity stats computed from existing SwiftData:
daily streak, weekly completions delta, completion rate, by-project breakdown, and busiest day of week.
No new SwiftData models — all metrics derived from existing `GawinTask` fields.

---

### Milestone 1: Foundation

#### Wave 1 (parallel)
- [x] Add `GawinTests` unit test target to `project.yml` and regenerate with `xcodegen generate`
- [x] Add date bucketing helpers to `Gawin/Core/Extensions/Date+Extensions.swift`: `startOfWeek`, `startOfLastWeek`, `endOfLastWeek`
- [x] Add `.insights` case to `AppTab` enum with `systemImage: "chart.bar.fill"` and label "Insights"

#### Wave 2 (depends on Wave 1)
- [x] Create `Gawin/Core/Services/InsightsEngine.swift` — pure struct with 5 static methods: `currentStreak(_:)`, `completionsThisWeek(_:)`, `completionsLastWeek(_:)`, `completionRateThisWeek(_:)`, `byProject(_:)`, `busiestDayOfWeek(_:)`
- [x] Write `GawinTests/InsightsEngineTests.swift` — unit tests for all 6 methods with mock GawinTask arrays

---

### Milestone 2: UI

#### Wave 3 (depends on Wave 2)
- [x] Create `Gawin/Features/Insights/InsightsView.swift` — `@Query` all non-deleted tasks, pass to InsightsEngine, render stat cards + project list
- [x] Add `InsightsView` as 5th tab in `Gawin/Navigation/TabRootView.swift`

#### Wave 4 (depends on Wave 3)
- [x] Add empty state to `InsightsView` when 0 completions exist (EmptyStateView with `chart.bar`, "No data yet", "Complete tasks to see your stats")
- [x] Add `.accessibilityLabel` to all stat cards (streak, weekly delta, completion rate, busiest day)

---

## Verification
```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```
Expected: BUILD SUCCEEDED. 5 tabs visible. Insights tab renders cards with computed stats.

## Acceptance Criteria
- [x] 5th "Insights" tab appears with chart.bar.fill icon
- [x] Streak card shows correct consecutive-day count based on completedAt
- [x] Weekly card shows this week count + delta vs last week (e.g. "+3 from last week")
- [x] Completion rate card shows percentage (completed ÷ (completed + incomplete due this week))
- [x] Project list shows completion % and counts per project, sorted by completed desc
- [x] Busiest day card shows correct weekday name
- [x] Empty state shown when 0 completions exist
- [x] All stat cards have accessibility labels

## Risks
- `#Predicate` with optional `Date?` comparisons can be fragile — use in-memory filter after `@Query` ✓ resolved
- No test target exists yet — must be added to `project.yml` in Wave 1 ✓ resolved

---

## Completed Sprints (archived)
- Current Sprint (Phases 1–11): BUILD SUCCEEDED
- Offline-First Auth + Sync Engine + MCP Overhaul (Phases 1–6): DONE
- Feature Expansion (Phases A–D): DONE
