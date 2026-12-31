import SwiftUI

/// What most learners need, in eight rows. The rest is on the advanced page.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        List {
            row(LE("يومي وأسبوعي", "My day and week"), LfE("%@، و%@ في الأسبوع", "%@, %@ a week",
                                                          LE(ArabicCount.minutes(settings.effectiveDailyGoalMinutes), "\(settings.effectiveDailyGoalMinutes) minutes"), days),
                "calendar", AppTheme.brand, id: "settings.week") { WeekSettingsView() }
            row(LE("التذكير", "Reminders"), settings.reminderEnabled ? LE("مفعّل", "On") : LE("متوقف", "Off"), "bell.fill", AppTheme.warning, id: "settings.reminder") { ReminderSettingsView() }
            row(LE("الصوت", "Voice"), LE("اللكنة ونوع الصوت", "Accent and kind of voice"), "person.wave.2.fill", AppTheme.accentTeal, id: "settings.voice") { VoiceSettingsView() }
            row(LE("دون إنترنت", "Offline"), LE("نزّل أصوات مستوى كامل", "Download the voices of a whole level"), "arrow.down.circle.fill", AppTheme.accentTeal, id: "settings.offline") { OfflineLevelsView() }
            row(LE("لغة التطبيق", "App language"), settings.interfaceLanguage.title, "globe", AppTheme.brandSecondary, id: "settings.language") { LanguageSettingsView() }
            row(LE("الخصوصية", "Privacy"), LE("ما يُحفظ عنك، وحذفه", "What is kept about you, and deleting it"), "hand.raised.fill", AppTheme.success, id: "settings.privacy") { PrivacyControlsView() }
            row(LE("الدليل والمساعدة", "Guide and help"), LE("كيف تستخدم التطبيق، وكيف تصل إلينا", "How to use the app, and how to reach us"), "questionmark.circle.fill", AppTheme.gold, id: "settings.help") { HelpSettingsView() }
            row(LE("إعدادات متقدمة", "Advanced settings"), LE("اسمك، والدروس، والمحادثة، والنسخ الاحتياطي", "Your name, lessons, the coach and backups"), "gearshape.2.fill", .gray, id: "settings.advanced") { AdvancedSettingsView() }
        }
        .diagnosticsScreen("Settings")
        .navigationTitle(L("الإعدادات"))
    }

    private var days: String {
        let count = settings.week.days.count
        return LE(ArabicCount.phrase(count, one: "يوم واحد", two: "يومان", few: "أيام", many: "يومًا"), count == 1 ? "1 day" : "\(count) days")
    }

    private func row<Screen: View>(_ title: String, _ detail: String, _ icon: String, _ tint: Color, id: String, @ViewBuilder screen: @escaping () -> Screen) -> some View {
        NavigationLink { screen() } label: { PracticeRow(title: title, detail: detail, icon: icon, tint: tint) }.accessibilityIdentifier(id)
    }
}

struct ReminderSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var reminderService: StudyReminderService
    @State private var reminderTime = Date()

    var body: some View {
        Form { reminderSection }
            .diagnosticsScreen("Reminders")
            .navigationTitle(LE("التذكير", "Reminders"))
            .task {
                reminderTime = settings.reminderDate
                await reminderService.refreshAuthorization()
            }
    }

    private var reminderSection: some View {
        Section(L("التذكيرات")) {
            Toggle(L("ذكّرني بالدراسة"), isOn: Binding(
                get: { settings.reminderEnabled },
                set: { enabled in Task { await setReminderEnabled(enabled) } }
            ))

            DatePicker(L("وقت التذكير"), selection: $reminderTime, displayedComponents: .hourAndMinute)
                .disabled(!settings.reminderEnabled)
                .onChange(of: reminderTime) { _, newValue in
                    let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                    settings.reminderHour = components.hour ?? 19
                    settings.reminderMinute = components.minute ?? 0
                    if settings.reminderEnabled {
                        Task {
                            try? await reminderService.schedule(
                                hour: settings.reminderHour,
                                minute: settings.reminderMinute
                            )
                        }
                    }
                }

            LabeledContent(L("إذن الإشعارات"), value: reminderService.authorization.titleAr)
            Text(LE("لا يصلك تذكير في أيام راحتك.", "No reminders on your days off.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func setReminderEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await reminderService.requestAndSchedule(
                hour: settings.reminderHour,
                minute: settings.reminderMinute
            )
            settings.reminderEnabled = granted
            ToastCenter.shared.show(
                granted ? L("تم تفعيل التذكير") : L("لم يُسمح للتطبيق بإرسال الإشعارات"),
                style: granted ? .success : .error
            )
        } else {
            reminderService.cancel()
            settings.reminderEnabled = false
            ToastCenter.shared.show(L("تم إيقاف التذكير"), style: .info)
        }
    }
}

