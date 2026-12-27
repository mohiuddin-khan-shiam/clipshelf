import ClipShelfCore
import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum CLIError: Error, CustomStringConvertible {
    case invalidArguments(String)
    case storeError(String)

    var description: String {
        switch self {
        case .invalidArguments(let msg): return msg
        case .storeError(let msg): return msg
        }
    }
}

func writeStderr(_ message: String) {
    if let data = "\(message)\n".data(using: .utf8) {
        FileHandle.standardError.write(data)
    }
}

func readStdinString() -> String {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    return String(data: data, encoding: .utf8) ?? ""
}

func defaultStoreURL() -> URL {
    let envPath = ProcessInfo.processInfo.environment["CLIPSHELF_STORE"]
    if let envPath = envPath, !envPath.isEmpty {
        return URL(fileURLWithPath: envPath)
    }
    return URL(fileURLWithPath: "clipshelf_history.json")
}

func loadOrCreateStore(at url: URL) throws -> ClipStore {
    if FileManager.default.fileExists(atPath: url.path) {
        return try ClipStore.load(from: url)
    }
    return ClipStore()
}

func printUsage() {
    print("""
    clipshelf \(ClipShelfVersion.current) — Cross-platform clipboard history indexer & secret redactor

    Usage:
      clipshelf-cli add <text|--stdin> [--store FILE] [--tag TAG]... [--source NAME] [--pin]
      clipshelf-cli list [--store FILE] [--tag TAG] [--pinned] [--limit N]
      clipshelf-cli search <query> [--store FILE] [--limit N]
      clipshelf-cli pin <id> [--store FILE]
      clipshelf-cli unpin <id> [--store FILE]
      clipshelf-cli tag <id> <tag>... [--store FILE]
      clipshelf-cli prune --ttl-days N [--store FILE] [--include-pinned]
      clipshelf-cli export [--store FILE] [--format json|markdown] [--output FILE]
      clipshelf-cli redact [--text TEXT | --stdin]
      clipshelf-cli version
      clipshelf-cli help
    """)
}

func parseOptionValue(_ args: [String], at index: inout Int, flag: String) throws -> String {
    index += 1
    guard index < args.count else {
        throw CLIError.invalidArguments("Missing value for \(flag)")
    }
    return args[index]
}

func formatClipLine(_ item: ClipItem) -> String {
    let pin = item.isPinned ? "[PIN] " : ""
    let preview = item.content.replacingOccurrences(of: "\n", with: " ")
    let clipped = preview.count > 72 ? String(preview.prefix(69)) + "..." : preview
    let tagPart = item.tags.isEmpty ? "" : " #\(item.tags.joined(separator: " #"))"
    return "\(item.id)  \(pin)\(clipped)\(tagPart)"
}

func runAdd(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var tags: [String] = []
    var source: String?
    var pinned = false
    var useStdin = false
    var positional: [String] = []

    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        case "--tag": tags.append(try parseOptionValue(args, at: &i, flag: "--tag"))
        case "--source": source = try parseOptionValue(args, at: &i, flag: "--source")
        case "--pin": pinned = true
        case "--stdin": useStdin = true
        default: positional.append(args[i])
        }
        i += 1
    }

    let rawText = useStdin ? readStdinString() : positional.joined(separator: " ")
    guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw CLIError.invalidArguments("Provide clip text or --stdin.")
    }

    let store = try loadOrCreateStore(at: storeURL)
    let result = try store.add(content: rawText, source: source, tags: tags, isPinned: pinned)
    try store.save(to: storeURL)

    let status = result.deduplicated ? "updated existing" : "stored"
    print("\(status) \(result.item.id) (fingerprint=\(result.item.fingerprint), redactions=\(result.item.redactionCount))")
    return 0
}

func runList(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var filter = ClipFilter()
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        case "--tag": filter.tag = try parseOptionValue(args, at: &i, flag: "--tag")
        case "--pinned": filter.pinnedOnly = true
        case "--limit":
            let raw = try parseOptionValue(args, at: &i, flag: "--limit")
            guard let parsed = Int(raw), parsed >= 0 else {
                throw CLIError.invalidArguments("Invalid --limit value: \(raw)")
            }
            filter.limit = parsed
        default:
            throw CLIError.invalidArguments("Unknown option for list: \(args[i])")
        }
        i += 1
    }

    let store = try loadOrCreateStore(at: storeURL)
    let items = store.list(filter: filter)
    if items.isEmpty {
        print("No clipboard items found.")
    } else {
        for item in items {
            print(formatClipLine(item))
        }
    }
    return 0
}

func runSearch(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var limit: Int?
    var terms: [String] = []
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        case "--limit":
            let raw = try parseOptionValue(args, at: &i, flag: "--limit")
            guard let parsed = Int(raw), parsed >= 0 else {
                throw CLIError.invalidArguments("Invalid --limit value: \(raw)")
            }
            limit = parsed
        default:
            terms.append(args[i])
        }
        i += 1
    }

    let query = terms.joined(separator: " ")
    let store = try loadOrCreateStore(at: storeURL)
    let results = SearchEngine().search(query: query, in: store.items, limit: limit)
    if results.isEmpty {
        print("No matching clipboard items.")
    } else {
        for match in results {
            print("[\(String(format: "%.1f", match.score))] \(formatClipLine(match.item))")
        }
    }
    return 0
}

