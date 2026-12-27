import Foundation
import XCTest
@testable import ClipShelfCore

final class ExporterTests: XCTestCase {
    func testJSONExportRoundTripsAndReRedactsSecrets() throws {
        let rawSecret = "AKIAIOSFODNN7EXAMPLE"
        let unsafeItem = ClipItem(
            id: "item-1",
            content: "AWS_KEY=\(rawSecret)",
            fingerprint: ContentHasher.fnv1a64Hex("AWS_KEY=\(rawSecret)"),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            source: "import",
            tags: ["cloud"],
            isPinned: true
        )

        let json = try Exporter().exportJSON(
            items: [unsafeItem],
            generatedAt: Date(timeIntervalSince1970: 1_700_000_500),
            ensureRedacted: true
        )
        XCTAssertFalse(json.contains(rawSecret))
        XCTAssertTrue(json.contains("[REDACTED:AWS_ACCESS_KEY]"))

        let decoded = try ClipDateCodec.makeDecoder().decode(StoreSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.items.count, 1)
        XCTAssertEqual(decoded.items[0].redactionCount, 1)
        XCTAssertEqual(decoded.items[0].redactionKinds, ["AWS_ACCESS_KEY"])
    }

    func testMarkdownExportIncludesMetadataAndReRedacts() {
        let fakeStripe = "sk_test_" + String(repeating: "Ab12", count: 6)
        let item = ClipItem(
            id: "clip-42",
            content: "stripe_key=\(fakeStripe)",
            fingerprint: ContentHasher.fnv1a64Hex("stripe_key=\(fakeStripe)"),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            source: "editor",
            tags: ["billing", "api"],
            isPinned: false
        )

        let markdown = Exporter().exportMarkdown(
            items: [item],
            title: "Team Snippets",
            generatedAt: Date(timeIntervalSince1970: 1_700_000_100),
            ensureRedacted: true
        )
        XCTAssertTrue(markdown.contains("# Team Snippets"))
        XCTAssertTrue(markdown.contains("`billing`, `api`"))
        XCTAssertTrue(markdown.contains("[REDACTED:STRIPE_KEY]"))
        XCTAssertFalse(markdown.contains(fakeStripe))
    }
}
