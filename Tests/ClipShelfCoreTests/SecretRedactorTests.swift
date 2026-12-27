import XCTest
@testable import ClipShelfCore

final class SecretRedactorTests: XCTestCase {
    private let redactor = SecretRedactor()

    func testRedactsAWSAccessAndSecretKeys() {
        let fakeAccessKey = "AKIAIOSFODNN7EXAMPLE"
        let fakeSecretKey = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
        let input = "aws_access_key_id=\(fakeAccessKey)\naws_secret_access_key=\(fakeSecretKey)"
        let result = redactor.redact(input)

        XCTAssertTrue(result.hasSecrets)
        XCTAssertFalse(result.redactedText.contains(fakeAccessKey))
        XCTAssertFalse(result.redactedText.contains(fakeSecretKey))
        XCTAssertTrue(result.redactedText.contains("[REDACTED:AWS_ACCESS_KEY]"))
        XCTAssertTrue(result.redactedText.contains("aws_secret_access_key=[REDACTED:AWS_SECRET_ACCESS_KEY]"))
    }

    func testRedactsGitHubOpenAIAndStripeTokens() {
        let ghToken = "ghp_" + String(repeating: "a1B2", count: 9)
        let ghPat = "github_pat_" + String(repeating: "z9", count: 12)
        let openAI = "sk-proj-" + String(repeating: "xYz1", count: 6)
        let stripe = "sk_live_" + String(repeating: "9aB8", count: 6)

        let input = "GH=\(ghToken) PAT=\(ghPat) OAI=\(openAI) STR=\(stripe)"
        let result = redactor.redact(input)

        XCTAssertFalse(result.redactedText.contains(ghToken))
        XCTAssertFalse(result.redactedText.contains(ghPat))
        XCTAssertFalse(result.redactedText.contains(openAI))
        XCTAssertFalse(result.redactedText.contains(stripe))
        XCTAssertEqual(result.totalRedactions, 4)
        XCTAssertTrue(result.kinds.contains("GITHUB_TOKEN"))
        XCTAssertTrue(result.kinds.contains("OPENAI_KEY"))
        XCTAssertTrue(result.kinds.contains("STRIPE_KEY"))
    }

    func testRedactsJWTBearerAndPEMPrivateKey() {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"
        let pem = "-----BEGIN PRIVATE KEY-----\nMIIBVQIBADANBgkqhkiG9w0\n-----END PRIVATE KEY-----"
        let input = "Authorization: Bearer \(jwt)\nAuthorization: Bearer myOpaqueToken_12345\n\(pem)"

        let result = redactor.redact(input)
        XCTAssertFalse(result.redactedText.contains(jwt))
        XCTAssertFalse(result.redactedText.contains("myOpaqueToken_12345"))
        XCTAssertFalse(result.redactedText.contains("MIIBVQIBADANBgkqhkiG9w0"))
        XCTAssertTrue(result.redactedText.contains("Bearer [REDACTED:JWT]"))
        XCTAssertTrue(result.redactedText.contains("Bearer [REDACTED:BEARER_TOKEN]"))
        XCTAssertTrue(result.redactedText.contains("[REDACTED:PEM_PRIVATE_KEY]"))
    }

    func testLeavesCleanTextUnchangedAndIsIdempotent() {
        let clean = "swift build --configuration release && swift test"
        let first = redactor.redact(clean)
        XCTAssertFalse(first.hasSecrets)
        XCTAssertEqual(first.redactedText, clean)

        let secret = "token=ghp_" + String(repeating: "c3D4", count: 9)
        let once = redactor.redact(secret)
        let twice = redactor.redact(once.redactedText)
        XCTAssertEqual(once.redactedText, twice.redactedText)
        XCTAssertFalse(twice.hasSecrets)
    }
}
