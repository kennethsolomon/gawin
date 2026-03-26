# TODO — Productivity Insights (5th Tab)

## Goal
Add a dedicated Insights tab (5th tab) with productivity stats computed from existing SwiftData:
daily streak, weekly completions delta, completion rate, by-project breakdown, and busiest day of week.
No new SwiftData models — all metrics derived from existing `GawinTask` fields.

---

### Milestone 1: Foundation

#### Wave 1 (parallel)
- [ ] Add `GawinTests` unit test target to `project.yml` and regenerate with `xcodegen generate`
- [ ] Add date bucketing helpers to `Gawin/Core/Extensions/Date+Extensions.swift`: `startOfWeek`, `startOfLastWeek`, `endOfLastWeek`
- [ ] Add `.insights` case to `AppTab` enum with `systemImage: "chart.bar.fill"` and label "Insights"

#### Wave 2 (depends on Wave 1)
- [ ] Create `Gawin/Core/Services/InsightsEngine.swift` — pure struct with 5 static methods: `currentStreak(_:)`, `completionsThisWeek(_:)`, `completionsLastWeek(_:)`, `completionRateThisWeek(_:)`, `byProject(_:)`, `busiestDayOfWeek(_:)`
- [ ] Write `GawinTests/InsightsEngineTests.swift` — unit tests for all 6 methods with mock GawinTask arrays

---

### Milestone 2: UI

#### Wave 3 (depends on Wave 2)
- [ ] Create `Gawin/Features/Insights/InsightsView.swift` — `@Query` all non-deleted tasks, pass to InsightsEngine, render stat cards + project list
- [ ] Add `InsightsView` as 5th tab in `Gawin/Navigation/TabRootView.swift`

#### Wave 4 (depends on Wave 3)
- [ ] Add empty state to `InsightsView` when 0 completions exist (EmptyStateView with `chart.bar`, "No data yet", "Complete tasks to see your stats")
- [ ] Add `.accessibilityLabel` to all stat cards (streak, weekly delta, completion rate, busiest day)

---

## Verification
```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```
Expected: BUILD SUCCEEDED. 5 tabs visible. Insights tab renders cards with computed stats.

## Acceptance Criteria
- [ ] 5th "Insights" tab appears with chart.bar.fill icon
- [ ] Streak card shows correct consecutive-day count based on completedAt
- [ ] Weekly card shows this week count + delta vs last week (e.g. "+3 from last week")
- [ ] Completion rate card shows percentage (completed ÷ (completed + incomplete due this week))
- [ ] Project list shows completion % and counts per project, sorted by completed desc
- [ ] Busiest day card shows correct weekday name
- [ ] Empty state shown when 0 completions exist
- [ ] All stat cards have accessibility labels

## Risks
- `#Predicate` with optional `Date?` comparisons can be fragile — use in-memory filter after `@Query`
- No test target exists yet — must be added to `project.yml` in Wave 1 before tests compile

---

## Completed Sprints (archived)
- Current Sprint (Phases 1–11): BUILD SUCCEEDED
- Offline-First Auth + Sync Engine + MCP Overhaul (Phases 1–6): DONE
- Feature Expansion (Phases A–D): DONE
