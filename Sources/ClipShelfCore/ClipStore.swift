import Foundation

public enum ClipStoreError: Error, Equatable, CustomStringConvertible {
    case itemNotFound(String)
    case emptyContent

    public var description: String {
        switch self {
        case .itemNotFound(let id):
            return "Clip item not found: \(id)"
        case .emptyContent:
            return "Cannot add empty clipboard content."
        }
    }
}

public final class ClipStore {
    public private(set) var items: [ClipItem]
    private let redactor: SecretRedactor

    public init(items: [ClipItem] = [], redactor: SecretRedactor = SecretRedactor()) {
        self.items = items
        self.redactor = redactor
    }

    @discardableResult
    public func add(
        content: String,
        source: String? = nil,
        tags: [String] = [],
        isPinned: Bool = false,
        now: Date = Date()
    ) throws -> (item: ClipItem, deduplicated: Bool) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ClipStoreError.emptyContent
        }

        let redaction = redactor.redact(trimmed)
        let normalizedTags = ClipStore.normalizeTags(tags)
        let fingerprint = ContentHasher.fnv1a64Hex(redaction.redactedText)

        if let idx = items.firstIndex(where: { $0.fingerprint == fingerprint }) {
            var existing = items[idx]
            existing.updatedAt = now
            existing.isPinned = existing.isPinned || isPinned
            if existing.source == nil, let src = source, !src.isEmpty {
                existing.source = src
            }
            existing.tags = ClipStore.normalizeTags(existing.tags + normalizedTags)
            existing.redactionCount = max(existing.redactionCount, redaction.totalRedactions)
            existing.redactionKinds = Array(Set(existing.redactionKinds + redaction.kinds)).sorted()
            items[idx] = existing
            return (item: existing, deduplicated: true)
        }

        let newItem = ClipItem(
            content: redaction.redactedText,
            fingerprint: fingerprint,
            createdAt: now,
            updatedAt: now,
            source: (source?.isEmpty == true) ? nil : source,
            tags: normalizedTags,
            isPinned: isPinned,
            redactionCount: redaction.totalRedactions,
            redactionKinds: redaction.kinds.sorted()
        )
        items.append(newItem)
        return (item: newItem, deduplicated: false)
    }

    public func item(id: String) -> ClipItem? {
        items.first { $0.id == id }
    }

    @discardableResult
    public func pin(id: String, now: Date = Date()) throws -> ClipItem {
        try updateItem(id: id, now: now) { $0.isPinned = true }
    }

    @discardableResult
    public func unpin(id: String, now: Date = Date()) throws -> ClipItem {
        try updateItem(id: id, now: now) { $0.isPinned = false }
    }

    @discardableResult
    public func addTags(_ tags: [String], to id: String, now: Date = Date()) throws -> ClipItem {
        let normalized = ClipStore.normalizeTags(tags)
        return try updateItem(id: id, now: now) { item in
            item.tags = ClipStore.normalizeTags(item.tags + normalized)
        }
    }

    @discardableResult
    public func removeTag(_ tag: String, from id: String, now: Date = Date()) throws -> ClipItem {
        let needle = tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return try updateItem(id: id, now: now) { item in
            item.tags.removeAll { $0 == needle }
        }
    }

    public func delete(id: String) throws {
        guard let idx = items.firstIndex(where: { $0.id == id }) else {
            throw ClipStoreError.itemNotFound(id)
        }
        items.remove(at: idx)
    }

    @discardableResult
    public func pruneExpired(
        ttlSeconds: TimeInterval,
        now: Date = Date(),
        keepPinned: Bool = true
    ) -> Int {
        let cutoff = now.addingTimeInterval(-ttlSeconds)
        let beforeCount = items.count
        items.removeAll { item in
            if keepPinned && item.isPinned {
                return false
            }
            return item.updatedAt < cutoff
        }
        return beforeCount - items.count
    }

    public func list(filter: ClipFilter = ClipFilter()) -> [ClipItem] {
        var result = items

        if filter.pinnedOnly {
            result = result.filter(\.isPinned)
        }
        if let tag = filter.tag?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !tag.isEmpty {
            result = result.filter { $0.tags.contains(tag) }
        }
        if let source = filter.source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !source.isEmpty {
            result = result.filter { $0.source?.lowercased() == source }
        }

        result.sort { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }

        if let limit = filter.limit, limit >= 0, result.count > limit {
            return Array(result.prefix(limit))
        }
        return result
    }

    public func snapshot(now: Date = Date()) -> StoreSnapshot {
        StoreSnapshot(schemaVersion: 1, generatedAt: now, items: list())
    }

    public func save(to url: URL, now: Date = Date()) throws {
        let encoder = ClipDateCodec.makeEncoder()
        let data = try encoder.encode(snapshot(now: now))
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    public static func load(from url: URL, redactor: SecretRedactor = SecretRedactor()) throws -> ClipStore {
        let data = try Data(contentsOf: url)
        let decoder = ClipDateCodec.makeDecoder()
        let snapshot = try decoder.decode(StoreSnapshot.self, from: data)
        return ClipStore(items: snapshot.items, redactor: redactor)
    }

    public static func normalizeTags(_ tags: [String]) -> [String] {
        let cleaned = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return Array(Set(cleaned)).sorted()
    }

    private func updateItem(id: String, now: Date, mutate: (inout ClipItem) -> Void) throws -> ClipItem {
        guard let idx = items.firstIndex(where: { $0.id == id }) else {
            throw ClipStoreError.itemNotFound(id)
        }
        var updated = items[idx]
        mutate(&updated)
        updated.updatedAt = now
        items[idx] = updated
        return updated
    }
}
