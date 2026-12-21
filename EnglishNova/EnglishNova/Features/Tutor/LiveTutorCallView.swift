import SwiftUI

/// Call the AI tutor: a natural, live voice conversation.
struct LiveTutorCallView: View {
    /// When opened from a lesson, the tutor practises that lesson.
    var lesson: Lesson?

    @EnvironmentObject private var account: AccountService
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @StateObject private var call = LiveTutorCall()
    @State private var mode: CallMode = .free
    @State private var scenario: Scenario = .cafe
    @State private var tutorVoice: TutorVoice = .kore
    @State private var typed = ""
    @AccessibilityFocusState private var focusStatus: Bool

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
        .onAppear { if lesson != nil { mode = .lesson } }
        .onDisappear { if call.phase == .live || call.phase == .connecting { call.hangUp() } }
        .onChange(of: call.phase) { _, phase in announce(phase) }
        .onChange(of: call.status) { _, status in
            if let status { AccessibilityNotification.Announcement(status).post() }
        }
    }

    // MARK: - Before the call

    private var lobby: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "phone.bubble.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(AppTheme.brand)
                        .accessibilityHidden(true)
                    Text(LE("مكالمة مباشرة مع مدرّسك", "A live call with your tutor"))
                        .font(.title.bold())
                    Text(LE("تحدّث بصوتك كأنك في مكالمة حقيقية. المدرّس يسمعك ويرد فورًا، ويعرف مستواك وتقدّمك ويتذكّر مكالماتكما السابقة. يمكنك مقاطعته في أي لحظة.",
                            "Talk as in a real phone call. Your tutor hears you and answers instantly, knows your level and progress, and remembers your earlier calls. You can interrupt at any moment."))
                        .foregroundStyle(.secondary)
                }

                InfoCard(title: LE("نوع المكالمة", "Call type"), systemImage: "list.bullet") {
                    Picker(LE("نوع المكالمة", "Call type"), selection: $mode) {
                        ForEach(CallMode.allCases.filter { $0 != .lesson || lesson != nil }) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if mode == .roleplay {
                        Picker(LE("الموقف", "Situation"), selection: $scenario) {
                            ForEach(Scenario.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }

                InfoCard(title: LE("صوت المدرّس", "Tutor's voice"), systemImage: "waveform") {
                    Picker(LE("صوت المدرّس", "Tutor's voice"), selection: $tutorVoice) {
                        ForEach(TutorVoice.allCases) { Text($0.title).tag($0) }
                    }
                }

                if account.isAuthenticated {
                    PrimaryButton(title: LE("ابدأ المكالمة", "Start the call"), systemImage: "phone.fill") { startCall() }
                        .accessibilityHint(LE("يستخدم الميكروفون. يُفضّل استخدام سماعات الأذن.", "Uses the microphone. Earphones work best."))
                } else {
                    InfoCard(title: LE("سجّل الدخول أولًا", "Sign in first"), systemImage: "person.crop.circle.badge.exclamationmark") {
                        Text(LE("المكالمة تحتاج حسابًا حتى يعرف المدرّس تقدّمك ويتذكّرك.", "Calls need an account so your tutor knows your progress and remembers you."))
                        NavigationLink(LE("فتح صفحة الحساب", "Open Account")) { AccountView() }
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
    }

    // MARK: - During the call

    private var inCall: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: call.tutorSpeaking ? "waveform.circle.fill" : "person.wave.2.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(AppTheme.brand)
                    .symbolEffect(.variableColor.iterative, isActive: call.tutorSpeaking)
                    .accessibilityHidden(true)
                Text(stateTitle).font(.title2.bold()).accessibilityIdentifier("call.state")
                Text(timeText).font(.headline.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel(LfE("مدة المكالمة %@", "Call time %@", spokenTime))
                if let status = call.status {
                    Text(status).font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityFocused($focusStatus)
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.top)

            ScrollViewReader { proxy in
                List(call.lines) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.fromTutor ? LE("المدرّس", "Tutor") : LE("أنت", "You"))
                            .font(.caption.bold()).foregroundStyle(line.fromTutor ? AppTheme.brand : .secondary)
                        Text(line.text)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(line.fromTutor ? "call.tutorLine" : "call.learnerLine")
                    .id(line.id)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .accessibilityLabel(LE("نص المكالمة", "Call transcript"))
                .onChange(of: call.lines.count) { _, _ in
                    if let last = call.lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            HStack {
                TextField(LE("اكتب رسالة للمدرّس", "Type to your tutor"), text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit(sendTyped)
                Button(LE("إرسال", "Send"), action: sendTyped)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack(spacing: 24) {
                Button {
                    call.muted.toggle()
                } label: {
                    Label(call.muted ? LE("إلغاء الكتم", "Unmute") : LE("كتم", "Mute"),
                          systemImage: call.muted ? "mic.slash.fill" : "mic.fill")
                        .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.bordered)
                .accessibilityValue(call.muted ? LE("الميكروفون مكتوم", "Microphone muted") : LE("الميكروفون يعمل", "Microphone on"))

                Button(role: .destructive) {
                    call.hangUp()
                } label: {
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
    }

    // MARK: - After the call

    private var ended: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(LE("انتهت المكالمة", "Call ended")).font(.largeTitle.bold())
                Text(LfE("المدة %@", "Duration %@", spokenTime)).foregroundStyle(.secondary)
                if let summary = call.summary {
                    if !summary.text.isEmpty {
                        InfoCard(title: LE("ملخّص المكالمة", "Call summary"), systemImage: "text.quote") { Text(summary.text) }
                    }
                    list(LE("ما أحسنت فيه", "What went well"), "star.fill", summary.wins)
                    list(LE("للتدرّب عليه", "To practise"), "target", summary.toPractise)
                    if !summary.newWords.isEmpty {
                        InfoCard(title: LE("كلمات جديدة", "New words"), systemImage: "textformat.abc") {
                            ForEach(summary.newWords, id: \.self) { word in
                                Button {
                                    textToSpeech.speak(word, accent: settings.accentVariant)
                                } label: {
                                    Label(word, systemImage: "speaker.wave.2.fill")
                                }
                                .accessibilityHint(LE("يشغّل نطق الكلمة", "Plays the word"))
                            }
                        }
                    }
                } else {
                    ProgressView(LE("يُكتب ملخّص المكالمة…", "Writing the call summary…"))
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

    @ViewBuilder
    private func list(_ title: String, _ icon: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            InfoCard(title: title, systemImage: icon) {
                ForEach(items, id: \.self) { Text("• \($0)") }
            }
        }
    }

    // MARK: - Helpers

    private func startCall() {
        guard let token = account.token else { return }
        textToSpeech.stop()
        var context: [String: Any] = ["mode": mode.rawValue, "level": session.selectedLevel.rawValue]
        if mode == .roleplay { context["scenario"] = scenario.english }
        if let lesson {
            context["lessonId"] = lesson.id
            context["lessonTitle"] = lesson.titleEn
            context["words"] = lesson.vocabulary.prefix(12).map { ["english": $0.english, "arabic": $0.arabic, "example": $0.example] }
            context["modelSentence"] = lesson.exercises.first?.speechText ?? ""
        }
        let language = settings.interfaceLanguage == .english ? "en" : "ar"
        call.start(token: token, language: language, voice: tutorVoice.rawValue, context: context)
    }

    private func sendTyped() {
        call.sendText(typed)
        typed = ""
    }

    private var stateTitle: String {
        switch call.phase {
        case .connecting: return LE("جارٍ الاتصال…", "Connecting…")
        case .ending: return LE("جارٍ إنهاء المكالمة…", "Ending the call…")
        default: return call.tutorSpeaking ? LE("المدرّس يتحدث", "Tutor is speaking") : LE("المدرّس يستمع إليك", "Tutor is listening")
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
        case .live: text = LE("بدأت المكالمة. تحدّث الآن.", "The call has started. Go ahead and speak.")
        case .ended: text = LE("انتهت المكالمة", "Call ended")
        case .failed(let message): text = message
        default: text = nil
        }
        if let text { AccessibilityNotification.Announcement(text).post() }
    }

    // MARK: - Choices

    enum CallMode: String, CaseIterable, Identifiable {
        case free, lesson, roleplay, pronunciation, review
        var id: String { rawValue }
        var title: String {
            switch self {
            case .free: return LE("محادثة حرة عن أي موضوع", "Free conversation on any topic")
            case .lesson: return LE("تدريب على الدرس الحالي", "Practise the current lesson")
            case .roleplay: return LE("تمثيل موقف من الحياة", "Role-play a real situation")
            case .pronunciation: return LE("تدريب على النطق", "Pronunciation practice")
            case .review: return LE("مراجعة أخطائي وكلماتي", "Review my mistakes and words")
            }
        }
    }

    enum Scenario: String, CaseIterable, Identifiable {
        case cafe, airport, hotel, doctor, interview, shopping, phone, directions, bank, neighbours
        var id: String { rawValue }
        var title: String {
            switch self {
            case .cafe: return LE("في المقهى", "At a café")
            case .airport: return LE("في المطار", "At the airport")
            case .hotel: return LE("في الفندق", "At a hotel")
            case .doctor: return LE("عند الطبيب", "At the doctor's")
            case .interview: return LE("مقابلة عمل", "A job interview")
            case .shopping: return LE("في المتجر", "In a shop")
            case .phone: return LE("مكالمة خدمة عملاء", "A customer-service call")
            case .directions: return LE("السؤال عن الطريق", "Asking for directions")
            case .bank: return LE("في البنك", "At the bank")
            case .neighbours: return LE("التعارف مع الجيران", "Meeting the neighbours")
            }
        }
        var english: String {
            switch self {
            case .cafe: return "ordering at a busy café; the tutor is the barista"
            case .airport: return "checking in and going through the airport; the tutor is the airline agent"
            case .hotel: return "checking into a hotel and asking for help; the tutor is the receptionist"
            case .doctor: return "describing symptoms to a doctor; the tutor is the doctor"
            case .interview: return "a job interview; the tutor is the interviewer and gives feedback at the end"
            case .shopping: return "buying clothes and asking about sizes and prices; the tutor is the shop assistant"
            case .phone: return "calling customer service about a problem with an order; the tutor is the agent"
            case .directions: return "asking a stranger for directions in a city; the tutor is the local"
            case .bank: return "opening a bank account; the tutor is the bank employee"
            case .neighbours: return "meeting a new neighbour and making small talk; the tutor is the neighbour"
            }
        }
    }

    enum TutorVoice: String, CaseIterable, Identifiable {
        case kore = "Kore", charon = "Charon", aoede = "Aoede", puck = "Puck"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .kore: return LE("نسائي هادئ", "Calm female")
            case .charon: return LE("رجالي واضح", "Clear male")
            case .aoede: return LE("نسائي مرح", "Cheerful female")
            case .puck: return LE("رجالي حيوي", "Lively male")
            }
        }
    }
}
