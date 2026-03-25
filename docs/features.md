# Gawin Features Guide

Complete reference for every feature in Gawin.

---

## Navigation

Gawin has 4 main tabs at the bottom:

| Tab | Purpose |
|-----|---------|
| **Inbox** | Unsorted tasks. Capture quickly, organize later. |
| **Today** | Tasks due today + overdue tasks. |
| **Upcoming** | Calendar view of future tasks (90 days). |
| **Browse** | Projects, filters, labels, templates, Kanban board. |

A floating **+** button (bottom-right) opens the task creation overlay on any tab.

---

## Creating Tasks

### Quick Add

Tap the **+** button. A compact overlay appears above the keyboard with:

- **Task name** field with smart parsing (see below)
- **Description** field (tap to expand, supports multi-line)
- **Metadata pills** showing selected date, priority, project, labels
- **Action pills** — tap to set Date, Priority, or Label
- **Project selector** (bottom-left) — defaults to Inbox
- **Send button** (bottom-right) — creates the task

Press **Return** on the keyboard to create the task quickly.

### Smart Text Parsing

Type these keywords directly in the task name:

| Syntax | What it does | Example |
|--------|-------------|---------|
| `#ProjectName` | Assigns to project | `Buy groceries #Personal` |
| `@labelname` | Adds a label | `Call dentist @errand` |
| `!!1` to `!!4` | Sets priority (1=low, 4=urgent) | `Fix bug !!3` |
| `today` | Due today | `Review PR today` |
| `tomorrow` | Due tomorrow | `Send report tomorrow` |
| `next monday` | Due next Monday | `Team meeting next monday` |
| `this weekend` | Due Saturday | `Clean house this weekend` |
| `next week` | Due next Monday | `Plan sprint next week` |
| `march 15` | Due March 15 | `Tax prep march 15` |
| `march 15, 2027` | Due March 15, 2027 | `Renew license march 15, 2027` |
| `in 3 days` | Due in 3 days | `Follow up in 3 days` |
| `in 2 weeks` | Due in 2 weeks | `Review progress in 2 weeks` |
| `end of month` | Due last day of month | `Submit report end of month` |
| `end of week` | Due Sunday | `Finish reading end of week` |
| `every monday` | Repeats weekly on Monday | `Standup every monday` |
| `every weekday` | Repeats Mon-Fri | `Check email every weekday` |
| `every weekend` | Repeats Sat-Sun | `Exercise every weekend` |
| `every mon wed fri` | Repeats on those days | `Gym every mon wed fri` |
| `every other week` | Repeats biweekly | `1:1 meeting every other week` |
| `daily` / `everyday` | Repeats daily | `Journal daily` |
| `weekly` | Repeats weekly | `Review goals weekly` |
| `monthly` | Repeats monthly | `Pay rent monthly` |

**How it works:** Keywords are detected as you type and highlighted in color. Tap a highlighted keyword to dismiss it (convert back to plain text). Backspace into a keyword to delete it entirely.

### Autocomplete

Type `#`, `@`, or `!!` to trigger autocomplete:
- `#` shows your projects
- `@` shows your labels
- `!!` shows priority levels

Select an item from the dropdown and the cursor moves to the end.

---

## Inbox

The default landing place for tasks without a date or project.

### Actions
- **Swipe right** on a task to mark it complete
- **Swipe left** to delete
- **Tap** a task to open the detail editor
- **Drag** (in Edit mode) to reorder

### Bulk Actions
1. Tap **Select** (top-left)
2. Tap tasks to select them (checkmarks appear)
3. Use the bottom toolbar:
   - **Complete** — marks all selected as done
   - **Move** — choose a project to move them to
   - **Delete** — deletes all selected
4. Tap **Done** to exit select mode

### Sync
Pull down to push local changes to Supabase.

---

## Today

Shows two sections:
- **Overdue** (red header) — tasks past their due date
- **By Project** — today's tasks grouped by project

Swipe actions: complete (right) and reschedule to today (left on overdue tasks).

---

## Upcoming

### Week Calendar
- Shows `S M T W T F S` with day numbers
- **Swipe left/right** to navigate between weeks (13 weeks ahead)
- **Tap a day** to scroll the task list to that date
- Today is circled, selected day is filled

### Task List
- Tasks grouped by date, then by project within each date
- **Sticky headers** — date headers pin to the top as you scroll
- **Swipe right** to complete, **swipe left** to delete

### Reschedule (Long-Press)
Long-press any task to see reschedule options:
- **Today** — move to today
- **Tomorrow** — move to tomorrow
- **Next Week** — move to next Monday
- **Pick Date...** — opens a date picker
- **Remove Date** — clears the due date

### Reorder
Tap **Edit** (top-left) to enable drag-to-reorder within sections.

---

## Browse

### Sections
- **Search** — full-text search across all tasks
- **Filters & Labels** — saved smart filters + label management
- **Completed** — view and undo completed tasks
- **Board** — Kanban view
- **Templates** — reusable task templates
- **Favorites** — pinned projects, labels, filters (swipe to favorite/unfavorite)
- **Projects** — all projects with task counts

### Project Management
- **Add Project** — tap at bottom of Projects section
- **Reorder** — tap Edit to drag projects into preferred order
- **Delete** — swipe left on a project
- **Favorite** — swipe right to pin to Favorites section

