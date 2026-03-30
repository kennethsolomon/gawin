# TODO — Speech-to-Text Input for AddTaskSheet

## Goal

Add native on-device speech-to-text via Apple Speech framework. Mic button in AddTaskSheet bottom bar streams dictation into SmartTextView with real-time token detection. No 3rd party dependencies.

---

## Wave 1 — Infrastructure (parallel, no UI changes)

- [x] Add `NSSpeechRecognitionUsageDescription` + `NSMicrophoneUsageDescription` to `project.yml` Info.plist settings
- [x] Run `xcodegen generate` to regenerate project with new plist keys
- [x] Create `Gawin/Core/Services/SpeechRecognitionService.swift` — `@Observable @MainActor` class wrapping `SFSpeechRecognizer` + `AVAudioEngine`

## Wave 2 — UI Integration (depends on Wave 1)

- [x] Add mic button to `AddTaskSheet` bottom bar (left of send button) — `Image(systemName: "mic.fill")`, 36x36pt circle, accent color background when recording, secondary background when idle
- [x] Animate recording state — pulsing scale animation on mic button + accent tint while `isRecording == true`
- [x] Wire `SpeechRecognitionService.transcribedText` into `inputText` binding — append/replace partial results as they stream
- [x] Ensure SmartTextView token detection fires automatically as `inputText` updates (existing behavior — verified via build)
- [x] Stop recording on: mic button re-tap, sheet `onDisappear`, or silence timeout
- [x] Request permissions on first mic tap — if not yet authorized, call `requestPermissions()` before `startRecording()`

## Wave 3 — Error Handling + Polish (depends on Wave 2)

- [x] Handle permission denied — show `Alert` with explanation + "Open Settings" button (`UIApplication.openSettingsURLString`)
- [x] Handle unavailable — hide mic button entirely when `SpeechRecognitionService.isAvailable == false`
- [x] Handle mid-recording errors — stop gracefully, keep any text already transcribed, show brief error indicator

## Wave 4 — Tests (depends on Wave 1)

- [x] Unit tests for `SpeechRecognitionService`: permission state transitions, start/stop lifecycle, error propagation
- [x] Verify SmartTextView focus is not disrupted when `inputText` changes from speech (lesson: shouldFocus one-shot — verified in code review)

---

## Verification

```bash
# Build check
xcodebuild -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build

# Test suite
xcodebuild test -project Gawin.xcodeproj -scheme Gawin -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'

# Verify plist keys present after xcodegen
plutil -p Gawin/Info.plist | grep -i speech
plutil -p Gawin/Info.plist | grep -i microphone
```

---

## Acceptance Criteria

- Tapping mic button in AddTaskSheet starts on-device dictation; spoken words appear live in the title field
- Token detection highlights projects (#), labels (@), priorities (!!), and dates as speech streams in
- Tapping mic again or 2s silence stops recording; transcribed text persists in field
- First mic tap requests speech + microphone permissions if not already granted
- Permission denied shows alert with Settings link
- Mic button hidden on devices without on-device speech recognition
- Existing keyboard input and SmartTextView focus behavior unaffected
- All new code has unit test coverage

---

## Risks / Unknowns

- **Simulator limitation** — `SFSpeechRecognizer` may not work in iOS Simulator (no microphone hardware). Build verification is possible; functional testing requires a physical device.
- **On-device model availability** — Not all locales have on-device models. `isAvailable` check must account for `SFSpeechRecognizer(locale:)` returning nil or `supportsOnDeviceRecognition == false`.
- **Audio session conflicts** — If another app is using the microphone, `AVAudioEngine.start()` may fail. Must handle gracefully.
- **SmartTextView re-render frequency** — Rapid `inputText` updates from streaming partial results may cause frequent SwiftUI re-renders. Monitor for jank; throttle if needed.
