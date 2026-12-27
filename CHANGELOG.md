# Changelog

All notable changes to `clipshelf` are documented here following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-27

### Added
- `ClipShelfCore` Foundation-only Swift 5.9+ library for macOS and Linux.
- `SecretRedactor` covering PEM private keys, AWS Access/Secret keys, GitHub tokens, OpenAI keys, Stripe keys, JWTs, and Bearer tokens.
- `ContentHasher` providing deterministic 64-bit FNV-1a hex deduplication fingerprints.
- `ClipStore` with auto-redaction, deduplication with tag merging, pinning, tagging, TTL pruning, and atomic JSON persistence.
- `SearchEngine` with exact, token, and Levenshtein fuzzy keyword matching.
- `Exporter` producing safe JSON and Markdown exports with default re-redaction.
- `clipshelf-cli` executable and `ClipShelfCoreTests` XCTest suite.
- GitHub Actions CI (`ubuntu-latest` and `macos-latest`) and maintenance workflows.

### Notes
- Local compilation and XCTest execution pending CI (`NOT EXECUTED LOCALLY (Swift SDK unavailable — CI-pending)`).
