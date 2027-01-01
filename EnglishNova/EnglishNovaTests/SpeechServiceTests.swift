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

    func testAMisheardSentenceIsMarkedAsHeard() throws {
        let lessons = try BundledContentLoader().loadCatalog().levels.flatMap(\.units).flatMap(\.lessons).flatMap(\.exercises)
        let spoken = try XCTUnwrap(lessons.first { $0.type == .speak }), written = try XCTUnwrap(lessons.first { $0.type.isGraded && $0.type != .speak })
        XCTAssertEqual(LessonMistakeFactory.make(lessonID: "l", source: "s", exercise: spoken, response: "x").spoken, true)
        XCTAssertNil(LessonMistakeFactory.make(lessonID: "l", source: "s", exercise: written, response: "x").spoken)
    }

    func testANameIsSpelledByTheMachineAndNotByTheLearner() {
        XCTAssertEqual(SpokenNames.of("Hi, I am Omar. Sara is here on Monday, and I'm glad."), ["omar", "sara"])
        XCTAssertEqual(SpokenNames.of("Good morning. Welcome to London."), ["london"])
        XCTAssertEqual(SpokenNames.of("I speak English."), [])
        func report(_ target: String, _ heard: String) -> PronunciationReport {
            PronunciationAnalyzer.analyze(target: target, recognized: heard, accent: .american, duration: 3, segments: [])
        }
        XCTAssertTrue(report("Hi, I am Omar.", "hi I am rumor").needsPractice.isEmpty)
        XCTAssertTrue(report("Hello, this is Sara.", "hello this is Sarah").needsPractice.isEmpty)
        let missed = report("Hello, this is Sara.", "welcome this is Sarah")
        XCTAssertEqual(missed.needsPractice.map(\.expected), ["hello"])
        XCTAssertFalse(PronunciationAnalyzer.isHabit("hello", in: [missed]), "once proves nothing")
        XCTAssertTrue(PronunciationAnalyzer.isHabit("hello", in: [missed, report("Hello, I am Ali.", "yellow I am Ali")]))
    }

    func testAMisheardNameDoesNotMakeASentenceWrong() throws {
        let sentence = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.flatMap(\.units).flatMap(\.lessons).flatMap(\.exercises)
            .first { $0.type == .speak && $0.answer.contains("Abdullah") })
        XCTAssertTrue(sentence.isCorrect("hello I am Abdullah"))
        XCTAssertTrue(sentence.isCorrect("hello I am a dollar"), sentence.answer)
        XCTAssertFalse(sentence.isCorrect("hello Abdullah"), "the other words still count")
        XCTAssertFalse(sentence.isCorrect("good morning Sara"))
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
