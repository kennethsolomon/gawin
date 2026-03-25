<p align="center">
  <img src="Gawin/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" alt="Gawin" width="120" style="border-radius: 22%">
</p>

<h1 align="center">Gawin</h1>

<p align="center">A native iOS task manager built with SwiftUI and SwiftData, inspired by Todoist.<br>Smart natural-language input, recurring tasks, cloud sync via Supabase, home screen widgets,<br>and an AI-accessible MCP server for Claude integration.</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5.9+-F05138?style=flat&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/iOS-18.0+-000000?style=flat&logo=apple&logoColor=white" alt="iOS">
  <img src="https://img.shields.io/badge/SwiftUI-blue?style=flat" alt="SwiftUI">
  <img src="https://img.shields.io/badge/SwiftData-purple?style=flat" alt="SwiftData">
  <img src="https://img.shields.io/badge/Supabase-3ECF8E?style=flat&logo=supabase&logoColor=white" alt="Supabase">
  <img src="https://img.shields.io/badge/License-MIT-green?style=flat" alt="License">
</p>

---

## Features

- **Smart task input** — type `#project @label !!priority tomorrow` and the parser fills everything in
- **Recurring tasks** — daily, weekly, monthly, yearly with a full recurrence engine
- **Projects & Labels** — organize tasks with colored projects and many-to-many labels
- **Subtasks** — checklist items within any task
- **Smart filters** — saved filter views with JSON-encoded criteria
- **Overdue detection** — Today view groups overdue + today's tasks
- **Home screen widgets** — Today and Upcoming widgets via WidgetKit
- **Cloud sync** — bidirectional sync with Supabase (push on create/complete/delete, pull on launch/foreground)
- **MCP server** — 9 AI tools exposed via a Railway-hosted server for Claude integration

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Language | Swift 5.9+ |
| UI | SwiftUI |
| Local persistence | SwiftData |
| Cloud sync | Supabase (PostgreSQL) |
| Architecture | Feature-based MVVM with `@Observable` |
| Concurrency | `async/await`, `@MainActor` |
| Widgets | WidgetKit |
| MCP server | Node.js + TypeScript (Railway) |
| Project config | xcodegen (`project.yml`) |

**Target:** iOS 18.0+, primary device iPhone 14 Pro Max

## Project Structure

```
Gawin/
├── GawinApp.swift              # App entry point, ModelContainer, sync triggers
├── Core/
│   ├── Models/                 # SwiftData @Model entities + enums (14 files)
│   ├── Services/               # Business logic: Sync, Parser, Recurrence, Haptics (13 files)
│   ├── Extensions/             # Color+hex, Date+relative
│   └── Components/             # Shared UI: TaskRow, FloatingAdd, badges, pills
├── Features/
│   ├── Inbox/                  # Unscheduled tasks
│   ├── Today/                  # Overdue + today grouped view
│   ├── Upcoming/               # Week calendar + future tasks
│   ├── Browse/                 # Projects, labels, filters, templates, completed
│   ├── AddTask/                # Bottom sheet, natural-language parser, autocomplete
│   ├── TaskDetail/             # Full task editor
│   ├── Search/                 # Debounced full-text search
│   └── Profile/                # Settings and account
└── Navigation/                 # TabRootView, AppTab enum

GawinWidget/                    # WidgetKit extension
├── TodayWidget.swift
├── UpcomingWidget.swift
└── WidgetDataProvider.swift

gawin-mcp/                      # MCP server (deployed to Railway)
├── src/
│   ├── server.ts               # 9 tool registrations
│   ├── http.ts                 # Stateless StreamableHTTP transport
│   └── index.ts                # stdio transport (local)
└── supabase-schema.sql         # PostgreSQL schema
```

## Data Models

| Model | Purpose |
|-------|---------|
| `GawinTask` | Core task — title, dueDate, priority, completion, supabaseId |
| `Project` | Task grouping — name, color, icon |
| `TaskLabel` | Tags — many-to-many with tasks |
| `Subtask` | Checklist items within a task |
| `TaskTemplate` | Reusable task templates |
| `Filter` | Smart filters with JSON criteria |
| `Reminder` | Scheduled reminders |
| `RecurringRule` | Recurrence pattern — frequency, interval, daysOfWeek |
| `Attachment` | File/image/link attachments |
| `Location` | Named coordinates |

## Cloud Infrastructure

| Service | URL | Purpose |
|---------|-----|---------|
| Supabase | `hejumcjrxmoovscpnhge.supabase.co` | PostgreSQL cloud database |
| Railway | `gawin-production.up.railway.app/mcp` | MCP server (stateless Streamable HTTP) |

Sync is triggered on app launch, foreground return, and task create/complete/delete.

## MCP Tools (Claude Integration)

The Railway-hosted server exposes 9 tools to Claude:

| Tool | Description |
|------|-------------|
| `list_tasks` | List tasks with optional filters |
| `add_task` | Create a new task |
| `complete_task` | Mark a task complete |
| `uncomplete_task` | Revert a completed task |
| `delete_task` | Delete a task |
| `update_task` | Update task fields |
| `list_projects` | List all projects |
| `list_labels` | List all labels |
| `get_summary` | Get task counts by status |

## Getting Started

### Prerequisites

- Xcode 16+
- iOS 18.0 SDK
- [xcodegen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`
- A [Supabase](https://supabase.com) project with the schema from `gawin-mcp/supabase-schema.sql`

### Setup

1. **Clone the repo**
   ```bash
   git clone <repo-url>
   cd gawin
   ```

2. **Configure credentials**
   ```bash
   cp Gawin/Secrets.xcconfig.template Gawin/Secrets.xcconfig
   # Edit Secrets.xcconfig with your Supabase URL and key
   ```

3. **Generate the Xcode project**
   ```bash
   xcodegen generate
   ```

4. **Open and run**
   ```bash
   open Gawin.xcodeproj
   ```
   Select your simulator or device and press Run.

### MCP Server (optional)

```bash
cd gawin-mcp
npm install
npm run build

# Local stdio (for testing)
npm start

# Deploy to Railway
railway up
```

## Build Commands

```bash
# Generate project from project.yml
xcodegen generate

# Build for simulator
xcodebuild -project Gawin.xcodeproj -scheme Gawin \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build

# Build for device
xcodebuild -project Gawin.xcodeproj -scheme Gawin \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build build
```

## Architecture Notes

- ViewModels use `@Observable @MainActor` (not `ObservableObject`)
- ViewModels receive `ModelContext` via initializer injection; views create them in `.task {}`
- Colors stored as hex strings, converted via `Color(hex:)` extension
- `GawinTask` (not `Task`) avoids Swift concurrency name collision
- `TaskLabel` (not `Label`) avoids SwiftUI collision
- Computed properties cannot be used in `#Predicate` — logic is inlined in queries
- Complex SwiftUI view bodies are broken into `@ViewBuilder` private methods to avoid type-checker timeouts

## Contributing

This is a personal project. Issues and PRs are welcome but may not be reviewed promptly.

## License

MIT