---

## Kanban Board

Access from **Browse > Board**.

Three columns:
| Column | Contains |
|--------|----------|
| **To Do** | Active tasks not in progress |
| **In Progress** | Tasks marked as in-progress |
| **Done** | Recently completed tasks (last 20) |

Tap the **arrow button** on a card to move it to the next column:
- To Do -> In Progress
- In Progress -> Done (completes the task)
- Done -> To Do (uncompletes the task)

Each card shows: title, description preview, due date, project, priority.

---

## Focus Mode (Pomodoro)

Access from **Task Detail > Focus Mode**.

### How it works
1. Open a task and tap **Focus Mode**
2. A full-screen timer appears with a circular progress ring
3. **25 minutes** work session, then **5 minutes** break
4. Repeat up to 4 sessions (tracked with dots)

### Controls
| Button | Action |
|--------|--------|
| **Play/Pause** (center) | Start or pause the timer |
| **Reset** (left) | Reset current phase to full time |
| **Skip** (right) | Skip to next phase (work -> break or break -> work) |
| **Close** (top-left) | Exit focus mode |

A haptic pulse fires when each phase completes.

---

## Task Detail

Tap any task to open the full editor.

### Sections

| Section | What you can do |
|---------|----------------|
| **Title & Description** | Edit task name and description |
| **Subtasks** | Add, complete, delete, reorder checklist items |
| **Due Date** | Set/change/clear due date with date picker |
| **Priority** | None, Low, Medium, High, Urgent |
| **Project** | Assign to Inbox or any project |
| **Labels** | Toggle labels on/off (multi-select) |
| **Reminders** | Add/delete reminders with date+time picker |
| **Comments** | Add timestamped notes (newest first) |
| **Attachments** | Add photos or files (see below) |
| **Recurrence** | View recurring pattern (if set) |
| **Focus Mode** | Launch Pomodoro timer for this task |
| **Complete/Incomplete** | Toggle task completion |

### Attachments

Two ways to attach files:

1. **Photo** — opens the photo library picker. Selected images are automatically:
   - Resized to max 1024px on the longest side
   - Compressed to JPEG at 70% quality
   - This reduces file size by ~70% while maintaining visual quality

2. **File** — opens the system file picker for any document type

Attachments show:
- Thumbnail preview (images)
- File icon (documents)
- File name and size
- Swipe left to delete

---

## Smart Filters

### Creating a Filter
1. Go to **Browse > Filters & Labels**
2. Tap **Add Filter**
3. Set a name and choose criteria:
   - **Status**: Active / Completed / All
   - **Priority**: Any / Low / Medium / High / Urgent
   - **Due Date**: Any / Today / This Week / Overdue / No Due Date
   - **Project**: Any or a specific project
   - **Label**: Any or a specific label
4. Tap **Add**

### Using a Filter
Tap any filter in the list to see matching tasks. Filters update dynamically as tasks change.

Swipe right on a filter to favorite it (appears in Browse > Favorites).

---

## Sync

### Architecture
- **Device is the source of truth** — all CRUD happens in local SwiftData first
- Supabase is a cloud backup used by the MCP server
- No automatic pulling from cloud (prevents conflicts)

### How to Sync

| Action | What it does |
|--------|-------------|
| **Pull-to-refresh** (any tab) | Pushes local changes TO Supabase |
| **Profile > Sync > Sync Now** | Same — pushes all pending changes |
| **Profile > Sync > Pull from Cloud** | Fetches tasks added via Claude Co-work |
| **Profile > Sync > Retry Failed** | Resets failed records and re-pushes |

### Sync Status
In **Profile > Sync**, you'll see:
- Green checkmark — "All synced"
- Orange arrow — "Changes pending" (X records waiting to push)
- Red X — "Sync issues" (X records failed)
- Last sync timestamp

### Workflow with Claude Co-work
1. Ask Claude to add tasks via Co-work (uses MCP tools)
2. Tasks are created in Supabase
3. On your device, go to **Profile > Sync > Pull from Cloud**
4. Tasks appear in your local app

---

## Profile & Settings

### Account
- Shows your email and account info
- **Sign Out** button with confirmation

### Appearance
- **Theme**: System / Light / Dark
- **Accent Color**: 9 presets (Mint, Blue, Purple, Pink, Orange, Red, Teal, Indigo)

### Help
The Profile screen includes reference cards for:
- Text shortcuts (`#`, `@`, `!!`)
- Date keywords (today, tomorrow, next week, etc.)
- Recurring keywords (daily, weekly, every monday, etc.)
- Tips (tap to dismiss highlights, backspace to delete tokens)

---

## Widgets

Two home screen widgets are available:

| Widget | Shows |
|--------|-------|
| **Today** | Up to 5 tasks due today with priority colors |
| **Upcoming** | Tasks grouped by day for the next 7 days |

> **Note:** Widgets require an App Group entitlement to share data with the main app. This needs an Apple Developer Account to configure. Without it, widgets show sample data.

---

## Keyboard Shortcuts

The app supports iOS quick actions (3D Touch / long-press on app icon):
- **Add Task** — opens the task creation overlay
- **Search** — opens search view

Custom URL scheme: `gawin://add?title=Your+Task` creates a task from other apps.
