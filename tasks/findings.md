# Findings

## Stack Detection (2026-03-24)
- **Language**: Swift 5.9+
- **UI**: SwiftUI
- **Persistence**: SwiftData
- **Architecture**: Feature-based MVVM with @Observable
- **Target**: iOS 17.0+, iPhone 14 Pro Max primary
- **Project type**: Greenfield iOS app (task manager inspired by Todoist)

## Bug: App crash on launch (device) — 2026-03-25

**Symptom:** App immediately closes when tapped on physical device after update.

**Root cause 1:** SwiftData schema migration crash — `syncStatusRaw: String` and `updatedAt: Date` (non-optional) were added to GawinTask, Project, TaskLabel, Subtask without a VersionedSchema migration plan. Existing SQLite rows got NULL for these columns. `seedDataIfNeeded()` triggered a fetch that crashed trying to assign NULL → String.

**Root cause 2:** Missing Gawin scheme — xcodegen was not producing shared `.xcscheme` files (no `schemes:` block in `project.yml`). Only the widget extension scheme was visible in Xcode.

**Fix 1:** Made `syncStatusRaw: String?` and `updatedAt: Date?` in all 4 models. Computed `syncStatus` getter updated to use `flatMap` for nil-safe init. This allows SwiftData's inferred migration to add NULL columns without crashing.

**Fix 2:** Added explicit `schemes:` block to `project.yml` → `xcodegen generate` now produces shared `xcshareddata/xcschemes/Gawin.xcscheme`.

**Status:** RESOLVED — BUILD SUCCEEDED
