# Security Findings

<!-- Append-only. Never overwrite. -->

---

## [2026-03-30] Speech-to-Text Feature Audit

**Scope:** 4 files — SpeechRecognitionService.swift (new), AddTaskSheet.swift (modified), SpeechRecognitionServiceTests.swift (new), project.yml (modified)
**Auditor:** sk:security-check
**Model:** claude-sonnet-4-6

### Summary

| Severity | Count |
|----------|-------|
| High     | 2     |
| Medium   | 3     |
| Low      | 2     |
| Info     | 2     |

---

### FINDING-001 — HIGH — On-Device Enforcement Gap at Runtime

**File:** `Gawin/Core/Services/SpeechRecognitionService.swift:87-88`
**OWASP Mobile:** M8 — Security Decisions via Untrusted Inputs

`requiresOnDeviceRecognition = true` is set on the `SFSpeechAudioBufferRecognitionRequest` — correct. However, `isAvailable` (line 30) checks `recognizer.supportsOnDeviceRecognition` to gate UI visibility, but `startRecording()` (line 76) only checks `recognizer.isAvailable` — it does NOT re-verify `supportsOnDeviceRecognition` before starting recognition. If the device loses on-device model support between the UI check and the recording start (e.g., model deleted, locale mismatch after locale change), the framework will fall back to server-side recognition, silently transmitting audio to Apple servers despite the privacy guarantee.

**Risk:** Voice audio may leave the device contrary to the stated on-device-only commitment.

**Fix:** Add `guard speechRecognizer.supportsOnDeviceRecognition else { error = .notAvailable; return }` as a pre-condition inside `startRecording()` before creating the request.

---

### FINDING-002 — HIGH — Unbound Transcribed Text Length Injected Into Task Title

**File:** `Gawin/Features/AddTask/AddTaskSheet.swift:147-159`, `Gawin/Core/Services/SupabaseSyncService.swift:578`
**OWASP Mobile:** M1 — Improper Platform Usage / Input Validation

Voice transcription output is appended to `inputText` with no length cap. `inputText` flows directly into `cleanTitle` → `GawinTask.title` → `pushPendingTasks()` body as `"title": task.title`. There is no maximum length validation at any point from microphone tap to Supabase `POST /tasks`. A malformed or excessively long transcript (realistic on dictation errors or hardware glitches) will be sent verbatim to the database column.

Additionally, TokenDetector runs regex patterns against this unbounded string, and the regex patterns themselves (e.g., `detectMultiDayRecurrence`) do not cap input length before matching. Catastrophic backtracking is unlikely with these patterns but the attack surface expands if patterns are changed later.

**Risk:** Oversized payload may violate Supabase column constraints (causing a sync error that surfaces the raw server message via `SyncError.serverError` to `lastError`), and could be used to probe column limits or trigger unexpected behavior.

**Fix:** Enforce a character cap (e.g., 500 characters) on `transcribedText` in `SpeechRecognitionService` at the point of assignment on line 123, and mirror validation in `saveAndDismiss()` before task creation.

---

### FINDING-003 — MEDIUM — Partial Speech Text Replacement Uses `String.range(of:options:.backwards)` Without Bounds Check

**File:** `Gawin/Features/AddTask/AddTaskSheet.swift:155-157`

```swift
if let range = inputText.range(of: previousSpeechText, options: .backwards) {
    inputText = inputText.replacingCharacters(in: range, with: newValue)
}
```

`previousSpeechText` is set to whatever the recognizer last returned. If the recognizer returns partial results that happen to match a substring already typed by the user (not from speech), the backwards search will find and replace user-authored text silently. This is a data integrity issue: the user's manually typed content can be overwritten without any indication.

A targeted scenario: user types "Call mom tomorrow", then says "tomorrow" — the speech result "tomorrow" matches the existing word, and the replacement substitutes it with a new partial, corrupting the title.

**Risk:** Silent data corruption of user-authored task content.

**Fix:** Track the exact `Range<String.Index>` inserted into `inputText` rather than relying on a backwards text search to find the speech portion. Store the insertion range and replace by index instead of by content.

---

### FINDING-004 — MEDIUM — Audio Session Not Deactivated on Cleanup Failure

**File:** `Gawin/Core/Services/SpeechRecognitionService.swift:162`

```swift
try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
```

`try?` silently swallows AVAudioSession deactivation errors. If deactivation fails (e.g., another audio session has priority and refuses yield), the microphone audio route remains open. There is no fallback, no retry, and no logging. Combined with the fact that `onDisappear` calls `stopRecording()` but the sheet can be dismissed while the engine is mid-error-recovery, the audio session could remain active after the sheet is gone — potentially recording ambient audio with no UI indicator.

**Risk:** Microphone may stay active after the feature UI is dismissed; no user feedback.

**Fix:** Replace `try?` with `try`, catch the error, set `self.error`, and ensure `isRecording` is forced to `false` regardless.

---

### FINDING-005 — MEDIUM — Microphone Permission Check Race in `handleMicTap()`

**File:** `Gawin/Features/AddTask/AddTaskSheet.swift:413-434`

`handleMicTap()` checks `authorizationStatus` synchronously, then calls `requestPermissions()` async. Between the `.notDetermined` check and the async grant returning, there is no guard preventing a second tap from racing through the `.authorized` branch and calling `startRecording()` concurrently with the permission request. If two taps occur rapidly, two recording sessions can be started: `startRecording()` calls `stopRecording()` at the top (line 81) which tears down the first session, but the recognition task from the first session may still deliver callbacks (the task is cancelled in `cleanup()` but cancellation is not synchronous).

