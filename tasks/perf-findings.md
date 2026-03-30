# Performance Audit — 2026-03-30

## Audited Files

- `Gawin/Core/Services/SpeechRecognitionService.swift` (new)
- `Gawin/Features/AddTask/AddTaskSheet.swift` (modified)
- `Gawin/Core/Services/TokenDetector.swift` (collateral — root of high finding)
- `GawinTests/SpeechRecognitionServiceTests.swift` (reviewed, no issues)

---

## Fixed Findings

### HIGH — NSRegularExpression compiled on every keystroke (TokenDetector.swift)
**Root cause:** Every call to `TokenDetector.detect()` called `try? NSRegularExpression(pattern:)` inline inside each of 14 private `detect*` methods. `NSRegularExpression` compilation costs ~100µs per pattern. With 19+ patterns (including 7 weekday regexes in `detectNextDay` and 4 phrase regexes in `detectDatePhrases`), each keystroke triggered 19+ compilations — totalling ~2ms of pure regex compilation before any matching began. During speech dictation, partial results arrive multiple times per second, making this unbounded.

**Fix:** Promoted all regexes to `private static let` properties on `TokenDetector`. Static properties in Swift enums are lazily initialized once (thread-safe via `dispatch_once` semantics) and reused for every subsequent call.

**Impact:** Eliminates ~2ms of CPU work per keystroke/partial speech result. Regex objects are now compiled exactly once per app session.

**Files changed:** `Gawin/Core/Services/TokenDetector.swift`

---

### MEDIUM — `.opacity(speechService.isRecording ? 1 : 1)` dead code (AddTaskSheet.swift:401)
**Root cause:** Both branches of the ternary returned `1`. The modifier was a no-op that added a SwiftUI attribute evaluation on every render of `micButton`.

**Fix:** Removed the `.opacity(...)` modifier entirely.

**Files changed:** `Gawin/Features/AddTask/AddTaskSheet.swift`

---

## Logged (Not Fixed)

### MEDIUM — `isAvailable` computed property re-queries recognizer on every render
`SpeechRecognitionService.swift:28–31` — `isAvailable` calls `recognizer.isAvailable` and `recognizer.supportsOnDeviceRecognition` on every SwiftUI render pass when `speechService.isAvailable` is read in `bottomBar`. The availability status does not change during a session. Consider memoizing as a stored property set once on init or via a `didSet` on the session lifecycle.

### MEDIUM — `onChange(of: speechService.transcribedText)` runs expensive downstream on every partial
`AddTaskSheet.swift:146` — every partial speech result updates `inputText`, which invalidates the `textTokens` computed property (now fixed to use cached regexes), `autocompleteState`, `cleanTitle`, and all `effective*` helpers. The regex fix reduces this cost significantly, but the chain still runs on every partial result. A debounce (e.g., 100ms) on `inputText` updates from speech would reduce downstream work further during fast dictation. Left as medium because the regex fix addresses the dominant cost.

### MEDIUM — Timer wrapped in redundant `Task { @MainActor in }`
`SpeechRecognitionService.swift:167–170` — `resetSilenceTimer()` is always called from a `@MainActor` context (enforced by the class annotation). The `Timer.scheduledTimer` fires on the main `RunLoop`. The closure then wraps `stopRecording()` in `Task { @MainActor in }`, which is an unnecessary hop — the timer callback is already on the main thread. This is correctness-safe but adds scheduling overhead to every silence timer firing.

### LOW — `AVAudioEngine` instantiated eagerly at class init
`SpeechRecognitionService.swift:40` — `private var audioEngine = AVAudioEngine()` allocates the engine object at `SpeechRecognitionService` init time, even when the user never taps the mic. This is minor given `AVAudioEngine` is lightweight until `start()` is called.

---

## Pre-existing Issues (→ tasks/tech-debt.md)

None identified in the changed code scope that weren't already noted above.
