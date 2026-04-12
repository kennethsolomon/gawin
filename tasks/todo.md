# TODO — Edit Projects (Swipe Gesture)

## Goal

Add the ability to edit existing projects via a right-to-left swipe gesture on project rows in BrowseView. Swiping reveals an "Edit" button (blue) alongside the existing "Delete" button. Tapping Edit opens an `EditProjectSheet` pre-populated with the project's current name, color, and icon.

---

## Wave 1 — EditProjectSheet

- [ ] Create `Gawin/Features/Browse/EditProjectSheet.swift`
  - Accepts `project: Project` parameter
  - Mirrors `AddProjectSheet` form: name TextField, color grid (5 cols, 10 presets), icon grid (6 cols, 12 presets)
  - Pre-populates `@State` vars from project's current values
  - Navigation title: "Edit Project"
  - Toolbar: Cancel (dismiss) + Save (update project)
  - Save: update `project.name`, `project.colorHex`, `project.icon`, set `project.syncStatus = .pending`, `project.updatedAt = .now`, save context
  - Disable Save when name is empty (trimmed)

## Wave 2 — BrowseView Swipe Actions

- [ ] Add `@State private var projectToEdit: Project?` to BrowseView
- [ ] Add `.sheet(item: $projectToEdit)` presenting `EditProjectSheet`
- [ ] Add edit swipe action in **Favorites** section trailing edge (before delete)
  - Blue tint, pencil icon, guarded by `isLocked != true`
  - Sets `projectToEdit = project`
- [ ] Add edit swipe action in **Projects** section trailing edge (before delete)
  - Same pattern as Favorites

---

## Verification

```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```

---

## Acceptance Criteria

- [ ] Swiping right-to-left on a project row reveals "Edit" (blue) and "Delete" (red) buttons
- [ ] Tapping "Edit" opens a sheet pre-filled with the project's name, color, and icon
- [ ] Saving updates the project and marks `syncStatus = .pending`, `updatedAt = .now`
- [ ] Edit is available in both Favorites and Projects sections
- [ ] Locked projects cannot be edited (same guard as delete)

---

## Constraints (from lessons.md)

- No new SwiftData stored properties (not applicable — editing existing fields)
- Sync safety: set `syncStatus = .pending` + `updatedAt = .now` on save
