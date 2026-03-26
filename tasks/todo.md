# TODO — UX Improvements: Swipe Actions + Quick-Date Pills

## Goal
Add swipe actions to SearchView (the only view missing them) and fix its local completeTask bypass.
Add Today / Tomorrow / Next Week quick-date pills directly in AddTaskSheet.

---

### Wave 1 (parallel)
- [ ] SearchView: add leading swipe-to-complete using TaskCompletionService
- [ ] SearchView: add trailing swipe-to-delete using TaskCompletionService
- [ ] SearchView: replace inline local completeTask() with TaskCompletionService.completeTask()
- [ ] AddTaskSheet: add Today / Tomorrow / Next Week quick-date pill row above calendar button

### Wave 2 (depends on Wave 1)
- [ ] Write unit tests for quick-date pill date math
- [ ] Verify badge updates correctly after swipe-complete in SearchView

---

## Verification
```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild test -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Acceptance Criteria
- Swipe right on a task in SearchView → task completes, badge updates, sync triggers
- Swipe left on a task in SearchView → task soft-deleted, disappears from list
- Tapping "Today" pill in AddTaskSheet sets due date to today without opening DateRecurrenceSheet
- Tapping "Tomorrow" pill sets due date to tomorrow
- Tapping "Next Week" pill sets due date to 7 days from today
- Tapping an already-active pill clears the date (toggle behavior)
- Existing calendar pill still works for full date picker
