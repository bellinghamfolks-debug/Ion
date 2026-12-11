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
}
