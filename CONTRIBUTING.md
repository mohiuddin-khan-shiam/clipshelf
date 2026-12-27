# Contributing to clipshelf

Thank you for contributing to `clipshelf`!

## Guidelines

1. Keep `ClipShelfCore` **Foundation-only** so builds and tests succeed on both macOS and Linux.
2. Never add `AppKit`, `Cocoa`, or platform-locked APIs to `ClipShelfCore`.
3. Add XCTest coverage under `Tests/ClipShelfCoreTests/` for every new redaction rule, store operation, or exporter change.
4. Keep redaction regexes idempotent and verify they do not double-match `[REDACTED:...]` placeholders.
5. Prefer `Sendable` value types and explicit `public` API contracts.

## Local / CI Verification

```bash
swift build
swift test
```
