import XCTest

/// Takes the pictures of the user guide from the real app, in Arabic and in English, with an example learner.
/// Fifty-two of them, last taken for version 3.7. Runs by itself when this file changes (englishnova-guide-pictures.yml). Nothing is sent to the server.
final class GuideScreenshots: XCTestCase {
    private struct Picture {
        let name: String
        let tab: Int
        /// Identifiers to go through, one inside the other.
        var path: [String] = []
    }

    private let pictures: [Picture] = [
        .init(name: "today", tab: 0),
        .init(name: "step", tab: 0, path: ["today.start"]),
        .init(name: "week", tab: 3, path: ["me.settings", "settings.week"]),
        .init(name: "progress", tab: 3, path: ["me.progress"]),
        .init(name: "practice", tab: 2),
        .init(name: "lessons", tab: 1),
        .init(name: "question", tab: 1, path: ["path.lesson.a2-x-u1-l4", "lesson.next"]),
        .init(name: "grammar", tab: 2, path: ["door.grammar", "practice.grammar-all", "practice.grammar-course"]),
        .init(name: "review", tab: 3, path: ["me.review"]),
        .init(name: "speaking", tab: 2, path: ["door.speaking", "practice.repeat", "practice.shadowing"]),
        .init(name: "writing", tab: 2, path: ["door.writing", "practice.sentences"]),
        .init(name: "tests", tab: 2, path: ["door.tests"]),
        .init(name: "skills", tab: 3, path: ["me.progress", "progress.skills"]),
        .init(name: "board", tab: 3, path: ["me.progress", "progress.board"]),
        .init(name: "road", tab: 3, path: ["me.progress", "progress.road"]),
        .init(name: "talk", tab: 2, path: ["door.talk"]),
        .init(name: "call", tab: 2, path: ["door.talk", "practice.live-call"]),
        .init(name: "coach", tab: 0, path: ["today.coach"]),
        .init(name: "games", tab: 2, path: ["door.games", "practice.games"]),
        .init(name: "library", tab: 2, path: ["door.listening", "practice.library"]),
        .init(name: "audio", tab: 2, path: ["door.listening", "practice.audio-lessons"]),
        .init(name: "sounds", tab: 2, path: ["door.speaking", "practice.hard-sounds", "practice.sounds"]),
        .init(name: "careers", tab: 2, path: ["door.grammar", "practice.careers"]),
        .init(name: "friends", tab: 3, path: ["me.friends"]),
        .init(name: "privacy", tab: 3, path: ["me.settings", "settings.privacy"])
    ]

    func testArabicPictures() { takeAll("ar") }
    func testEnglishPictures() { takeAll("en") }

    private func takeAll(_ language: String) {
        continueAfterFailure = true
        let app = open(language, new: true)
        // Welcome, goal, level, then how much time.
        for _ in 0..<3 { app.buttons["onboarding.next"].firstMatch.waitAndTap() }
        keep(app, language, "start")
        for picture in pictures {
            let app = open(language, new: false)
            let tab = app.tabBars.buttons.element(boundBy: picture.tab)
            guard tab.waitForExistence(timeout: 25) else { XCTFail("no tabs for \(picture.name)"); continue }
            tab.tap()
            sleep(2)
            for step in picture.path {
                let target = app.descendants(matching: .any).matching(identifier: step).firstMatch
                var swipes = 0
                while !(target.waitForExistence(timeout: 2) && target.isHittable) && swipes < 8 { app.swipeUp(velocity: .slow); swipes += 1 }
                guard target.exists else { XCTFail("\(picture.name): no \(step)"); break }
                target.tap()
                sleep(2)
            }
            keep(app, language, picture.name)
        }
    }

    private func open(_ language: String, new: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = language == "ar" ? ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"] : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment = ["ENGLISHNOVA_GUIDE": language, "ENGLISHNOVA_UITEST": "1", "ENGLISHNOVA_UITEST_FREE": "1", "ENGLISHNOVA_UITEST_TOKEN": "guide"]
        if new { app.launchEnvironment["ENGLISHNOVA_GUIDE_NEW"] = "1" }
        app.launch()
        return app
    }

    private func keep(_ app: XCUIApplication, _ language: String, _ name: String) {
        sleep(1)
        let picture = XCTAttachment(screenshot: app.screenshot(), quality: .original)
        picture.name = "\(name)-\(language)"
        picture.lifetime = .keepAlways
        add(picture)
    }
}

private extension XCUIElement {
    func waitAndTap() {
        if waitForExistence(timeout: 15) { tap(); sleep(1) } else { XCTFail("missing \(self)") }
    }
}
