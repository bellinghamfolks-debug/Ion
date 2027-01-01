import XCTest
@testable import EnglishNova

/// What was said for one question is never heard again in another.
@MainActor
final class SpeechServiceTests: XCTestCase {
    func testWordsStayWithTheirQuestion() {
        let speech = SpeechService(), first = speech.open()
        speech.heard("I like tea", [], isOver: false, in: first)
        XCTAssertEqual(speech.transcript, "I like tea")
        // On to the next question, with the microphone never stopped.
        speech.resetTranscript()
        XCTAssertEqual(speech.state, .idle, "the microphone is closed")
        XCTAssertEqual(speech.transcript, "")
        speech.heard("I like tea and she works here", [], isOver: false, in: first)
        XCTAssertEqual(speech.transcript, "", "the old recording has nothing to say any more")

        let second = speech.open()
        speech.heard("I like tea", [], isOver: true, in: first)
        XCTAssertEqual(speech.state, .listening, "and its end doesn't end the new one")
        speech.heard("She works here", [], isOver: false, in: second)
        XCTAssertEqual(speech.transcript, "She works here")
    }

    func testStoppingKeepsWhatWasSaid() {
        let speech = SpeechService(), recording = speech.open()
        speech.heard("Good morning", [], isOver: false, in: recording)
        speech.stop()
        XCTAssertEqual(speech.state, .idle)
        XCTAssertEqual(speech.transcript, "Good morning")
        speech.heard(nil, [], isOver: true, in: recording)
        XCTAssertEqual(speech.transcript, "Good morning")
    }

    func testARecordingThatEndsByItselfIsOver() {
        let speech = SpeechService(), recording = speech.open()
        speech.heard("Hello", [], isOver: true, in: recording)
        XCTAssertEqual(speech.state, .idle)
        XCTAssertEqual(speech.transcript, "Hello")
    }
}
