import XCTest
@testable import EnglishNova

@MainActor
final class AudioCenterTests: XCTestCase {
    func testSessionIsHeldWhilePlayingAndReleasedAfter() async throws {
        let center = AudioCenter.shared
        XCTAssertTrue(center.begin(.playback))
        XCTAssertEqual(center.mode, .playback)
        XCTAssertTrue(center.begin(.playback))   // a second sound at the same time
        center.end()
        XCTAssertEqual(center.mode, .playback)   // still held by the other sound
        center.end()
        try await Task.sleep(nanoseconds: 1_300_000_000)
        XCTAssertNil(center.mode)                // released so other audio can resume
    }

    func testExtraEndsNeverGoNegative() {
        let center = AudioCenter.shared
        center.end(); center.end()
        XCTAssertTrue(center.begin(.playback))
        center.end()
    }
}
