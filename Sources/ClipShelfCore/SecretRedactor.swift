import Foundation

public struct RedactionRule: Equatable, Sendable {
    public let kind: String
    public let pattern: String
    public let placeholder: String
    public let captureGroup: Int
    public let caseInsensitive: Bool
    public let dotMatchesLineSeparators: Bool

    public init(
        kind: String,
        pattern: String,
        placeholder: String,
        captureGroup: Int = 0,
        caseInsensitive: Bool = false,
        dotMatchesLineSeparators: Bool = false
    ) {
        self.kind = kind
        self.pattern = pattern
        self.placeholder = placeholder
        self.captureGroup = captureGroup
        self.caseInsensitive = caseInsensitive
        self.dotMatchesLineSeparators = dotMatchesLineSeparators
    }

    var regexOptions: NSRegularExpression.Options {
        var opts: NSRegularExpression.Options = []
        if caseInsensitive { opts.insert(.caseInsensitive) }
        if dotMatchesLineSeparators { opts.insert(.dotMatchesLineSeparators) }
        return opts
    }
}

public struct RedactionFinding: Codable, Equatable, Sendable {
    public let kind: String
    public let placeholder: String
    public let count: Int

    public init(kind: String, placeholder: String, count: Int) {
        self.kind = kind
        self.placeholder = placeholder
        self.count = count
    }
}

public struct RedactionResult: Codable, Equatable, Sendable {
    public let redactedText: String
    public let findings: [RedactionFinding]

    public var totalRedactions: Int {
        findings.reduce(0) { $0 + $1.count }
    }

    public var hasSecrets: Bool {
        totalRedactions > 0
    }

    public var kinds: [String] {
        findings.map(\.kind)
    }

    public init(redactedText: String, findings: [RedactionFinding]) {
        self.redactedText = redactedText
        self.findings = findings
    }
}

public struct SecretRedactor: Sendable {
    public let rules: [RedactionRule]

    public static let defaultRules: [RedactionRule] = [
        RedactionRule(
            kind: "PEM_PRIVATE_KEY",
            pattern: "-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----[\\s\\S]*?-----END (?:[A-Z0-9 ]+ )?PRIVATE KEY-----",
            placeholder: "[REDACTED:PEM_PRIVATE_KEY]",
            dotMatchesLineSeparators: true
        ),
        RedactionRule(
            kind: "AWS_SECRET_ACCESS_KEY",
            pattern: "(aws_secret_access_key\\s*[:=]\\s*['\"]?)([A-Za-z0-9/+=]{40})(['\"]?)",
            placeholder: "[REDACTED:AWS_SECRET_ACCESS_KEY]",
            captureGroup: 2,
            caseInsensitive: true
        ),
        RedactionRule(
            kind: "AWS_ACCESS_KEY",
            pattern: "\\b(?:AKIA|ASIA)[0-9A-Z]{16}\\b",
            placeholder: "[REDACTED:AWS_ACCESS_KEY]"
        ),
        RedactionRule(
            kind: "GITHUB_TOKEN",
            pattern: "\\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,})\\b",
            placeholder: "[REDACTED:GITHUB_TOKEN]"
        ),
        RedactionRule(
            kind: "STRIPE_KEY",
            pattern: "\\b(?:sk|rk)_(?:live|test)_[A-Za-z0-9]{16,}\\b",
            placeholder: "[REDACTED:STRIPE_KEY]"
        ),
        RedactionRule(
            kind: "OPENAI_KEY",
            pattern: "\\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\\b",
            placeholder: "[REDACTED:OPENAI_KEY]"
        ),
        RedactionRule(
            kind: "JWT",
            pattern: "\\beyJ[A-Za-z0-9_-]+\\.eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\b",
            placeholder: "[REDACTED:JWT]"
        ),
        RedactionRule(
            kind: "BEARER_TOKEN",
            pattern: "(Bearer\\s+)([A-Za-z0-9\\-._~+/]+=*)",
            placeholder: "[REDACTED:BEARER_TOKEN]",
            captureGroup: 2,
            caseInsensitive: true
        )
    ]

    public init(rules: [RedactionRule] = SecretRedactor.defaultRules) {
        self.rules = rules
    }

    public func redact(_ input: String) -> RedactionResult {
        var text = input
        var findings: [RedactionFinding] = []

        for rule in rules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: rule.regexOptions) else {
                continue
            }
            let fullRange = NSRange(text.startIndex..., in: text)
            let matches = regex.matches(in: text, options: [], range: fullRange)
            guard !matches.isEmpty else { continue }

            var replacedCount = 0
            for match in matches.reversed() {
                guard match.numberOfRanges > rule.captureGroup else { continue }
                let nsRange = match.range(at: rule.captureGroup)
                guard nsRange.location != NSNotFound,
                      let range = Range(nsRange, in: text) else {
                    continue
                }
                let segment = text[range]
                if segment.hasPrefix("[REDACTED:") {
                    continue
                }
                text.replaceSubrange(range, with: rule.placeholder)
                replacedCount += 1
            }

            if replacedCount > 0 {
                findings.append(
                    RedactionFinding(
                        kind: rule.kind,
                        placeholder: rule.placeholder,
                        count: replacedCount
                    )
                )
            }
        }

        return RedactionResult(redactedText: text, findings: findings)
    }
}
