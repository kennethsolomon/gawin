# TODO — Siri App Intents (Full Set)

## Goal
Enhance existing App Intents scaffolding with auth-scoping, smart parsing, 2 new intents
(ShowInbox, ShowOverdue), NSSiriUsageDescription, and Siri entitlement.

---

### Milestone 1: Config + Auth

#### Wave 1 (parallel)
- [ ] Add `NSSiriUsageDescription` to `Gawin/Info.plist`
- [ ] Add `com.apple.developer.siri` to `Gawin/Gawin.entitlements`

#### Wave 2 (depends on Wave 1)
- [ ] Add auth guard + testable filter helpers to `AppIntents.swift`
- [ ] Auth-scope all 5 existing intents via `KeychainService`

---

### Milestone 2: Enhancements + New Intents

#### Wave 3 (parallel, depends on Wave 2)
- [ ] Enhance `AddTaskIntent` with `TaskInputParser` (smart #project @label !!priority)
- [ ] Add `ShowInboxIntent`
- [ ] Add `ShowOverdueIntent`

#### Wave 4 (depends on Wave 3)
- [ ] Update `GawinShortcuts` with 2 new intents + phrases
- [ ] Write `GawinTests/AppIntentsTests.swift` — unit tests for filter helpers

---

## Verification
```bash
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild test -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Acceptance Criteria
- [ ] Auth guard returns "Please sign in" when no Keychain user
- [ ] AddTaskIntent parses #project, @label, !!priority tokens
- [ ] ShowInboxIntent and ShowOverdueIntent surface in Siri/Shortcuts
- [ ] NSSiriUsageDescription in Info.plist
- [ ] com.apple.developer.siri in entitlements
- [ ] All 7 intents in GawinShortcuts with phrases
- [ ] Unit tests cover filter helpers
