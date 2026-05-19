# Task: Triple-tap back of phone → Quick Add Task
Date: 2026-05-19
Branch: main (not yet created)
Flow: feature
Mode: autopilot
Agents: solo

## Codebase State
- Recent commits:
  - eb61a66 chore: update session progress log
  - 94dd4b9 fix(signing): rebrand bundle IDs to com.kennethsolomon.gawin namespace
  - fc6731d feat(recurrence): full CRUD in task detail + subtask carry-forward
- Modified files: Gawin.xcodeproj/project.pbxproj, tasks/progress.md, tasks/todo.md

## Detected Context
- Stack: Swift 5.9+, SwiftUI, SwiftData, iOS 18+ (App Intents framework)
- Scope: frontend (iOS) — App Intents + Profile settings UI
- Missing context flagged: none (clarified via AskUserQuestion)

## Constraints / Decisions
- iOS Back Tap is a system Accessibility feature — apps cannot register for it directly.
- Deliverable is an `AppIntent` + `AppShortcutsProvider`; user wires Back Tap → Shortcut manually.
- Ship BOTH intent variants: "Quick Add Task" (opens sheet, default) + "Add Task from Text" (silent, parameterized).
- Add preference toggle + setup instructions in Profile under new "Siri & Back Tap" section.

## Entry Point
Routed to: /sk:autopilot
