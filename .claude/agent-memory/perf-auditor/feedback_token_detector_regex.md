---
name: TokenDetector regex caching
description: TokenDetector.detect() was compiling 19+ NSRegularExpression objects inline on every keystroke — fixed by caching as static properties
type: project
---

`TokenDetector.swift` contains 14 detect* methods, each calling `try? NSRegularExpression(pattern:)` inline. This ran ~19 compilations per keystroke (~2ms CPU), and multiple times per second during speech dictation partial results.

**Fix applied 2026-03-30:** All regex patterns promoted to `private static let` properties on the `TokenDetector` enum. Swift static enum properties are lazy and thread-safe (compiled once per app session).

**Why:** `NSRegularExpression` compilation is expensive (~100µs each). With speech dictation generating partials multiple times/second, this was unbounded CPU use in a hot path.

**How to apply:** Any new `detect*` method added to `TokenDetector` MUST use a cached static regex, not an inline `try? NSRegularExpression(pattern:)` call.
