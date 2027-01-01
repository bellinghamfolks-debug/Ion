import SwiftUI

/// Call the teacher: choose who and what kind of class, talk, then get the full report.
struct LiveTutorCallView: View {
    /// When opened from a lesson, the teacher practises that lesson.
    var lesson: Lesson?
    /// Opened from another screen with the kind of call already chosen.
    var initialMode: CallMode?
    /// A situation written for this role-play (career lessons and the like); replaces the list of situations.
    var customScenario: String?
    /// Told when the call's report arrives, for screens that need the call done (a level's final project).
    var onReport: ((CallReport) -> Void)?

    @EnvironmentObject private var account: AccountService
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @StateObject private var call = LiveTutorCall()
    @StateObject private var sample = NarrationPlayer()
    @AppStorage("call.teacher") private var teacher: CallTeacher = .emma
    @AppStorage("call.minutes") private var minutes = 20
    @AppStorage("call.correction") private var correction = "important"
    @AppStorage("call.pace") private var pace = "auto"
    @AppStorage("call.arabic") private var arabicSupport = "auto"
    @AppStorage("call.homework") private var homework = ""
    @AppStorage("call.nextGoal") private var nextGoal = ""
    @State private var mode: CallMode = .class
    @State private var scenario: CallScenario = .cafe
    @State private var interview: CallInterview = .job
    @State private var typed = ""
    @State private var chosen = false
    @State private var saved = false

    var body: some View {
        Group {
            switch call.phase {
            case .idle: lobby
            case .connecting, .live, .ending: inCall
            case .ended: ended
            case .failed(let message): failed(message)
            }
        }
        .screenBackground()
        .diagnosticsScreen("Call")
        .navigationTitle(LE("اتصل بمدرّسك", "Call your tutor"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !chosen else { return }
            chosen = true
            if let initialMode { mode = initialMode } else if customScenario != nil { mode = .roleplay } else if lesson != nil { mode = .lesson }
        }
        .onDisappear {
            sample.stop()
            if call.phase == .live || call.phase == .connecting { call.hangUp() }
        }
        .onChange(of: call.phase) { _, phase in announce(phase) }
        .onChange(of: call.status) { _, status in
            if let status { AccessibilityNotification.Announcement(status).post() }
        }
        .onChange(of: call.summary) { _, report in if let report { keep(report); onReport?(report) } }
    }

    // MARK: - Before the call

    private var lobby: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(LE("حصة مباشرة مع مدرّسك", "A live class with your tutor"))
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(LE("تكلّم كأنك في مكالمة عادية. يسمعك المدرّس ويرد فورًا، ويمكنك مقاطعته. يتذكّر أهدافك وأخطاءك وواجبك من المكالمات السابقة.",
                            "Talk as in any phone call. Your tutor hears you, answers at once, and you can interrupt. Your goals, mistakes and homework are remembered from earlier calls."))
                        .foregroundStyle(.secondary)
                }

                if !homework.isEmpty || !nextGoal.isEmpty {
                    InfoCard(title: LE("من حصتك الماضية", "From your last class"), systemImage: "checklist") {
                        if !homework.isEmpty { Text(LfE("الواجب: %@", "Homework: %@", homework)) }
                        if !nextGoal.isEmpty { Text(LfE("هدف الحصة القادمة: %@", "Next goal: %@", nextGoal)) }
                    }
                }

                startArea

