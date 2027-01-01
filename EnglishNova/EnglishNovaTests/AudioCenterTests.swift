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
        XCTAssertEqual(center.mode, .playback)   // not at once: the next sentence may follow
        // About a second later. A busy machine may wake the release late, so wait for it instead of guessing the moment.
        for _ in 0..<50 where center.mode != nil { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertNil(center.mode)                // released so other audio can resume
    }

    func testExtraEndsNeverGoNegative() {
        let center = AudioCenter.shared
        center.end(); center.end()
        XCTAssertTrue(center.begin(.playback))
        center.end()
    }
}
