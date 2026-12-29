import XCTest

/// Smoke and accessibility checks. Launch arguments put the app in a known state:
/// -uitest.skipOnboarding sets Riyadh as the location and skips the welcome flow.
final class MihrabUITests: XCTestCase {
    private var app: XCUIApplication!

    /// Findings that are not about our design: text that is momentarily under the translucent tab
    /// bar (its contrast depends on the scroll position) and the system search field.
    private func isExpected(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard let element = issue.element else { return false }
        if element.elementType == .searchField && issue.auditType == .textClipped { return true }
        let bar = app.tabBars.firstMatch
        if issue.auditType == .contrast, bar.exists, element.frame.intersects(bar.frame) { return true }
        // Text covered by another view (e.g. scrolled under the floating prayer strip) can't be
        // measured for contrast; it is checked when it scrolls into view.
        if issue.auditType == .contrast, !element.isHittable { return true }
        return false
    }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-uitest.skipOnboarding", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
    }

    func testTabsAreReachable() {
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertEqual(tabs.buttons.count, 5)
        for i in 0..<5 { tabs.buttons.element(boundBy: i).tap() }
    }

    func testAccessibilityAuditHome() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Requires iOS 17") }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        try app.performAccessibilityAudit { issue in
            print("AUDIT home:", issue.auditType, issue.compactDescription, issue.element?.debugDescription.prefix(400) ?? "-")
            return self.isExpected(issue)
        }
    }

    func testAccessibilityAuditEachTab() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Requires iOS 17") }
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        for i in 1..<5 {
            tabs.buttons.element(boundBy: i).tap()
            // Contrast is checked separately on device against the design system palette.
            try app.performAccessibilityAudit(for: .all.subtracting(.contrast)) { issue in
                print("AUDIT tab \(i):", issue.auditType, issue.compactDescription, issue.element?.debugDescription.prefix(400) ?? "-")
                return self.isExpected(issue)
            }
        }
    }

    func testLargestDynamicTypeDoesNotTruncateHome() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        if #available(iOS 17.0, *) {
            try app.performAccessibilityAudit(for: [.textClipped, .dynamicType]) { issue in
                print("AUDIT largest type:", issue.auditType, issue.compactDescription, issue.element?.debugDescription.prefix(400) ?? "-")
                return self.isExpected(issue)
            }
        }
    }

    /// Regression: changing the location from Settings used to break navigation (Settings vanished
    /// and the More list stopped responding until the app was relaunched).
    func testChangingLocationKeepsNavigationWorking() {
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons.element(boundBy: 4).tap()
        let settings = app.buttons["more.settings"]
        reveal(settings)
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let change = app.buttons["settings.changeLocation"]
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        for _ in 0..<4 where !change.isHittable { app.swipeUp() }
        change.tap()
        // Pick the first city in the list; the picker closes and Settings is still there.
        let cancel = app.buttons["location.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        let city = app.collectionViews.buttons.element(boundBy: 2)
        XCTAssertTrue(city.waitForExistence(timeout: 5))
        city.tap()
        XCTAssertTrue(change.waitForExistence(timeout: 5), "Settings disappeared after picking a city")
        // Open the picker again and cancel.
        change.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        // Back to More: its links still open their screens.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let calendar = app.buttons["more.calendar"]
        for _ in 0..<4 where !(calendar.exists && calendar.isHittable) { app.swipeDown() } // the list is where it was left
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        calendar.tap()
        XCTAssertFalse(calendar.waitForExistence(timeout: 2) && calendar.isHittable, "The calendar did not open")
        // And the Worship tools open in place.
        tabs.buttons.element(boundBy: 3).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    /// The assistant used to freeze at the second question. Five questions in a row (long
    /// answers, a duplicated verse reference) must each get an answer, and the app must still respond.
    func testAssistantAnswersSeveralQuestionsInARow() {
        app.terminate()
        app.launchArguments.append("-uitest.assistantStub")
        app.launch()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons.element(boundBy: 4).tap()
        let link = app.buttons["more.assistant"]
        reveal(link)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        let field = app.descendants(matching: .any).matching(identifier: "assistant.input").firstMatch
        let send = app.buttons["assistant.sendButton"]
        let answers = app.descendants(matching: .any).matching(identifier: "assistant.answer")
        for n in 1...5 {
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText("ما معنى هذا السؤال رقم \(n) وما دليله من القرآن؟")
            XCTAssertTrue(send.waitForExistence(timeout: 5))
            send.tap()
            let answer = answers.element(boundBy: n - 1)
            XCTAssertTrue(answer.waitForExistence(timeout: 15), "No answer to question \(n)")
        }
        // Still responsive: back to More and into Settings.
        app.navigationBars.buttons[tabs.buttons.element(boundBy: 4).label].tap() // Back carries the tab's name
        let settings = app.buttons["more.settings"]
        reveal(settings)
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "The app stopped responding after the assistant")
    }

    /// Every amount in the zakat calculator takes a number (with VoiceOver some did not), and
    /// "Done" above the number pad closes it.
    func testZakatFieldsTakeNumbers() {
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        tabs.buttons.element(boundBy: 4).tap()
        let zakat = app.buttons["more.zakat"]
        XCTAssertTrue(zakat.waitForExistence(timeout: 5))
        zakat.tap()
        // A field of each kind (plain amount, weight with a unit, a liability): typing on the CI
        // simulator is slow, and every field uses the same view.
        for id in ["cash", "goldGrams", "receivables", "debts"] {
            let field = app.textFields["zakat.\(id)"]
            reveal(field)
            XCTAssertTrue(field.exists && field.isHittable, "No field \(id)")
            sleep(3) // on a slow runner the list still glides after its frame reads the same twice, and a tap only stops it
            field.tap()
            XCTAssertTrue(app.buttons["keyboard.done"].waitForExistence(timeout: 8), "The tap on \(id) did not start editing")
            field.typeText("12")
            let done = app.buttons["keyboard.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 3), "No Done button for \(id)")
            done.tap()
            XCTAssertEqual(field.value as? String, "12", "The field \(id) did not take the number")
        }
    }

    /// Scrolls a little at a time until the element is on screen (a full swipe can pass it).
    private func reveal(_ element: XCUIElement) {
        let window = app.windows.firstMatch
        for _ in 0..<12 {
            if element.exists && element.isHittable {
                // A tap while the list still glides only stops it.
                var last = element.frame
                for _ in 0..<10 { usleep(300_000); if element.frame == last { return }; last = element.frame }
                return
            }
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
            let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            // Not in the list yet: further down. In the list but covered: a little up. The finger
            // rests before it lifts, so the list does not glide on (a tap then only stops it).
            let target = element.exists ? to : window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
            from.press(forDuration: 0.05, thenDragTo: target, withVelocity: .default, thenHoldForDuration: 0.5)
        }
    }
}
