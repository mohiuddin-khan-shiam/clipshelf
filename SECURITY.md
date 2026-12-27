# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| `0.1.x` | Yes |

## Reporting a Vulnerability

Never post real API keys, tokens, or private keys in public issues. If you discover a redaction bypass, regex backtracking (ReDoS) issue, or persistence vulnerability, report it privately to the maintainer with:

- Affected rule or component
- Synthetic/placeholder reproduction string (no real secrets!)
- Expected redaction or validation outcome

By design, `SecretRedactor` runs both on ingestion (`ClipStore.add`) and optionally on export (`Exporter` with `ensureRedacted: true`).
