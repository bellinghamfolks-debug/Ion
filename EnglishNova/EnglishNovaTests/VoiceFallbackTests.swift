import AVFoundation
import XCTest
@testable import EnglishNova

/// Which voice is heard when the exact recording can't be had.
final class VoiceFallbackTests: XCTestCase {
    private func option(_ id: String, _ language: String, _ gender: AVSpeechSynthesisVoiceGender,
                        _ quality: AVSpeechSynthesisVoiceQuality = .default) -> TextToSpeechService.VoiceOption {
        .init(id: id, name: id, language: language, quality: quality, gender: gender)
    }

    func testNewClipsAreNotAskedForAgainAtOnceAfterAFailure() {
        XCTAssertEqual(NaturalVoiceStore.pause(after: "server-paused"), 600)
        XCTAssertEqual(NaturalVoiceStore.pause(after: "server-502"), 60)
        XCTAssertEqual(NaturalVoiceStore.pause(after: "network-error"), 30)
        for fine in ["prepared", "generated", "waiting", "no-account", "server-422", "server-429"] {
            XCTAssertNil(NaturalVoiceStore.pause(after: fine), fine)
        }
    }

    func testSlowReadingUsesTheNormalRecording() {
        XCTAssertEqual(NaturalVoiceStore.recordedStyle("slow", text: "Good morning"), "word")
        XCTAssertEqual(NaturalVoiceStore.recordedStyle("slow", text: "I would like a cup of tea."), "normal")
        XCTAssertEqual(NaturalVoiceStore.recordedStyle("dialogue", text: "Hi"), "dialogue")
        XCTAssertLessThan(NaturalVoiceStore.slowSpeed, 1)
    }

    func testTheRecordedStyleOfAShortSlowTextIsTheOneThatWasPrepared() {
        // Slow reading must ask for the same recording that normal reading asks for.
        for text in ["Hello", "Good morning", "I would like a cup of tea."] {
            XCTAssertEqual(NaturalVoiceStore.recordedStyle("slow", text: text), NaturalVoicePreferences.style(for: text, rate: 0.45), text)
        }
    }

    func testAManStaysAManAndTwoSpeakersGetTwoVoices() {
        let phone = [option("a-woman", "en-US", .female), option("b-woman", "en-US", .female),
                     option("c-man", "en-US", .male), option("d-british-man", "en-GB", .male)]
        XCTAssertEqual(TextToSpeechService.stand(in: phone, for: "us-male")?.id, "c-man")
        XCTAssertEqual(TextToSpeechService.stand(in: phone, for: "uk-male")?.id, "d-british-man")
        let woman = TextToSpeechService.stand(in: phone, for: "us-female")?.id
        XCTAssertNotEqual(woman, TextToSpeechService.stand(in: phone, for: "young-female")?.id)
        XCTAssertNil(TextToSpeechService.stand(in: [], for: "us-male"))
    }

    func testAClearVoiceWinsOverARoboticOneInTheRightAccent() {
        let phone = [option("robot", "en-GB", .male), option("clear", "en-US", .male, .enhanced)]
        XCTAssertEqual(TextToSpeechService.stand(in: phone, for: "uk-male")?.id, "clear")
    }

    func testAPausedServerIsExplainedAsSuch() {
        XCTAssertNotEqual(LiveTutorCall.errorText("ai_paused"), LiveTutorCall.errorText("live_failed"))
    }
}
