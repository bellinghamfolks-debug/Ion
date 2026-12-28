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
        launch(["-uitest.heading", "236"])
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
                   "zakat", "calendar", "hajj", "umrah", "tawaf", "sai", "travel", "khatma", "hifz", "recite", "meaning", "ask", "scan", "voice",
                   "hadith", "groups", "kids", "trackers", "stats", "about", "sources", "help", "diagnostics", "assistant", "adhkar", "page",
                   "quranSettings", "privacy", "terms", "misbaha", "qibla"]

    /// SHOT_ONLY limits the list ("settings,hajj").
    func test08_AllScreens() {
        let all = Self.screens
        let only = ProcessInfo.processInfo.environment["SHOT_ONLY"].map { $0.split(separator: ",").map(String.init) }
        for name in all where only?.contains(name) ?? true {
            launch(["-uitest.open", name, "-uitest.heading", "236"])
            sleep(4)
            shot("s-\(name)")
        }
        if only?.contains("simple") ?? true {
            launch(["-ui.simpleMode", "YES"])
            sleep(3)
            shot("s-simple")
        }
        if only?.contains("large") ?? true {
            for name in ["home", "settings", "prayer"] {
                launch(["-uitest.open", name, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
                sleep(3)
                shot("s-large-\(name)")
            }
        }
    }

    /// Apple's accessibility audit on every screen: at the usual text size for descriptions, traits,
    /// touch areas, contrast and clipping, and at the largest size for clipping. Findings are
    /// attached as one table instead of failing, so the whole app is seen in one run.
    func test09_AuditAllScreens() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Requires iOS 17") }
        let only = ProcessInfo.processInfo.environment["SHOT_ONLY"].map { $0.split(separator: ",").map(String.init) }
        var rows = ["screen\ttext\ttype\tfinding\telement\tlabel\tframe"]
        func audit(_ name: String, _ text: String, _ types: XCUIAccessibilityAuditType) {
            var found = 0
            do {
                try app.performAccessibilityAudit(for: types) { issue in
                    found += 1
                    let e = issue.element, label = (e?.label ?? "").replacingOccurrences(of: "\n", with: " ").prefix(80)
                    let f = e?.frame ?? .zero
                    let hidden = e.map { !$0.isHittable } ?? false
                    rows.append([name, text, "\(issue.auditType.rawValue)", issue.compactDescription, "\(e?.elementType.rawValue ?? 0)\(hidden ? " covered" : "")",
                                 String(label), "\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))"].joined(separator: "\t"))
                    return true
                }
            } catch { rows.append("\(name)\t\(text)\terror\t\(error.localizedDescription)") }
            rows.append("\(name)\t\(text)\tdone\t\(found)")
        }
        for name in Self.screens where only?.contains(name) ?? true {
            launch(["-uitest.open", name, "-uitest.heading", "236"])
            sleep(3)
            audit(name, "usual", .all)
            launch(["-uitest.open", name, "-uitest.heading", "236", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            sleep(3)
            audit(name, "largest", [.textClipped, .dynamicType])
            shot("l-\(name)")
        }
        let table = XCTAttachment(string: rows.joined(separator: "\n"))
        table.name = "audit"
        table.lifetime = .keepAlways
        add(table)
    }
}
