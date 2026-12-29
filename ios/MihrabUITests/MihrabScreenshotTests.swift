import XCTest

/// Captures every main screen so the design can be reviewed from CI (run once in light and once
/// in dark appearance). Screenshots are attached to the result bundle and exported by the workflow.
final class MihrabScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private func launch(_ extra: [String] = [], skipLaunch: Bool = true, onboarding: Bool = false) {
        // SHOT_LANG (set as TEST_RUNNER_SHOT_LANG by the workflow) captures another interface language.
        let lang = ProcessInfo.processInfo.environment["SHOT_LANG"] ?? "ar"
        let locales = ["ar": "ar_SA", "en": "en_US", "ur": "ur_PK", "id": "id_ID", "tr": "tr_TR", "bn": "bn_BD", "fa": "fa_IR"]
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", locales[lang] ?? "ar_SA"] + extra
        if onboarding {
            // Argument-domain defaults win over what earlier runs saved.
            app.launchArguments += ["-onboarding.done", "NO"]
        } else {
            app.launchArguments.append("-uitest.skipOnboarding")
        }
        if skipLaunch { app.launchArguments.append("-uitest.skipLaunch") }
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tab(_ index: Int) {
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 15))
        tabs.buttons.element(boundBy: index).tap()
        sleep(2)
    }

    private func tapButton(containing text: String) -> Bool {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        guard button.waitForExistence(timeout: 6) else { return false }
        button.tap()
        sleep(2)
        return true
    }

    func test01_Launch() {
        launch(skipLaunch: false)
        usleep(700_000)
        shot("01-launch")
        sleep(3)
        shot("02-home")
        app.swipeUp()
        sleep(1)
        shot("03-home-scrolled")
        app.swipeUp()
        sleep(1)
        shot("04-home-scrolled-2")
    }

    func test02_Tabs() {
        launch()
        tab(1); shot("10-prayer")
        app.swipeUp(); sleep(1); shot("11-prayer-scrolled")
        tab(2); shot("20-quran")
        tab(3); shot("30-worship")
        app.swipeUp(); sleep(1); shot("31-worship-scrolled")
        tab(4); shot("40-more")
        app.swipeUp(); sleep(1)
        let about = app.buttons["more.about"]
        if about.waitForExistence(timeout: 5) {
            about.tap(); sleep(2); shot("41-about")
            app.swipeUp(); sleep(1); shot("42-about-contact")
        }
    }

    func test02b_ZakatAndAdhan() {
        launch()
        tab(4)
        let zakat = app.buttons["more.zakat"]
        if zakat.waitForExistence(timeout: 5) {
            zakat.tap(); sleep(6); shot("43-zakat")
            tab(4); tab(4) // tapping the current tab again returns to the More list
        }
        let alerts = app.buttons["more.notifications"]
        if alerts.waitForExistence(timeout: 5) {
            alerts.tap(); sleep(2); shot("44-adhan")
        }
        tab(3); sleep(1)
        app.swipeUp(); sleep(1); shot("45-duas")
        app.swipeUp(); sleep(1); shot("46-duas-more")
    }

    func test03_Reader() {
        launch()
        tab(2)
        if tapButton(containing: "البقرة") {
            sleep(2)
            shot("21-reader-surah")
            app.swipeUp(); sleep(1); shot("22-reader-scrolled")
        }
    }

    func test04_Misbaha() {
        launch()
        tab(3)
        if tapButton(containing: "المسبحة") {
            shot("32-misbaha")
            let window = app.windows.firstMatch
            for _ in 0..<7 { window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).tap(); usleep(250_000) }
            sleep(1)
            shot("33-misbaha-counted")
        }
    }

    func test05_Qibla() {
        launch(["-uitest.tour", "-uitest.heading", "236"])
        tab(4)
        if tapButton(containing: "القبلة") {
            sleep(2); shot("12-qibla")
            if tapButton(containing: "ثلاثية") { sleep(3); shot("13-kaaba") }
        }
    }

    func test07_Calendar() {
        launch()
        tab(4)
        if tapButton(containing: "التقويم") { shot("41-calendar") }
    }

    func test06_Onboarding() {
        launch(onboarding: true)
        sleep(3)
        shot("50-onboarding")
    }

    /// Every screen the app can open directly.
    private static let screens = ["home", "prayer", "quran", "worship", "more", "settings", "notifications", "prayerSettings", "monthly", "ramadan", "lastTen", "eid",
                   "zakat", "calendar", "hajj", "umrah", "tawaf", "sai", "travel", "khatma", "hifz", "recite", "meaning", "ask", "voice",
                   "hadith", "groups", "kids", "trackers", "stats", "about", "sources", "help", "diagnostics", "assistant", "adhkar", "page",
                   "quranSettings", "privacy", "terms", "misbaha", "qibla", "scan"]

    /// SHOT_ONLY limits the list ("settings,hajj"); SHOT_SHARD ("2/3") takes one part of it.
    private static var wanted: [String] {
        let env = ProcessInfo.processInfo.environment
        let only = env["SHOT_ONLY"].map { $0.split(separator: ",").map(String.init) }
        let shard = (env["SHOT_SHARD"] ?? "1/1").split(separator: "/").compactMap { Int($0) }
        return screens.enumerated().filter { i, name in (only?.contains(name) ?? true) && i % shard[1] == shard[0] - 1 }.map(\.element)
    }

    /// Goes to a screen of the running app (see `AppRouter.followTour`).
    private func visit(_ name: String) {
        let ask = "\(name) \(UUID().uuidString)"
        try? ask.write(toFile: "/tmp/mihrab-tour", atomically: true, encoding: .utf8)
        for _ in 0..<450 { // a busy runner can take more than 20 seconds
            if (try? String(contentsOfFile: "/tmp/mihrab-tour-shown", encoding: .utf8)) == ask { break }
            usleep(200_000)
        }
        sleep(1)
    }

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    func test08_AllScreens() {
        launch(["-uitest.tour", "-uitest.heading", "236"])
        sleep(3)
        for name in Self.wanted { visit(name); shot("s-\(name)") }
        guard ProcessInfo.processInfo.environment["SHOT_ONLY"] == nil else { return }
        visit("help")
        let topic = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "صامت")).firstMatch
        if topic.waitForExistence(timeout: 10) { topic.tap(); sleep(2) }
        shot("s-helpAnswer")
        visit("settings")
        let restore = app.buttons["settings.restoreDefaults"]
        for _ in 0..<12 where !(restore.exists && restore.isHittable) { app.swipeUp() }
        shot("s-settingsEnd")
        if restore.exists { restore.tap(); sleep(2); shot("s-alert"); app.alerts.buttons.firstMatch.tap(); sleep(1) }
        visit("settings")
        let place = app.buttons["settings.changeLocation"]
        // Clear of the bar at the top, which would take the tap.
        for _ in 0..<12 where !(place.exists && place.isHittable && place.frame.minY > 220) { app.swipeDown() }
        let cancel = app.buttons["location.cancel"]
        for _ in 0..<3 where place.exists && !cancel.exists { sleep(2); place.tap(); sleep(3) } // the first tap may only stop the list
        shot("s-picker")
        if cancel.exists { cancel.tap(); sleep(1) }
        launch(["-ui.simpleMode", "YES"])
        sleep(2)
        shot("s-simple")
    }

    /// Apple's accessibility audit on every screen: at the usual text size for descriptions, traits,
    /// touch areas, contrast and clipping, and at the largest size for clipping. Findings are
    /// attached as one table instead of failing, so the whole app is seen in one run.
    func test09_AuditAllScreens() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Requires iOS 17") }
        var rows: [String] = []
        let kinds: [(String, XCUIAccessibilityAuditType)] = [
            ("description", .sufficientElementDescription), ("trait", .trait), ("detection", .elementDetection), ("hitRegion", .hitRegion),
            ("clipped", .textClipped), ("dynamicType", .dynamicType), ("contrast", .contrast)]
        func audit(_ name: String, _ text: String, _ wanted: Set<String>) {
            for (kind, type) in kinds where wanted.contains(kind) {
                var found = 0, failure: String?
                do {
                    try app.performAccessibilityAudit(for: type) { issue in
                        found += 1
                        let e = issue.element, label = (e?.label ?? "").replacingOccurrences(of: "\n", with: " ").prefix(80)
                        let f = e?.frame ?? .zero
                        rows.append([name, text, kind, issue.compactDescription, "\(e?.elementType.rawValue ?? 0)", String(label),
                                     "\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))"].joined(separator: "\t"))
                        return true
                    }
                } catch { failure = error.localizedDescription }
                rows.append([name, text, kind, failure == nil ? "DONE" : "INCOMPLETE", "\(found)", failure ?? ""].joined(separator: "\t"))
            }
        }
        func attach(_ text: String, _ name: String) {
            let a = XCTAttachment(string: text)
            a.name = name
            a.lifetime = .keepAlways
            add(a)
        }
        launch(["-uitest.tour", "-uitest.heading", "236"])
        // The pictures come first: an audit changes the text size and can leave the screen before on show.
        for name in Self.wanted { visit(name); shot("a-\(name)") } // the contrast findings are checked against these
        for name in Self.wanted {
            visit(name)
            attach(app.debugDescription, "tree-\(name)") // what VoiceOver is given, in order
            audit(name, "usual", ["description", "trait", "detection", "hitRegion", "contrast"])
        }
        for name in Self.wanted { visit(name); audit(name, "usual", ["clipped"]) } // it tries the larger sizes by itself
        launch(["-uitest.tour", "-uitest.heading", "236"] + Self.largest)
        for name in Self.wanted { visit(name); shot("l-\(name)") }
        for name in Self.wanted { visit(name); audit(name, "largest", ["clipped"]) }
        attach(rows.joined(separator: "\n"), "audit")
    }
}