**Risk:** Double-tap can cause audio engine state corruption; race between two recording sessions; potential for error callbacks arriving on a torn-down state.

**Fix:** Gate `handleMicTap()` with a `isRequestingPermission` flag, or disable the button during the async permission request.

---

### FINDING-006 — LOW — Error Messages Include Internal Framework Details

**File:** `Gawin/Core/Services/SpeechRecognitionService.swift:96, 110`

```swift
self.error = .audioEngineError(error.localizedDescription)
self.error = .recognitionFailed(error.localizedDescription)
```

`localizedDescription` from AVFoundation and SFSpeech errors can include internal system paths, process names, or detailed hardware identifiers depending on iOS version. These are surfaced to the user via `SpeechError.errorDescription` which propagates wherever `speechService.error` is displayed. On iOS 18, AVAudioSession errors have been observed including bundle identifiers of competing audio clients.

**Risk:** Low — information exposure, but not actionable for an attacker on a personal device app.

**Fix:** Map known AVAudioSession error codes to user-friendly messages; only pass `localizedDescription` for unexpected errors that are already logged elsewhere.

---

### FINDING-007 — LOW — Test Suite Skips All Meaningful Paths on Real Device

**File:** `GawinTests/SpeechRecognitionServiceTests.swift:22-32, 62-71`

All tests that cover recording behavior are conditioned on `!service.isAvailable` — i.e., they only execute on the simulator where on-device recognition is unavailable. On a real device where `isAvailable == true`, `startRecordingWhenUnavailableSetsError` and `startThenStopResetsState` skip entirely. The only coverage on device is: initial state, multiple stop calls, error descriptions, and authorization status.

**Risk:** Low — not a runtime vulnerability, but the test suite provides no coverage of the actual recording code path, on-device enforcement (FINDING-001), or the silence timer on real hardware.

**Fix:** Add tests conditioned on `service.isAvailable == true` (or use a mock/spy for `SFSpeechRecognizer`) that verify: (a) `requiresOnDeviceRecognition` is set before recognition starts, (b) `stopRecording()` correctly deactivates the audio session, (c) silence timer fires and stops recording.

---

### FINDING-008 — INFO — No `com.apple.developer.speechrecognition` Entitlement Present

**File:** `Gawin/Gawin.entitlements`

The entitlements file does not include `com.apple.developer.speechrecognition`. This key is not required for SFSpeechRecognizer on-device use, but it is required for background speech recognition (audio from `AVAudioSessionCategoryPlayAndRecord` + background modes). Currently the app uses `.record` mode which requires foreground, so this is not a gap today.

**Note:** If a future feature adds background task dictation (e.g., dictating while the app is backgrounded via a widget extension), the missing entitlement would cause a silent failure. Document this constraint in the speech service.

---

### FINDING-009 — INFO — On-Device Enforcement Relies on Framework Compliance, Not Entitlement

**File:** `Gawin/Core/Services/SpeechRecognitionService.swift:87`

`requiresOnDeviceRecognition = true` is a request to the framework, not a system-enforced constraint backed by an entitlement or App Store policy flag. Apple's documentation states the framework will throw an error if on-device recognition is unavailable rather than silently falling back, but this behavior is not verified in any test. There is no unit test or integration test that asserts the request property is set before recognition starts.

**Note for privacy policy / App Store review:** If the app's privacy description claims "voice data never leaves your device," this claim is correct only as long as `supportsOnDeviceRecognition` is verified at both the `isAvailable` gate and `startRecording()` call site (see FINDING-001).

---

### Verdict

The feature is architecturally sound — on-device recognition is correctly requested, permissions are checked before use, and the audio session is properly categorized. The two high-severity findings are both fixable with small, targeted changes and do not indicate a design flaw. No credentials, secrets, or network data paths were introduced by this feature.

## Deps Audit — 2026-05-20 — fix/p0-audit-batch

### Critical / High CVEs
- [HIGH] fast-uri@<=3.1.1 — CVE GHSA-q3j6-qgpj-74h6 (path traversal) + GHSA-v39h-62p7-jpjc (host confusion) → fixed via `npm audit fix` ✓
- [MODERATE x4] esbuild / vite / vite-node / @vitest/mocker — transitive via vitest 2.x → resolved by bumping vitest to 4.1.7 (semver major) ✓
- [MODERATE x5] hono, ws, ip-address, express-rate-limit, @vitest/mocker — resolved by `npm audit fix` ✓

### License Issues
None — all production deps (express, @supabase/supabase-js, @modelcontextprotocol/sdk, zod) are MIT/Apache-2.0.

### Significantly Outdated
None blocking.

### Status
0 vulnerabilities reported by `npm audit` after fixes. Tests pass on vitest 4.1.7 (7/7).

## Deps Audit — 2026-06-06 — fix/recurring-rule-sync-409-conflict

### Critical / High CVEs
- (none)

### Moderate
- [MODERATE] qs@6.15.0 — GHSA-q8mj-m7cp-5q26 (qs.stringify DoS via TypeError on null/undefined entries in comma-format arrays) → fixed: patch-bumped to 6.15.2 via `npm audit fix` ✓ (transitive via express@5.2.1 → body-parser; re-audit confirms 0 vulnerabilities)

### License Issues
- (none)

### Significantly Outdated (2+ major versions)
- (none newly observed)
