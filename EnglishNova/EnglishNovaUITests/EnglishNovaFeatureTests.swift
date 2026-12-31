import XCTest

/// Walks through every feature of EnglishNova on a simulator, against the real
/// server, the way a learner would. Each step is recorded (screenshot + result)
/// and the run continues after a failure so one run shows everything broken.
/// A temporary account is created for the account-based features and deleted
/// at the end.
///
/// By default the run is free: the app refuses every request that costs money
/// and the steps that need one are skipped (and recorded as skipped). Only a
/// run started by hand with "paid" switched on plays them for real.
final class EnglishNovaFeatureTests: XCTestCase {
    private let app = XCUIApplication()
    private var report: [String] = []
    private let email = "ui-test-\(Int(Date().timeIntervalSince1970))@example.com"
    private let password = "Test12345a"
    private let paid = ProcessInfo.processInfo.environment["ENGLISHNOVA_PAID"] == "1"
    private var sessionToken: String?
    private let serverAPI = URL(string: "https://basir-convert-api-1045442243599.europe-west4.run.app/api/englishnova")!

    override func setUp() {
        continueAfterFailure = true
        app.launchArguments += ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launchEnvironment["ENGLISHNOVA_UITEST"] = "1"
        // Acts as an app with old content, to download and install the published one.
        app.launchEnvironment["ENGLISHNOVA_UITEST_OLD_CONTENT"] = "1"
        if !paid { app.launchEnvironment["ENGLISHNOVA_UITEST_FREE"] = "1" }
        addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            for title in ["سماح", "السماح", "Allow", "السماح أثناء استخدام التطبيق", "Allow While Using App", "موافق", "OK", "حسنًا"] {
                if alert.buttons[title].firstMatch.exists { alert.buttons[title].firstMatch.tap(); return true }
            }
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
            return true
        }
    }

    override func tearDown() {
        // Always remove the temporary account, even if a step stopped the run.
        deleteThroughServer()
        super.tearDown()
    }

    // MARK: - The whole journey

    func testEveryFeature() throws {
        app.launch()
        step("1 Onboarding") { onboarding() }
        step("2 Tabs") { visitTabs() }
        step("3 Lesson (signed out)") { playFirstLesson(expectCoach: false) }
        step("4 Create account") { createAccount() }
        step("5 Lesson signed in") { playFirstLesson(expectCoach: paid) }
        step("5b Every new screen opens") { newScreens() }
        step("5b2 Courses and the daily plan") { courses() }
        step("5b3 Search and course progress") { searchAndProgress() }
        step("5c Library: a full episode") { library() }
        step("5d Audio lesson") { audioLesson() }
        step("5e Friend group") { group() }
        paidStep("5f Today's news") { news() }
        paidStep("6 Coach analysis") { coachAnalysis() }
        paidStep("7 Live tutor call") { liveCall() }
        paidStep("8 Daily episode") { dailyEpisode() }
        paidStep("9 Interactive story") { story() }
        step("10 Audio games") { games() }
        step("10b Placement test") { placement() }
        step("11 Settings and voices") { settings() }
        step("12 Delete test account") { deleteAccount() }
        attachReport()
    }

    // MARK: - Steps

    private func onboarding() {
        tap("لنبدأ", timeout: 15)
        for _ in 0..<3 { tap("متابعة") }
        shot("onboarding-last")
        tap("ابدأ أول درس")
        dismissSystemAlerts()
        sleep(2)
        // The first lesson may open straight away: leave it for the lesson step.
        if btn("إغلاق").exists { btn("إغلاق").tap() }
        backToRoot()
        shot("after-onboarding")
    }

    private func visitTabs() {
        for tab in ["اليوم", "المسار", "المدرّس", "التدريب", "أنا"] {
            let button = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", tab)).firstMatch
            check(button.waitForExistence(timeout: 10), "tab \(tab) exists")
            button.tap()
            sleep(1)
            shot("tab-\(tab)")
        }
    }

    private func playFirstLesson(expectCoach: Bool) {
        openTab("المسار")
        let lesson = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'path.lesson.'")).firstMatch
        guard check(lesson.waitForExistence(timeout: 15), "a lesson is listed in the path") else { return }
        lesson.tap()
        var stalls = 0
        var last = ""
        for round in 0..<120 {
            if btn("إنهاء الدرس").exists { break }
            answerCurrentItem()
            if btn("تحقق").exists && btn("تحقق").isEnabled { btn("تحقق").tap() }
            if btn("التالي").waitForExistence(timeout: 2) { btn("التالي").tap() }
            let now = app.staticTexts.allElementsBoundByIndex.prefix(4).map(\.label).joined(separator: "|")
            stalls = now == last ? stalls + 1 : 0
            last = now
            if stalls >= 4 {
                record("STUCK in lesson at round \(round)")
                attachTree("lesson-stuck")
                shot("lesson-stuck")
                printTree("lesson-stuck")
                exitLesson()
                return
            }
        }
        shot("lesson-result")
        check(text("درجة الإتقان").exists || app.otherElements.matching(NSPredicate(format: "label CONTAINS %@", "درجة الإتقان")).firstMatch.exists ||
              btn("إنهاء الدرس").exists,
              "lesson reached its result")
        check(text("حُفظت نتيجتك تلقائيًا").waitForExistence(timeout: 5), "result saved automatically")
        let coach = text("رسالة من مدرّبك")
        check(coach.waitForExistence(timeout: 10), "coach card shown")
        if expectCoach {
            // The tip is written by the server: wait for it.
            let waited = waitUntil(timeout: 60) { !self.text("مدرّبك يكتب لك ملاحظة عن هذا الدرس…").exists }
            check(waited, "coach tip arrived")
            shot("lesson-coach-tip")
        }
        if app.buttons["إنهاء الدرس"].exists { app.buttons["إنهاء الدرس"].tap() }
        sleep(2)
        backToRoot()
    }

    private func answerCurrentItem() {
        if btn("lesson.speakType").exists { btn("lesson.speakType").tap() }
        let field = app.textFields.matching(NSPredicate(format: "identifier == %@ OR label == %@", "lesson.answer", "lesson.answer")).firstMatch.exists ? app.textFields.matching(NSPredicate(format: "identifier == %@ OR label == %@", "lesson.answer", "lesson.answer")).firstMatch : app.textViews.matching(NSPredicate(format: "identifier == %@ OR label == %@", "lesson.answer", "lesson.answer")).firstMatch
        if field.exists && (field.value as? String ?? "").isEmpty || field.exists && (field.value as? String) == field.placeholderValue {
            field.tap()
            field.typeText("hello")
            if app.keyboards.buttons.matching(NSPredicate(format: "label IN %@", ["Return", "return", "رجوع", "إدخال"])).firstMatch.exists { app.keyboards.buttons.matching(NSPredicate(format: "label IN %@", ["Return", "return", "رجوع", "إدخال"])).firstMatch.tap() }
        }
        let choice = app.buttons.matching(identifier: "lesson.choice").firstMatch
        if choice.exists && !(btn("تحقق").exists && btn("تحقق").isEnabled) { choice.tap() }
        let tokens = app.buttons.matching(identifier: "lesson.token")
        if tokens.count > 0 && !(btn("تحقق").isEnabled) {
            for index in 0..<tokens.count {
                let token = tokens.element(boundBy: index)
                if token.isEnabled { token.tap() }
            }
        }
        let menus = app.buttons.matching(identifier: "lesson.pairMenu")
        if menus.count > 0 && !(btn("تحقق").isEnabled) {
            for index in 0..<menus.count {
                // The menu before this one may still be closing.
                let menu = menus.element(boundBy: index)
                for _ in 0..<20 where !menu.isHittable { usleep(400_000) }
                guard menu.isHittable else { continue }
                menu.tap()
                let item = app.collectionViews.buttons.element(boundBy: index)
                if item.waitForExistence(timeout: 5) { item.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap() }
                sleep(1)
            }
        }
        for title in ["صح", "خطأ"] where app.buttons[title].exists && !(btn("تحقق").isEnabled) {
            app.buttons[title].tap()
            break
        }
    }

    private func createAccount() {
        // Typing into secure fields is unreliable in the simulator, so the
        // account is created through the real server API (the same endpoint the
        // form uses) and the app is relaunched with that session (DEBUG only).
        guard let token = registerThroughServer() else {
            check(false, "account created through server API")
            return
        }
        sessionToken = token
        record("ℹ️ account created through server API")
        app.terminate()
        app.launchEnvironment["ENGLISHNOVA_UITEST_TOKEN"] = token
        app.launch()
        openTab("أنا")
        let signedIn = waitUntil(timeout: 20) { self.text("UI Test").exists || self.text("المزامنة والملف الشخصي").exists || self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "المزامنة والملف الشخصي")).firstMatch.exists }
        check(signedIn, "app signed in with the new account")
        shot("account-signed-in")
        app.launchEnvironment.removeValue(forKey: "ENGLISHNOVA_UITEST_TOKEN")
        backToRoot()
    }

    private func registerThroughServer() -> String? {
        let body: [String: String] = ["email": email, "password": password, "displayName": "UI Test"]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: serverAPI.appendingPathComponent("auth/register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        request.timeoutInterval = 40
        let result = callServer(request)
        guard let json = result.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) else { return nil }
        return json["token"] as? String
    }

    /// Safety net: removes the temporary account if the UI deletion did not.
    private func deleteThroughServer() {
        guard let token = sessionToken else { return }
        var request = URLRequest(url: serverAPI.appendingPathComponent("me"))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        _ = callServer(request)
    }

    private func callServer(_ request: URLRequest) -> Data? {
        let done = expectation(description: request.url?.path ?? "server")
        var output: Data?
        var status = 0
        var failure = ""
        URLSession.shared.dataTask(with: request) { data, response, error in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            failure = error.map { " \($0.localizedDescription)" } ?? ""
            if (200..<300).contains(status) { output = data }
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 60)
        record("ℹ️ \(request.httpMethod ?? "") \(request.url?.path ?? "") → \(status)\(failure)")
        return output
    }

    /// Opens every screen added in 3.0 and checks it has content, not just a title.
    private func newScreens() {
        for name in ["مكتبة الاستماع", "دروس صوتية", "مسارات إضافية", "أصوات يصعب نطقها", "النبر والنغمة والكلام السريع", "ترديد في اللحظة نفسها", "دقيقة بلا توقف", "صوتي كل شهر"] {
            openTab("التدريب")
            tap(name, contains: true)
            check(waitUntil(timeout: 10) { self.app.staticTexts.count > 2 && !self.app.tabBars.buttons["التدريب"].isSelected || self.app.navigationBars.buttons.count > 0 }, "screen \(name) opened")
            sleep(1)
            shot("new-\(name)")
        }
        openTab("التدريب")
        tap("مسارات إضافية", contains: true)
        shot("tracks")
        for name in ["أين أنا بصدق", "شهاداتي", "مجموعات الأصدقاء", "مستوى كامل دون إنترنت"] {
            openTab("أنا")
            tap(name, contains: true)
            sleep(3)
            shot("new-\(name)")
            check(app.navigationBars.buttons.firstMatch.exists, "screen \(name) opened")
        }
        backToRoot()
    }

    private func courses() {
        for name in ["تعلّم الكتابة", "اكتب الجملة بنفسك", "مقالات بمستواك", "مواقف واقعية للاستماع", "مهمات تكلّم", "الأصوات الصعبة داخل الجمل"] {
            openTab("التدريب")
            tap(name, contains: true)
            sleep(2)
            shot("course-\(name)")
            // Open the first item too: each kind has its own screen.
            let first = app.collectionViews.cells.element(boundBy: name.hasPrefix("الأصوات") ? 0 : 1)
            if check(first.waitForExistence(timeout: 6), "\(name) lists its content") { first.tap() }
            sleep(2)
            shot("item-\(name)")
        }
        openTab("التدريب")
        tap("القواعد خطوة خطوة", contains: true)
        let lesson = app.collectionViews.cells.element(boundBy: 1)
        guard check(lesson.waitForExistence(timeout: 6), "grammar lessons are listed") else { return }
        lesson.tap()
        let answer = app.descendants(matching: .any)["produce.answer"].firstMatch
        if check(scrollTo(answer, maxSwipes: 25), "a written exercise exists") {
            answer.tap()
            answer.typeText("I dont know")
            btn("produce.check").tap()
            sleep(1)
            shot("produce-hint")
            check(btn("produce.reveal").exists, "a wrong answer gets a second try")
            btn("produce.reveal").tap()
            check(btn("produce.next").waitForExistence(timeout: 4), "the answer is shown with its reason")
            shot("produce-answer")
        }
        openTab("اليوم")
        let plan = btn("home.plan")
        if check(scrollTo(plan), "the full plan is on Today") { plan.tap() }
        check(btn("plan.next").waitForExistence(timeout: 20), "the plan is ready")
        shot("daily-plan")
        backToRoot()
    }

    /// Finds a rule, an article and a word through one box, then reads the course progress and badges.
    private func searchAndProgress() {
        openTab("المسار")
        tap("البحث في كل المحتوى", contains: true)
        let field = app.searchFields.firstMatch
        guard check(field.waitForExistence(timeout: 6), "the search box is there") else { return }
        field.tap()
        // Close enough to one rule for its group to come near the top, above the keyboard.
        field.typeText("present simple")
        // The heading adds how many of the matches are listed when there are more of them.
        let rule = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'قواعد'")).firstMatch
        check(rule.waitForExistence(timeout: 15) || scrollTo(rule), "search finds grammar rules")
        shot("search-everything")
        let result = app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'the present simple'")).firstMatch
        if check(result.waitForExistence(timeout: 6), "a result can be opened") { result.tap() }
        sleep(3)
        shot("search-result")
        backToRoot()
        openTab("أنا")
        tap("مهاراتي", contains: true)
        let courses = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'دوراتك في المستوى'")).firstMatch
        check(scrollTo(courses), "course progress is shown")
        shot("course-progress")
        backToRoot()
        openTab("أنا")
        tap("الإنجازات", contains: true)
        check(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'أول قاعدة تثبت'")).firstMatch.waitForExistence(timeout: 6), "course badges are listed")
        shot("badges")
        backToRoot()
    }

    private func library() {
        openTab("التدريب")
        tap("مكتبة الاستماع", contains: true)
        let episode = app.buttons.matching(NSPredicate(format: "label CONTAINS ' • A1 • '")).firstMatch
        guard check(scrollTo(episode), "an A1 episode is listed") else { return }
        episode.tap()
        // The first match can be a season or a book: open its first part.
        if !btn("library.play").waitForExistence(timeout: 4) {
            let part = app.buttons.matching(NSPredicate(format: "label CONTAINS '1. '")).firstMatch
            if check(scrollTo(part), "the series lists its parts") { part.tap() }
        }
        sleep(2)
        shot("episode")
        if check(btn("library.play").waitForExistence(timeout: 6), "play button exists") { btn("library.play").tap() }
        sleep(8)
        shot("episode-playing")
        backToRoot()
    }

    private func audioLesson() {
        openTab("التدريب")
        tap("دروس صوتية", contains: true)
        let lesson = app.buttons.matching(NSPredicate(format: "label CONTAINS ' كلمات'")).firstMatch
        guard check(scrollTo(lesson), "an audio lesson is listed") else { return }
        lesson.tap()
        check(btn("إنهاء").waitForExistence(timeout: 10), "audio lesson plays")
        sleep(5)
        shot("audio-lesson")
        if btn("إنهاء").exists { btn("إنهاء").tap() }
        backToRoot()
    }

    private func group() {
        openTab("أنا")
        tap("مجموعات الأصدقاء", contains: true)
        let field = app.textFields["اسم المجموعة"]
        guard check(scrollTo(field), "group name field") else { return }
        type(into: field, "UI test")
        tap("أنشئ مجموعة")
        check(waitUntil(timeout: 20) { self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "هدف الأسبوع المشترك")).firstMatch.exists
            || self.app.progressIndicators.matching(NSPredicate(format: "label CONTAINS %@", "هدف الأسبوع المشترك")).firstMatch.exists }, "group created with a shared goal")
        shot("group")
        backToRoot()
    }

    private func news() {
        openTab("التدريب")
        tap("مكتبة الاستماع", contains: true)
        tap("أخبار اليوم", contains: true)
        check(waitUntil(timeout: 90) { self.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'الأخبار من مصدر'")).firstMatch.exists }, "today's news loaded")
        shot("news")
        backToRoot()
    }

    private func coachAnalysis() {
        openTab("المدرّس")
        tap("تحليل مدرّبك وخطة أسبوعك", contains: true)
        let done = waitUntil(timeout: 90) {
            self.text("أين أنت الآن").exists || self.text("تعذّر التحليل الآن").exists
        }
        check(done && text("أين أنت الآن").exists, "coach analysis written")
        shot("coach-analysis")
        backToRoot()
    }

    private func liveCall() {
        openTab("المدرّس")
        tap("اتصل بمدرّسك الآن", contains: true)
        tap("ابدأ مع ", contains: true, timeout: 10)
        dismissSystemAlerts()
        let tutorSpoke = app.descendants(matching: .any).matching(identifier: "call.tutorLine").firstMatch
        check(tutorSpoke.waitForExistence(timeout: 60), "tutor greeted (transcript arrived)")
        var heardSpeaking = false
        _ = waitUntil(timeout: 25) {
            if self.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'يتحدث'")).firstMatch.exists { heardSpeaking = true }
            return heardSpeaking
        }
        check(heardSpeaking, "tutor's voice played (state became speaking)")
        shot("call-live")
        let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@", "اكتب رسالة للمدرّس", "اكتب رسالة للمدرّس")).firstMatch
        if check(field.waitForExistence(timeout: 5), "typed message field exists") {
            field.tap()
            field.typeText("Hello! Yesterday I go to the market.")
            tap("إرسال")
            let lines = app.descendants(matching: .any).matching(identifier: "call.tutorLine")
            let before = lines.count
            check(waitUntil(timeout: 45) { lines.count > before || self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'went'")).count > 0 },
                  "tutor answered the typed message")
        }
        shot("call-after-message")
        tap("إنهاء المكالمة")
        check(text("انتهت الحصة").waitForExistence(timeout: 40), "call ended cleanly")
        _ = text("ملخّص المكالمة").waitForExistence(timeout: 30)
        shot("call-summary")
        backToRoot()
    }

    private func dailyEpisode() {
        openTab("التدريب")
        tap("حلقتك اليومية", contains: true)
        tap("حضّر حلقة اليوم", timeout: 8)
        let quiz = text("اختبار سريع")
        check(quiz.waitForExistence(timeout: 120), "episode written with a quiz")
        shot("episode")
        let choice = app.buttons.matching(identifier: "episode.choice").firstMatch
        if choice.waitForExistence(timeout: 5) { choice.tap() }
        backToRoot()
    }

    private func story() {
        openTab("التدريب")
        tap("قصة تفاعلية", contains: true)
        tap("ابدأ القصة", timeout: 8)
        let choice = app.buttons.matching(identifier: "story.choice").firstMatch
        let ready = check(choice.waitForExistence(timeout: 90), "first scene with choices")
        shot("story-scene-1")
        if ready {
            choice.tap()
            check(text("المشهد 2").waitForExistence(timeout: 90), "second scene after a choice")
            shot("story-scene-2")
        }
        backToRoot()
    }

    private func games() {
        let titles = ["تحدّي اليوم", "التقط الكلمة", "قنبلة المعاني", "خمّن اللهجة", "الأصوات المتشابهة", "ذاكرة الأصوات", "المسابقة الكبرى"]
        for title in titles {
            openTab("التدريب")
            tap("ألعاب صوتية", contains: true)
            tap(title, contains: true, timeout: 8)
            var finished = false
            for _ in 0..<40 {
                if app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'حصلت على'")).count > 0 { finished = true; break }
                let choices = app.buttons.matching(identifier: "game.choice")
                if choices.firstMatch.waitForExistence(timeout: 12) {
                    // Memory rounds need every choice in order; tapping all enabled ones completes the round.
                    for index in 0..<choices.count {
                        let choice = choices.element(boundBy: index)
                        if choice.exists && choice.isEnabled { choice.tap() }
                        if btn("الجولة التالية").exists || btn("النتيجة").exists { break }
                    }
                }
                if btn("الجولة التالية").waitForExistence(timeout: 12) { btn("الجولة التالية").tap() }
                else if btn("النتيجة").exists { btn("النتيجة").tap() }
            }
            check(finished, "game \(title) played to the end")
            shot("game-\(title)")
            backToRoot()
        }
    }

    private func placement() {
        openTab("التدريب")
        tap("اختبار تحديد المستوى", contains: true, timeout: 8)
        // The simulator has no microphone input: run the multiple-choice and writing parts.
        let speaking = app.switches.matching(NSPredicate(format: "label CONTAINS %@", "قسم التحدّث")).firstMatch
        if speaking.waitForExistence(timeout: 6), (speaking.value as? String) == "1" { speaking.tap() }
        let writing = app.switches.matching(NSPredicate(format: "label CONTAINS %@", "قسم الكتابة")).firstMatch
        let writes = writing.exists && writing.isEnabled
        tap("ابدأ الاختبار", timeout: 8)
        var answered = 0
        let choice = app.buttons.matching(identifier: "placement.choice").firstMatch
        let dontKnow = app.buttons.matching(identifier: "placement.dontKnow").firstMatch
        while answered < 30, dontKnow.waitForExistence(timeout: 8) {
            let play = app.buttons.matching(identifier: "placement.play").firstMatch
            if play.exists, play.isEnabled { play.tap(); sleep(1) }
            // Alternate a first-choice answer and "I don't know" to exercise both.
            if answered % 2 == 0, choice.exists, choice.isEnabled {
                choice.tap()
                tap("التالي", timeout: 3)
            } else {
                dontKnow.tap()
            }
            answered += 1
        }
        check(answered >= 12 && answered <= 25, "adaptive test asked between 12 and 25 questions (\(answered))")
        if writes {
            let editor = app.textViews.firstMatch
            if check(editor.waitForExistence(timeout: 8), "writing part shown") {
                editor.tap()
                editor.typeText("My name is Sam. I live in Riyadh and I like reading books and playing football with my friends.")
                tap("سلّم الكتابة", timeout: 4)
            }
        }
        let result = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "مستواك المقترح")).firstMatch
        check(result.waitForExistence(timeout: 60), "placement result shown")
        check(text("حُفظت النتيجة تلقائيًا").waitForExistence(timeout: 10), "placement result saved automatically")
        shot("placement-result")
        let report = app.staticTexts.matching(NSPredicate(format: "label == %@", "تقرير مدرّبك")).firstMatch
        if paid, account.isEmpty == false {
            check(waitUntil(timeout: 60) { report.exists && !self.text("مدرّبك يكتب تقريرك…").exists }, "coach's placement report written")
            shot("placement-report")
        }
        let apply = app.buttons.matching(identifier: "placement.apply").firstMatch
        if scrollTo(apply) { apply.tap() }
        check(waitUntil(timeout: 10) { self.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "طُبّق المستوى")).firstMatch.exists },
              "placement level applied")
        backToRoot()
    }

    private var account: String { sessionToken ?? "" }

    private func settings() {
        openTab("أنا")
        tap("الإعدادات", contains: true)
        let arabic = app.switches.matching(NSPredicate(format: "identifier == %@ OR label == %@", "التعليمات بالعربية دائمًا", "التعليمات بالعربية دائمًا")).firstMatch
        if check(scrollTo(arabic), "Arabic instructions option exists") { arabic.tap(); arabic.tap() }
        let voices = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "الأصوات الطبيعية")).firstMatch
        if scrollTo(voices) { voices.tap() }
        let sample = btn("استمع إلى عيّنة")
        if check(scrollTo(sample), "natural voice settings shown") { sample.tap() }
        sleep(4)
        shot("voice-settings")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let updates = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "تحديث المحتوى")).firstMatch
        if check(scrollTo(updates), "content update link exists") {
            updates.tap()
            let checkButton = btn("التحقق من وجود تحديث")
            if check(checkButton.waitForExistence(timeout: 6) && checkButton.isEnabled, "content update button is enabled") {
                checkButton.tap()
                let download = btn("تنزيل التحديث")
                if check(download.waitForExistence(timeout: 30), "the published content is offered") {
                    shot("content-update")
                    download.tap()
                    let done = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "تم تثبيت الإصدار")).firstMatch
                    check(done.waitForExistence(timeout: 180), "the whole content is downloaded and installed")
                    shot("content-installed")
                    checkButton.tap()
                    check(waitUntil(timeout: 30) { self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "محتواك هو الأحدث")).firstMatch.exists },
                          "after the update the content is the latest")
                }
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        let privacy = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "التحكم في الخصوصية")).firstMatch
        if check(scrollTo(privacy), "privacy controls link exists") {
            privacy.tap()
            let memory = app.switches.matching(NSPredicate(format: "label CONTAINS %@", "المدرّس يتذكّر")).firstMatch
            check(memory.waitForExistence(timeout: 20), "privacy settings loaded from the server")
            shot("privacy")
            let report = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "التشخيص والدعم")).firstMatch
            if check(scrollTo(report), "diagnostics link exists") {
                report.tap()
                let send = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "أرسل تقرير التشخيص")).firstMatch
                if check(scrollTo(send), "send report button exists") {
                    send.tap()
                    check(waitUntil(timeout: 30) { self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "رمز التقرير")).firstMatch.exists },
                          "diagnostic report sent and numbered")
                    shot("diagnostics-sent")
                }
            }
        }
        backToRoot()
    }

    /// Scrolls the current list until the element is on screen and tappable.
    @discardableResult
    private func scrollTo(_ element: XCUIElement, maxSwipes: Int = 12) -> Bool {
        if element.waitForExistence(timeout: 4), element.isHittable { return true }
        for _ in 0..<maxSwipes {
            app.swipeUp()
            if element.exists && element.isHittable { return true }
        }
        return element.exists && element.isHittable
    }

    private func deleteAccount() {
        openTab("أنا")
        tap("حسابي", contains: true, timeout: 8)
        let delete = btn("حذف الحساب")
        if scrollTo(delete) { delete.tap() }
        // The confirmation sheet's button, not the one underneath it.
        let sheetButton = app.sheets.buttons.matching(NSPredicate(format: "label == %@", "حذف الحساب")).firstMatch
        if sheetButton.waitForExistence(timeout: 6) {
            sheetButton.tap()
        } else if let hittable = app.buttons.matching(NSPredicate(format: "label == %@", "حذف الحساب")).allElementsBoundByIndex.last(where: { $0.isHittable }) {
            hittable.tap()
        }
        check(text("تسجيل الدخول").waitForExistence(timeout: 20) || btn("تسجيل الدخول").exists,
              "test account deleted")
        shot("account-deleted")
    }

    // MARK: - Helpers

    /// The first button with exactly this label (SwiftUI can expose several elements per control).
    private func btn(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", label, label)).firstMatch
    }

    private func text(_ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func step(_ name: String, _ body: () -> Void) {
        XCTContext.runActivity(named: name) { _ in
            let failuresBefore = report.filter { $0.hasPrefix("FAIL") || $0.hasPrefix("STUCK") }.count
            body()
            let failuresAfter = report.filter { $0.hasPrefix("FAIL") || $0.hasPrefix("STUCK") }.count
            record(failuresAfter == failuresBefore ? "STEP OK   \(name)" : "STEP FAIL \(name)")
        }
    }

    /// A step that costs money: played only when the run was started with "paid" on.
    private func paidStep(_ name: String, _ body: () -> Void) {
        guard paid else { record("STEP SKIP \(name) (paid, not requested)"); return }
        step(name, body)
    }

    @discardableResult
    private func check(_ condition: Bool, _ what: String) -> Bool {
        record(condition ? "ok   \(what)" : "FAIL \(what)")
        if !condition { XCTFail(what); shot("fail-\(what)") }
        return condition
    }

    private func record(_ line: String) {
        report.append(line)
        print("[feature-test] \(line)")
    }

    private func tap(_ label: String, contains: Bool = false, timeout: TimeInterval = 6) {
        let predicate = contains ? NSPredicate(format: "label CONTAINS %@", label) : NSPredicate(format: "label == %@", label)
        let element = app.descendants(matching: .any).matching(predicate).matching(NSPredicate(format: "elementType IN %@",
            [XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.link.rawValue,
             XCUIElement.ElementType.other.rawValue])).firstMatch
        var found = element.waitForExistence(timeout: timeout)
        // Long lists load lazily: scroll down to look further before giving up.
        var swipes = 0
        while (!found || !element.isHittable) && swipes < 10 {
            app.swipeUp()
            swipes += 1
            found = element.waitForExistence(timeout: 1.5)
        }
        if found {
            element.tap()
        } else {
            record("FAIL could not find \(label)")
            attachTree("missing-\(label)")
            printTree("missing-\(label)")
            shot("missing-\(label)")
        }
    }

    private func type(into field: XCUIElement, _ text: String) {
        guard field.waitForExistence(timeout: 8) else {
            record("FAIL missing text field")
            printTree("missing-field")
            return
        }
        field.tap()
        field.typeText(text)
    }

    private func openTab(_ title: String) {
        backToRoot()
        let tab = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        if tab.waitForExistence(timeout: 8) { tab.tap() }
        // Tap twice to pop to the root of that tab.
        tab.tap()
        sleep(1)
    }

    private func backToRoot() {
        // Close any sheet or alert first (explanations, confirmations).
        for title in ["إغلاق", "أكمل الدرس", "إلغاء"] {
            let button = app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
            if button.exists && button.isHittable { button.tap(); sleep(1) }
        }
        for _ in 0..<6 {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            guard back.exists, back.isHittable, !back.label.isEmpty else { break }
            back.tap()
            sleep(1)
        }
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 3) else { break }
            for title in ["سماح", "السماح", "Allow", "السماح أثناء استخدام التطبيق", "Allow While Using App", "موافق", "OK"] where alert.buttons[title].firstMatch.exists {
                alert.buttons[title].firstMatch.tap()
                break
            }
            if alert.exists { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
        }
    }

    private func waitUntil(timeout: TimeInterval, _ condition: @escaping () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return condition()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Prints the visible screen's elements to the log (readable without the attachments).
    private func printTree(_ name: String) {
        let lines = app.debugDescription.split(separator: "\n").prefix(160)
        print("[feature-tree] ===== \(name) =====")
        lines.forEach { print("[feature-tree] \($0)") }
    }

    private func exitLesson() {
        let exit = app.buttons.matching(NSPredicate(format: "label == %@", "الخروج من الدرس")).firstMatch
        if exit.exists {
            exit.tap()
            let confirm = app.alerts.buttons.matching(NSPredicate(format: "label == %@", "خروج")).firstMatch
            if confirm.waitForExistence(timeout: 4) { confirm.tap() }
        }
        sleep(1)
        backToRoot()
    }

    private func attachTree(_ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = "tree-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachReport() {
        let attachment = XCTAttachment(string: report.joined(separator: "\n"))
        attachment.name = "feature-report"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
