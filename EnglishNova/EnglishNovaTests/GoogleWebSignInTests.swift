import XCTest
@testable import EnglishNova

final class GoogleWebSignInTests: XCTestCase {
    func testTokenFromServerCallback() {
        let token = String(repeating: "a", count: 43)
        let url = URL(string: "englishnova://auth/google?token=\(token)")!
        XCTAssertEqual(GoogleWebSignInOutcome.parse(url), .token(token))
    }

    func testCancelAndErrorsFromServerCallback() {
        XCTAssertEqual(GoogleWebSignInOutcome.parse(URL(string: "englishnova://auth/google?error=cancelled")!), .cancelled)
        XCTAssertEqual(GoogleWebSignInOutcome.parse(URL(string: "englishnova://auth/google?error=expired")!), .failed("expired"))
        XCTAssertEqual(GoogleWebSignInOutcome.parse(URL(string: "englishnova://auth/google?token=short")!), .failed("invalid_callback"))
        XCTAssertEqual(GoogleWebSignInOutcome.parse(URL(string: "https://evil.example/auth/google?token=\(String(repeating: "b", count: 40))")!),
                       .failed("invalid_callback"))
    }

    func testStartAddressIsUnderTheEnglishNovaNamespace() {
        let base = URL(string: "https://example.run.app/api/englishnova")!
        XCTAssertEqual(GoogleWebSignInOutcome.startURL(baseURL: base).absoluteString,
                       "https://example.run.app/api/englishnova/auth/google/start")
    }
}