                InfoCard(title: LE("نوع الحصة", "Kind of class"), systemImage: "list.bullet") {
                    ForEach(CallMode.allCases.filter { $0 != .lesson || lesson != nil }) { option in
                        choice(option.title, option.detail, selected: mode == option) { mode = option }
                    }
                    if mode == .roleplay, let customScenario {
                        SpokenEnglish(customScenario)
                    } else if mode == .roleplay {
                        Picker(LE("الموقف", "Situation"), selection: $scenario) {
                            ForEach(CallScenario.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if mode == .interview {
                        Picker(LE("نوع المقابلة", "Interview"), selection: $interview) {
                            ForEach(CallInterview.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if mode == .class {
                        Picker(LE("مدة الحصة", "Class length"), selection: $minutes) {
                            ForEach([10, 15, 20, 30], id: \.self) { Text(LfE("%@ دقيقة", "%@ minutes", "\($0)")).tag($0) }
                        }
                    }
                }

                InfoCard(title: LE("المدرّس", "Tutor"), systemImage: "person.wave.2.fill") {
                    ForEach(CallTeacher.allCases) { option in
                        choice("\(option.name) • \(option.accent)", option.about, selected: teacher == option) { teacher = option }
                            .accessibilityAction(named: LE("اسمع صوته", "Hear the voice")) { play(option) }
                    }
                    Button { play(teacher) } label: {
                        Label(LfE("اسمع صوت %@", "Hear %@", teacher.name), systemImage: "speaker.wave.2.fill")
                            .frame(minHeight: AppTheme.minimumTapHeight)
                    }
                }

                InfoCard(title: LE("طريقة التدريس", "How to teach me"), systemImage: "slider.horizontal.3") {
                    Picker(LE("تصحيح الأخطاء", "Correcting mistakes"), selection: $correction) {
                        Text(LE("الأخطاء المهمة فقط", "Important mistakes only")).tag("important")
                        Text(LE("كل خطأ فورًا", "Every mistake at once")).tag("instant")
                        Text(LE("في نهاية الحصة", "At the end of the class")).tag("later")
                    }
                    Picker(LE("سرعة الكلام", "Speaking speed"), selection: $pace) {
                        Text(LE("بحسب مستواي", "To suit my level")).tag("auto")
                        Text(LE("بطيئة", "Slow")).tag("slow")
                        Text(LE("عادية", "Normal")).tag("normal")
                        Text(LE("سريعة كالمتحدثين الأصليين", "Fast, like native speakers")).tag("fast")
                    }
                    Picker(LE("الشرح بالعربية", "Help in Arabic"), selection: $arabicSupport) {
                        Text(LE("بحسب مستواي", "To suit my level")).tag("auto")
                        Text(LE("كثيرًا", "Often")).tag("more")
                        Text(LE("عند الحاجة", "When needed")).tag("some")
                        Text(LE("إنجليزية فقط", "English only")).tag("none")
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    @ViewBuilder
    private var startArea: some View {
        if account.isAuthenticated {
            PrimaryButton(title: LfE("ابدأ مع %@", "Start with %@", teacher.name), systemImage: "phone.fill") { startCall() }
                .accessibilityHint(LfE("%@. يستخدم الميكروفون، ويُفضّل لبس السماعات.", "%@. Uses the microphone; earphones work best.", mode.title))
        } else {
            InfoCard(title: LE("سجّل الدخول أولًا", "Sign in first"), systemImage: "person.crop.circle.badge.exclamationmark") {
                Text(LE("تحتاج المكالمة إلى حساب حتى يعرف المدرّس تقدّمك ويتذكّرك.", "Calls need an account so your tutor knows your progress and remembers you."))
                NavigationLink(LE("فتح صفحة الحساب", "Open Account")) { AccountView() }
            }
        }
    }

    private func choice(_ title: String, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? AppTheme.brand : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: AppTheme.minimumTapHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func play(_ teacher: CallTeacher) {
        Task {
            await sample.play([.init(speaker: teacher.name, voice: teacher.sampleVoice, style: "dialogue", text: teacher.greeting)])
        }
    }

    // MARK: - During the call

    private var inCall: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Image(systemName: call.tutorSpeaking ? "waveform.circle.fill" : "person.wave.2.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(AppTheme.brand)
                    .symbolEffect(.variableColor.iterative, isActive: call.tutorSpeaking)
                    .accessibilityHidden(true)
                Text(stateTitle).font(.title2.bold()).accessibilityIdentifier("call.state")
                Text(timeText).font(.headline.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel(LfE("مدة المكالمة %@", "Call time %@", spokenTime))
                if let status = call.status { Text(status).font(.subheadline).foregroundStyle(.secondary) }
            }
            .accessibilityElement(children: .combine)
            .padding(.top, 8)

            transcript
            helpButtons

            HStack {
                TextField(LE("اكتب رسالة للمدرّس", "Type to your tutor"), text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit(sendTyped)
                Button(LE("إرسال", "Send"), action: sendTyped)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack(spacing: 16) {
                Button { call.muted.toggle() } label: {
                    Label(call.muted ? LE("إلغاء الكتم", "Unmute") : LE("كتم", "Mute"),
                          systemImage: call.muted ? "mic.slash.fill" : "mic.fill")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
                .accessibilityValue(call.muted ? LE("الميكروفون مكتوم", "Microphone muted") : LE("الميكروفون يعمل", "Microphone on"))

                Button(role: .destructive) { call.hangUp() } label: {
                    Label(LE("إنهاء المكالمة", "End call"), systemImage: "phone.down.fill")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(call.phase == .ending)
            }
        }
        .padding(AppTheme.screenPadding)
        .accessibilityAction(.magicTap) { call.muted.toggle() }
        .accessibilityAction(.escape) { call.hangUp() }
        .accessibilityRotor(LE("ملاحظات المدرّس", "Tutor's notes")) {
            ForEach(call.notes) { AccessibilityRotorEntry($0.text, id: $0.id) }
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            List {
                if !call.notes.isEmpty {
                    Section(LE("على السبورة", "On the board")) {
                        ForEach(call.notes) { note in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(noteKind(note.kind)).font(.caption.bold()).foregroundStyle(AppTheme.accentTeal)
                                SpokenEnglish(note.text)
                                if !note.arabic.isEmpty { Text(note.arabic).foregroundStyle(.secondary) }
                            }
                            .accessibilityElement(children: .combine)
                            .id(note.id)
                        }
                    }
                }
                Section(LE("نص المكالمة", "Transcript")) {
                    ForEach(call.lines) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.fromTutor ? teacher.name : LE("أنت", "You"))
                                .font(.caption.bold()).foregroundStyle(line.fromTutor ? AppTheme.brand : .secondary)
                            SpokenEnglish(line.text)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(line.fromTutor ? "call.tutorLine" : "call.learnerLine")
                        .id(line.id)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .onChange(of: call.lines.count) { _, _ in
                if let last = call.lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    private var helpButtons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(LiveTutorCall.Control.allCases, id: \.self) { control in
                    Button(controlTitle(control)) { call.press(control) }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .disabled(call.phase != .live || call.reconnecting)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(LE("أزرار المساعدة", "Help buttons"))
    }

    private func controlTitle(_ control: LiveTutorCall.Control) -> String {
        switch control {
        case .repeat: return LE("أعد", "Repeat")
        case .slower: return LE("أبطأ", "Slower")
        case .faster: return LE("أسرع", "Faster")
        case .arabic: return LE("اشرح بالعربية", "Explain in Arabic")
        case .hint: return LE("ساعدني في الجواب", "Help me answer")
        case .example: return LE("أعطني مثالًا", "Give an example")
        case .correct: return LE("كيف كانت جملتي؟", "How was my sentence?")
        case .topic: return LE("موضوع آخر", "Another topic")
        }
    }

    private func noteKind(_ kind: String) -> String {
        switch kind {
        case "correction": return LE("تصحيح", "Correction")
        case "homework": return LE("واجب", "Homework")
        default: return LE("كلمة", "Word")
        }
    }

    // MARK: - After the call

    private var ended: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(LE("انتهت الحصة", "Class finished")).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(LfE("المدة %@", "Duration %@", spokenTime)).foregroundStyle(.secondary)
                if let report = call.summary {
                    CallReportView(report: report, saved: saved)
                } else {
                    ProgressView(LE("يكتب المدرّس تقريرك…", "Your tutor is writing your report…"))
                }
                PrimaryButton(title: LE("اتصال جديد", "Call again"), systemImage: "phone.fill") { startCall() }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "phone.badge.waveform.fill").font(.system(size: 48)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(message).multilineTextAlignment(.center)
            PrimaryButton(title: LE("حاول مرة أخرى", "Try again"), systemImage: "arrow.clockwise") { startCall() }
        }
        .padding(AppTheme.screenPadding)
    }

    /// The report is not just text: its mistakes, words and practice go where they will come back.
    private func keep(_ report: CallReport) {
        homework = report.homework
        nextGoal = report.nextGoal
        Task {
            for mistake in report.mistakes() { await container.learningMemoryRepository.recordMistake(mistake) }
            await container.vocabularyRepository.add(words: report.vocabulary())
            if call.seconds >= 60 {
                // Real talk is speaking practice, whatever its marks: nobody is failed for a call.
                let marks = report.scores.values.map { min(100, max(0, $0)) }
                let score = marks.isEmpty ? 0.75 : max(0.5, Double(marks.reduce(0, +)) / Double(marks.count) / 100)
                await container.finishedLibrary("day-tutor", title: LE("مكالمة مع المدرّس", "A call with the tutor"), domain: .speaking,
                                                level: session.selectedLevel.rawValue, score: score, minutes: call.seconds / 60, measured: !marks.isEmpty)
            }
            saved = true
        }
    }

    // MARK: - Helpers

    private func startCall() {
        guard let token = account.token else { return }
        textToSpeech.stop()
        sample.stop()
        saved = false
        var context: [String: Any] = ["mode": mode.rawValue, "level": session.selectedLevel.rawValue, "teacher": teacher.rawValue,
                                      "minutes": minutes, "correction": correction]
        if pace != "auto" { context["pace"] = pace }
        if arabicSupport != "auto" { context["arabicSupport"] = arabicSupport }
        if mode == .roleplay { context["scenario"] = customScenario ?? scenario.english }
        if mode == .interview { context["scenario"] = interview.english }
        if let lesson {
            context["lessonId"] = lesson.id
            context["lessonTitle"] = lesson.titleEn
            context["words"] = lesson.vocabulary.prefix(12).map { ["english": $0.english, "arabic": $0.arabic, "example": $0.example] }
            context["modelSentence"] = lesson.exercises.first?.speechText ?? ""
        }
        let language = settings.interfaceLanguage == .english ? "en" : "ar"
        call.start(token: token, language: language, voice: "Kore", context: context)
    }

    private func sendTyped() {
        call.sendText(typed)
        typed = ""
    }

    private var stateTitle: String {
        switch call.phase {
        case .connecting: return LE("جارٍ الاتصال…", "Connecting…")
        case .ending: return LE("جارٍ إنهاء المكالمة…", "Ending the call…")
        default:
            if call.reconnecting { return LE("أعيد الاتصال…", "Reconnecting…") }
            return call.tutorSpeaking ? LfE("%@ يتحدث", "%@ is speaking", teacher.name) : LfE("%@ يستمع إليك", "%@ is listening", teacher.name)
        }
    }

    private var timeText: String { String(format: "%02d:%02d", call.seconds / 60, call.seconds % 60) }

    private var spokenTime: String {
        let minutes = call.seconds / 60, seconds = call.seconds % 60
        return minutes > 0 ? LfE("%@ دقيقة و%@ ثانية", "%@ min %@ s", "\(minutes)", "\(seconds)")
                           : LfE("%@ ثانية", "%@ seconds", "\(seconds)")
    }

    private func announce(_ phase: LiveTutorCall.Phase) {
        let text: String?
        switch phase {
        case .live: text = nil  // the teacher greets first; VoiceOver must not talk over the greeting
        case .ended: text = LE("انتهت المكالمة. التقرير في هذه الصفحة.", "Call ended. Your report is on this page.")
        case .failed(let message): text = message
        default: text = nil
        }
        if let text { AccessibilityNotification.Announcement(text).post() }
    }
}