struct LanguageSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var showLanguageNotice = false

    var body: some View {
        Form { languageSection }
            .diagnosticsScreen("Language")
            .navigationTitle(LE("لغة التطبيق", "App language"))
            .onChange(of: settings.interfaceLanguage) { _, newValue in
                LanguageManager.apply(newValue)
                showLanguageNotice = true
            }
            .alert(L("تغيير لغة الواجهة"), isPresented: $showLanguageNotice) {
                Button(L("حسنًا"), role: .cancel) {}
            } message: {
                Text(L("تغيّرت لغة التطبيق. قد تحتاج إلى إغلاق التطبيق وفتحه مرة أخرى حتى تظهر اللغة الجديدة في جميع عناصر iOS."))
            }
    }

    private var languageSection: some View {
        Section(L("اللغة")) {
            Picker(L("لغة الواجهة"), selection: $settings.interfaceLanguage) {
                ForEach(AppSettings.InterfaceLanguage.allCases) { language in
                    Text(language.title).tag(language)
                }
            }
            Text(L("تغيّر لغة القوائم والأزرار والشروحات. أمثلة الإنجليزية تبقى بالإنجليزية."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct HelpSettingsView: View {
    var body: some View {
        List {
            Section {
                NavigationLink(L("دليل الاستخدام")) { UsageGuideView() }
                NavigationLink(LE("التشخيص والدعم", "Diagnostics and support")) { DiagnosticsView() }
            }
            helpSection
            Section(LE("المستندات", "Documents")) {
                NavigationLink(L("سياسة الخصوصية")) { PrivacyView() }
                NavigationLink(LE("الشروط والأحكام", "Terms and Conditions")) { TermsOfUseView() }
                NavigationLink(L("بيان الوصولية")) { AccessibilityStatementView() }
            }
            aboutSection
        }
        .diagnosticsScreen("Help")
        .navigationTitle(LE("الدليل والمساعدة", "Guide and help"))
    }

    private var helpSection: some View {
        Section(L("المساعدة والتواصل")) {
            Link(destination: URL(string: "https://x.com/x_Abdulla0")!) {
                Label(L("التواصل عبر X"), systemImage: "bubble.left.fill")
            }
            Link(destination: URL(string: "mailto:ubdallahalrashdee@gmail.com")!) {
                Label(L("البريد الإلكتروني"), systemImage: "envelope.fill")
            }
        }
    }

    private var aboutSection: some View {
        Section(L("عن EnglishNova")) {
            LabeledContent(L("الإصدار"), value: appVersion)
            Text(LE("EnglishNova يعلّمك الإنجليزية من أول درس حتى مستوى C1. زر واحد يقود يومك، وخطواته تُختار من نتائجك من التطبيق كله. تعمل الدروس والمراجعة والخطة دون إنترنت، ومع حساب يقرأ مدرّبك نتائجك ويكلّمك المدرّس. صُمم ليعمل كله مع VoiceOver.",
                    "EnglishNova teaches you English from the first lesson to level C1. One button leads your day, and its steps are chosen from your results out of the whole app. Lessons, review and the plan work offline; with an account, your coach reads your results and the tutor talks with you. Everything is made to work with VoiceOver."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

/// Everything that rarely needs changing.
struct AdvancedSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @AppStorage(ArabicInstructionCopy.preferenceKey) private var arabicInstructions = false
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var network: NetworkMonitor
    @State private var showResetConfirmation = false

    var body: some View {
        Form {
            Section(LE("أنت", "You")) {
                TextField(LE("الاسم الذي نناديك به", "The name we call you by"), text: $session.displayName)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit { Task { await session.save() } }
            }
            planSection
            speechSection
            tutorSection
            dataSection
        }
        .diagnosticsScreen("AdvancedSettings")
        .navigationTitle(LE("إعدادات متقدمة", "Advanced settings"))
        .task { if settings.tutorProvider == .gemini { settings.tutorProvider = .smart } }
        .onDisappear { Task { await session.save() } }
        .alert(L("إعادة إعداد البداية؟"), isPresented: $showResetConfirmation) {
            Button(L("إلغاء"), role: .cancel) {}
            Button(L("إعادة الإعداد"), role: .destructive) {
                session.hasCompletedOnboarding = false
                Task { await session.save() }
                ToastCenter.shared.show(L("ستظهر شاشة البداية عند فتح التطبيق"), style: .info)
            }
        } message: {
            Text(L("سيُعاد عرض خطوات البداية فقط. دروسك وتقدّمك والمفردات المحفوظة لن تُحذف."))
        }
    }

    private var planSection: some View {
        Section(LE("الخطة", "The plan")) {
            Picker(LE("ميل الخطة", "What the plan leans to"), selection: $settings.studyMode) {
                ForEach(StudyMode.allCases) { mode in Text(mode.titleAr).tag(mode) }
            }
            Text(settings.studyMode.detailAr).font(.caption).foregroundStyle(.secondary)
            Toggle(LE("أيام قصيرة لفترة", "Short days for a while"), isOn: $settings.reduceLearningPressure)
                .disabled(settings.selectedLearningPathway == .academicIELTS)
            Text(LE("عشر دقائق في اليوم حتى توقف هذا الخيار.", "Ten minutes a day until you turn this off.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var speechSection: some View {
        Section(LE("الدروس والمحادثة", "Lessons and conversation")) {
            Toggle(L("شغّل نموذج الدرس تلقائيًا"), isOn: $settings.autoPlayLessonAudio)
            Toggle(LE("التعليمات بالعربية دائمًا", "Always show instructions in Arabic"), isOn: $arabicInstructions)
                .accessibilityHint(LE("من المستوى A2 تصبح تعليمات الدروس بالإنجليزية تدريجيًا. فعّل هذا لتبقى بالعربية.",
                                      "From A2, lesson instructions gradually move to English. Turn this on to keep them in Arabic."))
            Toggle(L("اقرأ سؤال المحادثة تلقائيًا"), isOn: $settings.autoSpeakCoachPrompts)
            Toggle(L("أظهر شرح المحادثة بالعربية"), isOn: $settings.showArabicCoachHints)
            Toggle(L("أظهر نص الاستماع بعد الإجابة"), isOn: $settings.revealListeningTranscriptAfterAnswer)

            Toggle(LE("نغمات الواجهة", "Interface sounds"), isOn: $settings.soundEffectsEnabled)
            Text(LE(
                "نغمات قصيرة ومختلفة للنجاح والفشل والإجابة الصحيحة والخاطئة والتسجيل وإكمال الدرس والإنجازات. تُشغَّل كأصوات واجهة iOS، لذلك تتبع إعدادات الصوت ومفتاح الصامت.",
                "Short, distinct cues for success, failure, correct and incorrect answers, recording, lesson completion, and milestones. They use iOS interface-sound behavior and follow the device sound and Silent settings."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            Menu {
                Button(LE("نجاح", "Success")) { FeedbackSoundEngine.shared.play(.success) }
                Button(LE("فشل", "Failure")) { FeedbackSoundEngine.shared.play(.failure) }
                Button(LE("إجابة صحيحة", "Correct answer")) { FeedbackSoundEngine.shared.play(.correct) }
                Button(LE("إجابة خاطئة", "Incorrect answer")) { FeedbackSoundEngine.shared.play(.incorrect) }
                Button(LE("بدء التسجيل", "Recording start")) { FeedbackSoundEngine.shared.play(.recordingStart) }
                Button(LE("إكمال درس", "Lesson complete")) { FeedbackSoundEngine.shared.play(.lessonComplete) }
                Button(LE("إنجاز", "Milestone")) { FeedbackSoundEngine.shared.play(.milestone) }
            } label: {
                Label(LE("معاينة النغمات", "Preview sounds"), systemImage: "waveform")
            }
            .disabled(!settings.soundEffectsEnabled)

            Toggle(L("الاهتزازات"), isOn: $settings.hapticsEnabled)
        }
    }

    private var tutorSection: some View {
        Section(LE("المحادثة المكتوبة", "Written chat")) {
            Picker(LE("من يرد عليك", "Who answers"), selection: $settings.tutorProvider) {
                ForEach(TutorProvider.allCases.filter { $0 != .gemini }) { provider in
                    Text(provider.titleAr).tag(provider)
                }
            }
            Text(settings.tutorProvider.detailAr)
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle(LE("اقرأ ردود المدرّس تلقائيًا", "Read the tutor's replies aloud"), isOn: $settings.autoSpeakTutorReplies)

            Label(
                network.isConnected ? L("الاتصال بالإنترنت متاح") : L("لا يوجد اتصال بالإنترنت الآن"),
                systemImage: network.isConnected ? "wifi" : "wifi.slash"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            Text(LE("تتحكم في استخدام تقدّمك من «الإعدادات ثم الخصوصية».", "You control how your progress is used in Settings › Privacy."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var dataSection: some View {
        Section(LE("البيانات", "Data")) {
            NavigationLink(L("النسخ الاحتياطي")) { BackupCenterView() }
            NavigationLink(LE("تحديث المحتوى", "Content update")) { ContentUpdatesView() }
            Button(L("إعادة خطوات البداية"), role: .destructive) {
                showResetConfirmation = true
            }
        }
    }
}
