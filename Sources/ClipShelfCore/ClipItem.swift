import Foundation

public enum ClipShelfVersion {
    public static let current = "0.1.0"
}

public enum ContentHasher {
    private static let fnvOffsetBasis: UInt64 = 0xcbf29ce484222325
    private static let fnvPrime: UInt64 = 0x100000001b3

    /// Computes a deterministic 64-bit FNV-1a hex digest over UTF-8 bytes.
    public static func fnv1a64Hex(_ input: String) -> String {
        var hash = fnvOffsetBasis
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* fnvPrime
        }
        let hex = String(hash, radix: 16)
        if hex.count >= 16 {
            return hex
        }
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}

public enum ClipDateCodec {
    public static func encode(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    public static func decode(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) {
            return date
        }
        let basic = ISO8601DateFormatter()
        basic.formatOptions = [.withInternetDateTime]
        return basic.date(from: string)
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, enc in
            var container = enc.singleValueContainer()
            try container.encode(encode(date))
        }
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = decode(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO-8601 date string: \(text)"
                )
            }
            return date
        }
        return decoder
    }
}

public struct ClipItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var content: String
    public var fingerprint: String
    public var createdAt: Date
    public var updatedAt: Date
    public var source: String?
    public var tags: [String]
    public var isPinned: Bool
    public var redactionCount: Int
    public var redactionKinds: [String]

    public init(
        id: String = UUID().uuidString.lowercased(),
        content: String,
        fingerprint: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        source: String? = nil,
        tags: [String] = [],
        isPinned: Bool = false,
        redactionCount: Int = 0,
        redactionKinds: [String] = []
    ) {
        self.id = id
        self.content = content
        self.fingerprint = fingerprint
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.source = source
        self.tags = tags
        self.isPinned = isPinned
        self.redactionCount = redactionCount
        self.redactionKinds = redactionKinds
    }
}

public struct ClipFilter: Equatable, Sendable {
    public var tag: String?
    public var pinnedOnly: Bool
    public var source: String?
    public var limit: Int?

    public init(
        tag: String? = nil,
        pinnedOnly: Bool = false,
        source: String? = nil,
        limit: Int? = nil
    ) {
        self.tag = tag
        self.pinnedOnly = pinnedOnly
        self.source = source
        self.limit = limit
    }
}

public struct StoreSnapshot: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var generatedAt: Date
    public var items: [ClipItem]

    public init(
        schemaVersion: Int = 1,
        generatedAt: Date = Date(),
        items: [ClipItem]
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.items = items
    }
}