func runTogglePin(_ args: [String], pinned: Bool) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var id: String?
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        default: id = args[i]
        }
        i += 1
    }
    guard let clipId = id else {
        throw CLIError.invalidArguments("Clip ID is required.")
    }
    let store = try loadOrCreateStore(at: storeURL)
    if pinned {
        try store.pin(id: clipId)
        print("Pinned \(clipId)")
    } else {
        try store.unpin(id: clipId)
        print("Unpinned \(clipId)")
    }
    try store.save(to: storeURL)
    return 0
}

func runTag(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var positional: [String] = []
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        default: positional.append(args[i])
        }
        i += 1
    }
    guard positional.count >= 2 else {
        throw CLIError.invalidArguments("Usage: clipshelf-cli tag <id> <tag>...")
    }
    let id = positional[0]
    let tags = Array(positional.dropFirst())
    let store = try loadOrCreateStore(at: storeURL)
    let updated = try store.addTags(tags, to: id)
    try store.save(to: storeURL)
    print("Updated tags for \(id): \(updated.tags.joined(separator: ", "))")
    return 0
}

func runPrune(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var ttlDays: Double?
    var keepPinned = true
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        case "--ttl-days":
            let raw = try parseOptionValue(args, at: &i, flag: "--ttl-days")
            guard let parsed = Double(raw), parsed >= 0 else {
                throw CLIError.invalidArguments("Invalid --ttl-days value: \(raw)")
            }
            ttlDays = parsed
        case "--include-pinned": keepPinned = false
        default:
            throw CLIError.invalidArguments("Unknown option for prune: \(args[i])")
        }
        i += 1
    }
    guard let days = ttlDays else {
        throw CLIError.invalidArguments("prune requires --ttl-days N")
    }
    let store = try loadOrCreateStore(at: storeURL)
    let removed = store.pruneExpired(ttlSeconds: days * 86_400, keepPinned: keepPinned)
    try store.save(to: storeURL)
    print("Pruned \(removed) expired item(s).")
    return 0
}

func runExport(_ args: [String]) throws -> Int32 {
    var storeURL = defaultStoreURL()
    var format: ExportFormat = .json
    var outputPath: String?
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--store": storeURL = URL(fileURLWithPath: try parseOptionValue(args, at: &i, flag: "--store"))
        case "--format":
            let raw = try parseOptionValue(args, at: &i, flag: "--format").lowercased()
            guard let parsed = ExportFormat(rawValue: raw) else {
                throw CLIError.invalidArguments("Unsupported format '\(raw)'. Use json or markdown.")
            }
            format = parsed
        case "--output": outputPath = try parseOptionValue(args, at: &i, flag: "--output")
        default:
            throw CLIError.invalidArguments("Unknown option for export: \(args[i])")
        }
        i += 1
    }

    let store = try loadOrCreateStore(at: storeURL)
    let rendered = try Exporter().export(items: store.list(), format: format)
    if let outputPath = outputPath {
        try Data((rendered + "\n").utf8).write(to: URL(fileURLWithPath: outputPath), options: .atomic)
        print("Exported \(store.items.count) item(s) to \(outputPath)")
    } else {
        print(rendered)
    }
    return 0
}

func runRedact(_ args: [String]) throws -> Int32 {
    var text: String?
    var useStdin = false
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--text": text = try parseOptionValue(args, at: &i, flag: "--text")
        case "--stdin": useStdin = true
        default:
            throw CLIError.invalidArguments("Unknown option for redact: \(args[i])")
        }
        i += 1
    }
    let input = useStdin ? readStdinString() : (text ?? readStdinString())
    let result = SecretRedactor().redact(input)
    print(result.redactedText)
    if result.hasSecrets {
        writeStderr("Redacted \(result.totalRedactions) secret(s): \(result.kinds.joined(separator: ", "))")
    }
    return 0
}

func dispatch(arguments: [String]) -> Int32 {
    guard let command = arguments.first else {
        printUsage()
        return 0
    }
    let rest = Array(arguments.dropFirst())
    do {
        switch command {
        case "help", "-h", "--help":
            printUsage()
            return 0
        case "version", "-v", "--version":
            print("clipshelf \(ClipShelfVersion.current)")
            return 0
        case "add": return try runAdd(rest)
        case "list": return try runList(rest)
        case "search": return try runSearch(rest)
        case "pin": return try runTogglePin(rest, pinned: true)
        case "unpin": return try runTogglePin(rest, pinned: false)
        case "tag": return try runTag(rest)
        case "prune": return try runPrune(rest)
        case "export": return try runExport(rest)
        case "redact": return try runRedact(rest)
        default:
            writeStderr("Unknown command: \(command). Run 'clipshelf-cli help' for usage.")
            return 2
        }
    } catch let error as CLIError {
        writeStderr("clipshelf error: \(error.description)")
        return 2
    } catch {
        writeStderr("clipshelf error: \(error)")
        return 1
    }
}

exit(dispatch(arguments: Array(CommandLine.arguments.dropFirst())))
