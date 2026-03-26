<p align="center">
  <img src="Gawin/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" alt="Gawin" width="120" style="border-radius: 22%">
</p>

<h1 align="center">Gawin</h1>

<p align="center">A native iOS task manager built with SwiftUI and SwiftData.<br>Smart natural-language input, Kanban board, Pomodoro focus mode, cloud sync via Supabase,<br>and AI integration through Claude Co-work (MCP).</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5.9+-F05138?style=flat&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/iOS-18.0+-000000?style=flat&logo=apple&logoColor=white" alt="iOS">
  <img src="https://img.shields.io/badge/SwiftUI-blue?style=flat" alt="SwiftUI">
  <img src="https://img.shields.io/badge/SwiftData-purple?style=flat" alt="SwiftData">
  <img src="https://img.shields.io/badge/Supabase-3ECF8E?style=flat&logo=supabase&logoColor=white" alt="Supabase">
</p>

---

## Features

See [docs/features.md](docs/features.md) for the detailed user guide.

### Task Management
- **Smart input** — type `#project @label !!3 tomorrow every monday` and everything parses automatically
- **Recurring tasks** — daily, weekly, monthly, yearly, specific days, "every other week"
- **Subtasks** — checklist items with completion tracking
- **Comments** — timestamped notes on each task
- **File attachments** — photos (auto-compressed to max 1024px) and documents
- **Reminders** — local notifications at scheduled times
- **Bulk actions** — multi-select to complete, move, or delete tasks at once

### Views
- **Inbox** — capture tasks quickly, organize later. Reorder, bulk select.
- **Today** — overdue + today's tasks grouped by project
- **Upcoming** — weekly calendar (swipe between weeks), sticky date headers, reschedule via long-press
- **Browse** — projects, smart filters, labels, templates, completed tasks
- **Kanban Board** — To Do / In Progress / Done columns
- **Focus Mode** — Pomodoro timer (25min work / 5min break) with session tracking
- **Search** — debounced full-text search
- **Insights** — productivity stats dashboard (see below)

### Productivity Insights

A dedicated tab that surfaces patterns from your task history — all computed locally from SwiftData, no external service required.

| Metric | What it shows |
|--------|--------------|
| **Current streak** | Consecutive days with at least one completed task |
| **This week vs last week** | Completions this week compared to the same period last week, with a +/- delta |
| **Completion rate** | Percentage of tasks due this week that were completed |
| **Busiest day** | Day of the week with the most completions, based on all-time history |
| **By project** | Completion count per project, sorted highest first |

All metrics are computed by `InsightsEngine` — a pure struct with no SwiftData dependency — making the logic unit-testable in isolation. The view is driven by a single `@Query` that reacts to task changes in real time.

### Smart Filters
Create saved filter views combining any criteria:
- Priority level
- Due date range (today, this week, overdue, no date)
- Project
- Label
- Completion status (active / completed / all)

### Sync
- **Device is source of truth** — all operations happen locally first
- **Pull-to-refresh** pushes local changes to Supabase
- **"Pull from Cloud"** in Profile > Sync fetches tasks added via Claude Co-work
- Sync status indicator with pending/failed counts and retry

### AI Integration (Claude Co-work)

A 13-tool MCP server deployed on Railway gives Claude full task management access:

| Tool | Description |
|------|-------------|
| `list_tasks` | List/filter tasks by project, status, date |
| `add_task` | Create task with title, description, due date, priority, project |
| `update_task` | Update any task field |
| `complete_task` | Mark task done |
| `uncomplete_task` | Revert completed task |
| `delete_task` | Delete a task |
| `list_projects` | List projects with task counts |
| `add_project` | Create project with name, color, icon |
| `list_labels` | List all labels |
| `add_label` | Create label with name and color |
| `get_summary` | Dashboard counts (inbox, today, overdue, by project) |
| `list_subtasks` | List subtasks for a task |
| `update_subtask` | Update subtask title or completion |

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Language | Swift 5.9+ |
| UI | SwiftUI |
| Local persistence | SwiftData |
| Cloud sync | Supabase (PostgreSQL) |
| Architecture | Feature-based MVVM with `@Observable` |
| Concurrency | `async/await`, `@MainActor` |
| Auth | Supabase Auth (email/password, JWT, refresh tokens via Keychain) |
| Widgets | WidgetKit (Today + Upcoming) |
| MCP server | Node.js + TypeScript (Railway) |
| Project config | xcodegen (`project.yml`) |

## Getting Started

### Prerequisites

- Xcode 16+
- [xcodegen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- A [Supabase](https://supabase.com) project (optional, for cloud sync)

### Setup

```bash
git clone https://github.com/kennethsolomon/gawin.git
cd gawin

# Configure credentials
cp Gawin/Secrets.xcconfig.template Gawin/Secrets.xcconfig
# Edit Secrets.xcconfig with your Supabase URL and key

# Generate Xcode project
xcodegen generate

# Open in Xcode
open Gawin.xcodeproj
```

Run on a simulator or device. Create an account on the login screen to enable cloud sync.

### MCP Server (optional)

```bash
cd gawin-mcp
npm install && npm run build

# Local testing (stdio)
npm start

# Deploy to Railway
railway up
```

Required env vars: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `GAWIN_USER_ID`

## Project Structure

```
Gawin/
  GawinApp.swift              App entry, auth gate, sync triggers
  Core/
    Models/                   SwiftData models (15 files)
    Services/                 Sync, auth, parsing, haptics, notifications, image compression
    Components/               TaskRowView, SmartTextView, FloatingAddButton, badges
    Extensions/               Color+hex, Date+relative
  Features/
    Inbox/                    Inbox tab with bulk actions
    Today/                    Today tab with overdue grouping
    Upcoming/                 Week calendar + reschedule context menu
    Browse/                   Projects, filters, labels, templates, completed
    AddTask/                  Keyboard-attached overlay + autocomplete
    TaskDetail/               Full editor: subtasks, comments, attachments, reminders, focus
    Kanban/                   Board view (To Do / In Progress / Done)
    Focus/                    Pomodoro timer
    Insights/                 Productivity stats (streak, weekly delta, completion rate, by project)
    Search/                   Debounced search
    Auth/                     Login + signup (unified view)
    Profile/                  Settings, sync status, help reference
  Navigation/                 Tab bar + floating add button
GawinWidget/                  Today + Upcoming iOS widgets
gawin-mcp/                    MCP server (TypeScript, Railway)
```

## Build Commands

```bash
xcodegen generate                                    # Regenerate Xcode project
xcodebuild -project Gawin.xcodeproj -scheme Gawin \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project Gawin.xcodeproj -scheme Gawin clean
```

## License

MIT
