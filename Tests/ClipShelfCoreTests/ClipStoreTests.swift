import Foundation
import XCTest
@testable import ClipShelfCore

final class ClipStoreTests: XCTestCase {
    func testFNV1aHashIsDeterministicAndFixedLength() {
        let first = ContentHasher.fnv1a64Hex("hello clipshelf")
        let second = ContentHasher.fnv1a64Hex("hello clipshelf")
        let other = ContentHasher.fnv1a64Hex("hello world")

        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, other)
        XCTAssertEqual(first.count, 16)
    }

    func testAddRedactsAndDeduplicatesWithTagMerge() throws {
        let store = ClipStore()
        let t1 = Date(timeIntervalSince1970: 1_700_000_000)
        let t2 = Date(timeIntervalSince1970: 1_700_000_120)
        let token = "ghp_" + String(repeating: "A1b2", count: 9)

        let first = try store.add(
            content: "export GITHUB_TOKEN=\(token)",
            source: "terminal",
            tags: ["Auth", "cli"],
            now: t1
        )
        XCTAssertFalse(first.deduplicated)
        XCTAssertEqual(first.item.redactionCount, 1)
        XCTAssertFalse(first.item.content.contains(token))

        let duplicate = try store.add(
            content: "  export GITHUB_TOKEN=\(token)  ",
            source: "terminal",
            tags: ["CLI", "work"],
            isPinned: true,
            now: t2
        )
        XCTAssertTrue(duplicate.deduplicated)
        XCTAssertEqual(store.items.count, 1)
        XCTAssertEqual(duplicate.item.tags, ["auth", "cli", "work"])
        XCTAssertTrue(duplicate.item.isPinned)
        XCTAssertEqual(duplicate.item.updatedAt, t2)
    }

    func testPruneRespectsPinnedItems() throws {
        let store = ClipStore()
        let now = Date(timeIntervalSince1970: 1_700_100_000)
        let old = now.addingTimeInterval(-10 * 86_400)

        let oldPinned = try store.add(content: "pinned note", isPinned: true, now: old).item
        _ = try store.add(content: "expired note", isPinned: false, now: old)
        let fresh = try store.add(content: "fresh note", isPinned: false, now: now).item

        let removed = store.pruneExpired(ttlSeconds: 3 * 86_400, now: now, keepPinned: true)
        XCTAssertEqual(removed, 1)
        XCTAssertEqual(store.items.count, 2)
        XCTAssertNotNil(store.item(id: oldPinned.id))
        XCTAssertNotNil(store.item(id: fresh.id))

        let removedAll = store.pruneExpired(ttlSeconds: 3 * 86_400, now: now, keepPinned: false)
        XCTAssertEqual(removedAll, 1)
        XCTAssertEqual(store.items.count, 1)
    }

    func testFuzzySearchMatchesExactAndMinorTypos() throws {
        let store = ClipStore()
        _ = try store.add(content: "docker compose up --build", tags: ["devops", "containers"])
        _ = try store.add(content: "kubectl get pods -n production", tags: ["kubernetes"])
        _ = try store.add(content: "SELECT count(*) FROM invoices;", tags: ["sql"])

        let engine = SearchEngine()
        let exact = engine.search(query: "docker", in: store.items)
        XCTAssertEqual(exact.count, 1)
        XCTAssertTrue(exact[0].item.content.contains("docker"))

        let fuzzy = engine.search(query: "kubernets", in: store.items)
        XCTAssertEqual(fuzzy.count, 1)
        XCTAssertTrue(fuzzy[0].item.content.contains("kubectl"))
    }

    func testSaveAndLoadRoundTrip() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipshelf-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = ClipStore()
        let added = try store.add(
            content: "git status --short",
            source: "shell",
            tags: ["git"],
            isPinned: true,
            now: Date(timeIntervalSince1970: 1_700_000_000)
        ).item
        try store.save(to: tempURL)

        let reloaded = try ClipStore.load(from: tempURL)
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items[0].id, added.id)
        XCTAssertEqual(reloaded.items[0].tags, ["git"])
        XCTAssertTrue(reloaded.items[0].isPinned)
    }
}
