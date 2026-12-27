import Foundation

public enum ExportFormat: String, CaseIterable, Sendable {
    case json
    case markdown
}

public enum ExporterError: Error, Equatable, CustomStringConvertible {
    case encodingFailed

    public var description: String {
        switch self {
        case .encodingFailed:
            return "Failed to encode clipboard export as UTF-8."
        }
    }
}

public struct Exporter: Sendable {
    private let redactor: SecretRedactor

    public init(redactor: SecretRedactor = SecretRedactor()) {
        self.redactor = redactor
    }

    public func export(
        items: [ClipItem],
        format: ExportFormat,
        title: String = "ClipShelf Export",
        generatedAt: Date = Date(),
        ensureRedacted: Bool = true
    ) throws -> String {
        switch format {
        case .json:
            return try exportJSON(items: items, generatedAt: generatedAt, ensureRedacted: ensureRedacted)
        case .markdown:
            return exportMarkdown(
                items: items,
                title: title,
                generatedAt: generatedAt,
                ensureRedacted: ensureRedacted
            )
        }
    }

    public func exportJSON(
        items: [ClipItem],
        generatedAt: Date = Date(),
        ensureRedacted: Bool = true
    ) throws -> String {
        let safeItems = ensureRedacted ? items.map(sanitize) : items
        let snapshot = StoreSnapshot(schemaVersion: 1, generatedAt: generatedAt, items: safeItems)
        let encoder = ClipDateCodec.makeEncoder()
        let data = try encoder.encode(snapshot)
        guard let string = String(data: data, encoding: .utf8) else {
            throw ExporterError.encodingFailed
        }
        return string
    }

    public func exportMarkdown(
        items: [ClipItem],
        title: String = "ClipShelf Export",
        generatedAt: Date = Date(),
        ensureRedacted: Bool = true
    ) -> String {
        let safeItems = ensureRedacted ? items.map(sanitize) : items
        var lines: [String] = []
        lines.append("# \(title)")
        lines.append("")
        lines.append("- **Generated:** `\(ClipDateCodec.encode(generatedAt))`")
        lines.append("- **Items:** \(safeItems.count)")
        lines.append("- **Safe Redaction:** `\(ensureRedacted ? "enabled" : "disabled")`")
        lines.append("")

        if safeItems.isEmpty {
            lines.append("_No clipboard items exported._")
            return lines.joined(separator: "\n")
        }

        for (index, item) in safeItems.enumerated() {
            let pinBadge = item.isPinned ? " [PINNED]" : ""
            lines.append("## \(index + 1). `\(item.id)`\(pinBadge)")
            lines.append("")
            lines.append("- **Updated:** `\(ClipDateCodec.encode(item.updatedAt))`")
            lines.append("- **Fingerprint:** `\(item.fingerprint)`")
            if let source = item.source, !source.isEmpty {
                lines.append("- **Source:** `\(source)`")
            }
            if !item.tags.isEmpty {
                lines.append("- **Tags:** \(item.tags.map { "`\($0)`" }.joined(separator: ", "))")
            }
            if item.redactionCount > 0 {
                let kinds = item.redactionKinds.joined(separator: ", ")
                lines.append("- **Redactions:** \(item.redactionCount) (\(kinds))")
            }
            lines.append("")
            lines.append("```text")
            lines.append(item.content)
            lines.append("```")
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private func sanitize(_ item: ClipItem) -> ClipItem {
        let result = redactor.redact(item.content)
        guard result.hasSecrets else { return item }

        var copy = item
        copy.content = result.redactedText
        copy.fingerprint = ContentHasher.fnv1a64Hex(result.redactedText)
        copy.redactionCount += result.totalRedactions
        copy.redactionKinds = Array(Set(copy.redactionKinds + result.kinds)).sorted()
        return copy
    }
}
