# clipshelf

Cross-platform Swift 5.9+ SwiftPM library (`ClipShelfCore`) and CLI (`clipshelf-cli`) for structured clipboard history indexing, **automatic secret redaction**, deterministic FNV-1a deduplication, pinning, tagging, fuzzy keyword search, TTL pruning, and safe JSON/Markdown export.

Built strictly on `Foundation` — no AppKit/Cocoa/CryptoKit dependencies — so the same package compiles and tests cleanly on **both Linux and macOS**.

## Verification Status

> **Local verification:** `NOT EXECUTED LOCALLY (Swift SDK unavailable — CI-pending)`.
> No compiler or XCTest outputs have been fabricated. Automated builds and tests are configured in [`.github/workflows/ci.yml`](.github/workflows/ci.yml) on `ubuntu-latest` and `macos-latest`.

## Key Features

- **Automatic secret redaction** (`SecretRedactor`): detects and scrubs PEM private key blocks, AWS Access Keys (`AKIA`/`ASIA`), AWS Secret Access Keys, GitHub tokens (`ghp_`, `gho_`, `ghu_`, `ghs_`, `ghr_`, `github_pat_`), OpenAI API keys (`sk-`, `sk-proj-`), Stripe keys (`sk_live_`, `sk_test_`, `rk_live_`, `rk_test_`), JWTs, and `Bearer` tokens.
- **Deterministic deduplication**: 64-bit FNV-1a hashing (`ContentHasher.fnv1a64Hex`) over trimmed, redacted UTF-8 content merges duplicate entries while combining tags and updating timestamps.
- **Pinning, tagging & TTL pruning**: `ClipStore.pruneExpired(ttlSeconds:keepPinned:)` preserves pinned entries by default.
- **Fuzzy search** (`SearchEngine`): scores exact phrase matches, token matches, tag hits, and Levenshtein edit-distance typo matches with pinned boosts.
- **Safe exports** (`Exporter`): exports pretty-printed sorted JSON and Markdown with re-redaction enabled by default (`ensureRedacted: true`).

## Build & Test

```bash
swift build
swift test
```

## CLI Usage

```bash
# Store a snippet (redacts secrets automatically)
swift run clipshelf-cli add "docker compose up --build" --tag devops --source terminal --pin

# Read from stdin
echo "Authorization: Bearer myOpaqueToken12345" | swift run clipshelf-cli redact --stdin

# Search (supports minor typos)
swift run clipshelf-cli search "kubernets"

# List pinned items
swift run clipshelf-cli list --pinned --limit 10

# Prune expired unpinned clips older than 30 days
swift run clipshelf-cli prune --ttl-days 30

# Safe Markdown or JSON export
swift run clipshelf-cli export --store examples/sample_history.json --format markdown
```

## Package Layout

- `Sources/ClipShelfCore/ClipItem.swift` — `ClipItem`, `ClipFilter`, `StoreSnapshot`, `ContentHasher` (FNV-1a), and `ClipDateCodec` (ISO-8601).
- `Sources/ClipShelfCore/SecretRedactor.swift` — Ordered `NSRegularExpression` secret detector and redactor.
- `Sources/ClipShelfCore/ClipStore.swift` — In-memory and atomic JSON-backed store with deduplication, pinning, tagging, and TTL pruning.
- `Sources/ClipShelfCore/SearchEngine.swift` — Fuzzy keyword search with Levenshtein matching.
- `Sources/ClipShelfCore/Exporter.swift` — Safe JSON and Markdown exporters.
- `Sources/clipshelf-cli/main.swift` — Cross-platform command-line interface.
- `Tests/ClipShelfCoreTests/` — XCTest unit suites covering redaction, store ops, search, persistence, and export.

## License

MIT — Copyright (c) 2026 S. M. Mohiuddin Khan Shiam.
