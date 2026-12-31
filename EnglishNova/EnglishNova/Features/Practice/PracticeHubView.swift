import SwiftUI

struct PracticeHubView: View {
    @EnvironmentObject private var account: AccountService
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var searchText = ""
    @State private var quota: AIQuota?
    @State private var lastPlacement: Date?

    /// "Find your level", or a reminder to measure progress when the last test is over eight weeks old.
    private var placementDetail: String {
        guard let lastPlacement else { return LE("اعرف مستواك الحالي في 10 إلى 15 دقيقة", "Find your current level in 10 to 15 minutes") }
        let days = Calendar.current.dateComponents([.day], from: lastPlacement, to: .now).day ?? 0
        if days >= ProgressMeasure.interval {
            return LfE("مرّ %@ يومًا على آخر اختبار: أعده لتقيس تقدّمك", "%@ days since your last test: retake it to measure your progress", "\(days)")
        }
        return LfE("آخر اختبار قبل %@ يومًا", "Last taken %@ days ago", "\(days)")
    }

    private struct Entry: Identifiable {
        let id: String
        let title: String
        let detail: String
        let systemImage: String
        let tint: Color
        let destination: () -> AnyView
    }

    private struct PracticeGroup: Identifiable {
        let id: String
        let title: String
        let entries: [Entry]
    }

    private var groups: [PracticeGroup] {
        [
            PracticeGroup(id: "fun", title: LE("تعلّم بمتعة", "Learn for fun"), entries: [
                Entry(id: "games", title: LE("ألعاب صوتية", "Audio games"),
                      detail: LE("ست ألعاب سريعة وتحدٍّ يومي بمكافأة", "Six quick games and a daily challenge with a reward"),
                      systemImage: "gamecontroller.fill", tint: AppTheme.brand) { AnyView(AudioGamesView()) },
                Entry(id: "story-adventure", title: LE("قصة تفاعلية", "Interactive story"),
                      detail: LE("أنت تختار ماذا يحدث، بأصوات طبيعية لكل شخصية", "You choose what happens, with a natural voice for every character"),
                      systemImage: "theatermasks.fill", tint: AppTheme.accentTeal) { AnyView(StoryAdventureView()) },
                Entry(id: "daily-episode", title: LE("حلقتك اليومية", "Your daily episode"),
                      detail: LE("بودكاست قصير من كلماتك وأخطائك كل يوم", "A short daily podcast from your words and mistakes"),
                      systemImage: "headphones", tint: AppTheme.brandSecondary) { AnyView(DailyEpisodeView()) },
            ]),
            PracticeGroup(id: "courses", title: LE("دورات من A1 إلى C1", "Courses from A1 to C1"), entries: [
                Entry(id: "plan", title: LE("خطة اليوم كاملة", "Today's full plan"),
                      detail: LE("تختار من كل المحتوى بحسب نقاط ضعفك ووقتك", "Chosen from everything here, by your weak spots and your time"),
                      systemImage: "list.bullet.clipboard.fill", tint: AppTheme.brand) { AnyView(DailyPlanView()) },
                Entry(id: "grammar-course", title: LE("القواعد خطوة خطوة", "Grammar step by step"),
                      detail: LE("ستون درسًا تكتب فيها القاعدة بنفسك، ثم تُختبر بها بعد أيام", "Sixty lessons: write each rule yourself, then be tested on it days later"),
                      systemImage: "textformat", tint: AppTheme.brandSecondary) { AnyView(GrammarCourseView()) },
                Entry(id: "writing-course", title: LE("تعلّم الكتابة", "Learn to write"),
                      detail: LE("ستون درسًا من الجملة إلى المقال: خطة ونموذج ومسودة وقائمة تحقق", "Sixty lessons from a sentence to an essay: plan, model, draft and checklist"),
                      systemImage: "pencil.line", tint: AppTheme.brand) { AnyView(WritingCourseView()) },
                Entry(id: "produce", title: LE("اكتب الجملة بنفسك", "Write the sentence yourself"),
                      detail: LE("ترجمة وتصحيح وإعادة صياغة وردود، دون خيارات جاهزة", "Translate, correct, rewrite and reply, with nothing to choose from"),
                      systemImage: "square.and.pencil", tint: AppTheme.streak) { AnyView(ProduceSetsView()) },
                Entry(id: "articles", title: LE("مقالات بمستواك", "Articles at your level"),
                      detail: LE("ستون مقالًا، وأسئلة عن قصد الكاتب وما لم يقله صراحة", "Sixty articles with questions about what the writer means"),
                      systemImage: "doc.richtext", tint: AppTheme.accentTeal) { AnyView(ArticlesView()) },
                Entry(id: "situations", title: LE("مواقف واقعية للاستماع", "Real-life listening"),
                      detail: LE("أربعون حوارًا كما يتكلم الناس فعلًا، تسمعها أولًا دون النص", "Forty conversations as people really talk, heard first without the text"),
                      systemImage: "ear.and.waveform", tint: AppTheme.accentTeal) { AnyView(SituationsView()) },
                Entry(id: "missions", title: LE("مهمات تكلّم", "Speaking missions"),
                      detail: LE("ثمانون موقفًا، كل موقف ثلاث مرات بوقت أقصر", "Eighty situations, each three times with less time"),
                      systemImage: "person.wave.2.fill", tint: AppTheme.warning) { AnyView(MissionsView()) },
                Entry(id: "sound-drills", title: LE("الأصوات الصعبة داخل الجمل", "Hard sounds in sentences"),
                      detail: LE("عشرون تدريبًا على أصعب الأصوات على المتحدث بالعربية", "Twenty drills on the sounds hardest for Arabic speakers"),
                      systemImage: "waveform.and.mic", tint: AppTheme.streak) { AnyView(SoundDrillsView()) }
            ]),
            PracticeGroup(id: "library", title: LE("استمع واقرأ", "Listen and read"), entries: [
                Entry(id: "library", title: LE("مكتبة الاستماع", "Listening library"),
                      detail: LE("بودكاست وكتب مسموعة ومسلسل وأخبار اليوم ودروس من نصوصك", "Podcasts, audiobooks, a drama series, daily news and lessons from your texts"),
                      systemImage: "books.vertical.fill", tint: AppTheme.accentTeal) { AnyView(LibraryView()) },
                Entry(id: "audio-lessons", title: LE("دروس صوتية", "Audio lessons"),
                      detail: LE("والهاتف مقفل، أو في السيارة، أو بلا لمس بصوتك فقط", "With the phone locked, in the car, or hands-free by voice alone"),
                      systemImage: "lock.fill", tint: AppTheme.brand) { AnyView(AudioLessonsView()) },
                Entry(id: "tracks", title: LE("مسارات إضافية", "More tracks"),
                      detail: LE("الحروف، والمفردات، والتعابير، والقواعد بالمقارنة، والمهن، ونماذج STEP", "Letters, vocabulary, expressions, grammar by comparison, careers and STEP tests"),
                      systemImage: "signpost.right.and.left.fill", tint: AppTheme.brandSecondary) { AnyView(TracksView()) }
            ]),
            PracticeGroup(id: "pronounce", title: LE("النطق والطلاقة", "Pronunciation and fluency"), entries: [
                Entry(id: "sounds", title: LE("أصوات يصعب نطقها", "Hard sounds"),
                      detail: LE("p وb، وv وf، وth وغيرها: كيف تُنطق وكيف تميزها", "p and b, v and f, th and more: how to say them and tell them apart"),
                      systemImage: "mouth.fill", tint: AppTheme.streak) { AnyView(SoundCourseView()) },
                Entry(id: "rhythm", title: LE("النبر والنغمة والكلام السريع", "Stress, tune and fast speech"),
                      detail: LE("لتُفهم من أول مرة، وتفهم المتحدثين الأصليين", "Be understood the first time, and understand native speakers"),
                      systemImage: "waveform.path", tint: AppTheme.accentTeal) { AnyView(RhythmCourseView()) },
                Entry(id: "echo", title: LE("ترديد في اللحظة نفسها", "Speak along"),
                      detail: LE("تكلّم مع الصوت نفسه، بالسماعة", "Talk together with the voice, with earphones"),
                      systemImage: "person.2.wave.2.fill", tint: AppTheme.brand) { AnyView(EchoShadowingView()) },
                Entry(id: "one-minute", title: LE("دقيقة بلا توقف", "One minute non-stop"),
                      detail: LE("تُقاس سرعتك وصمتك من التسجيل نفسه", "Your speed and pauses, measured from the recording"),
                      systemImage: "speedometer", tint: AppTheme.warning) { AnyView(OneMinuteTalkView()) },
                Entry(id: "voice-diary", title: LE("صوتي كل شهر", "My voice each month"),
                      detail: LE("سجّل النص نفسه واسمع الفرق", "Record the same text and hear the difference"),
                      systemImage: "calendar.badge.clock", tint: AppTheme.brandSecondary) { AnyView(VoiceDiaryView()) }
            ]),
            PracticeGroup(id: "mistakes", title: LE("ابدأ من نقاط ضعفك", "Start with your weak spots"), entries: [
                Entry(id: "remedial", title: LE("تدرّب على أخطائك", "Practise your mistakes"),
                      detail: LE("أسئلة أخطأت فيها تعود إليك حتى تتقنها", "Items you missed come back until you master them"),
                      systemImage: "arrow.uturn.backward.circle.fill", tint: AppTheme.streak) { AnyView(RemedialPracticeView()) },
                Entry(id: "custom", title: L("تمارين مخصصة"),
                      detail: LE("تمارين جديدة بحسب مستواك وأخطائك", "Fresh exercises for your level and mistakes"),
                      systemImage: "wand.and.stars", tint: AppTheme.brandSecondary) { AnyView(AIExerciseView()) }
            ]),
            PracticeGroup(id: "speak", title: LE("تحدّث واستمع", "Speak and listen"), entries: [
                Entry(id: "live-call", title: LE("اتصل بمدرّسك", "Call your tutor"),
                      detail: LE("مكالمة صوتية مباشرة كأنها حقيقية، يعرف فيها المدرّس تقدّمك ويتذكّرك", "A live voice call that feels real; your tutor knows your progress and remembers you"),
                      systemImage: "phone.bubble.fill", tint: AppTheme.brand) { AnyView(LiveTutorCallView()) },
                Entry(id: "voice", title: L("تدريب المحادثة بالصوت"),
                      detail: LE("محادثة صوتية مع المدرّب", "A spoken conversation with the tutor"),
                      systemImage: "waveform.badge.mic", tint: AppTheme.brand) { AnyView(VoiceCoachView()) },
                Entry(id: "tutor", title: L("المدرّب النصي"),
                      detail: LE("اكتب واسأل واحصل على تصحيح فوري", "Write, ask and get instant corrections"),
                      systemImage: "bubble.left.and.bubble.right.fill", tint: AppTheme.brand) { AnyView(TutorView()) },
                Entry(id: "shadowing", title: LE("مدرّب النطق", "Pronunciation coach"),
                      detail: LE("استمع وقلّد جملًا من دروسك واعرف الكلمات التي تحتاج تدريبًا", "Shadow sentences from your lessons and find words to work on"),
                      systemImage: "person.wave.2.fill", tint: AppTheme.accentTeal) { AnyView(ShadowingCoachView()) },
                Entry(id: "pronunciation", title: L("تدريب النطق"),
                      detail: LE("قل جملة واعرف الكلمات التي تحتاج تدريبًا", "Say a sentence and see which words need work"),
                      systemImage: "waveform.and.mic", tint: AppTheme.accentTeal) { AnyView(PronunciationLabView()) },
                Entry(id: "listening", title: L("تدريب الاستماع"),
                      detail: LE("استمع واكتب ما سمعت", "Listen and type what you hear"),
                      systemImage: "headphones", tint: AppTheme.accentTeal) { AnyView(ListeningLabView()) },
                Entry(id: "scenarios", title: L("مواقف محادثة"),
                      detail: LE("مطعم، مطار، عمل، وغيرها", "Restaurant, airport, work and more"),
                      systemImage: "person.2.wave.2.fill", tint: AppTheme.brandSecondary) { AnyView(ConversationStudioView()) }
            ]),
            PracticeGroup(id: "write", title: LE("اكتب واقرأ", "Write and read"), entries: [
                Entry(id: "writing", title: L("تدريب الكتابة"),
                      detail: LE("اكتب فقرة واحصل على تقييم وتصحيح", "Write a paragraph and get feedback"),
                      systemImage: "pencil.and.scribble", tint: AppTheme.brand) { AnyView(WritingCoachView()) },
                Entry(id: "skills", title: L("القراءة والكتابة والاستماع"),
                      detail: LE("أنشطة مهارات متدرجة لكل مستوى", "Graded skill activities for every level"),
                      systemImage: "books.vertical.fill", tint: AppTheme.accentTeal) { AnyView(AdvancedSkillsHubView()) },
                Entry(id: "stories", title: L("قصص متدرجة"),
                      detail: LE("قصص تفاعلية تختار فيها النهاية", "Interactive stories where you choose the ending"),
                      systemImage: "book.pages.fill", tint: AppTheme.brandSecondary) { AnyView(StoryLibraryView()) },
                Entry(id: "sentences", title: L("بناء الجمل"),
                      detail: LE("ركّب جملة من أجزائها", "Build a sentence from its parts"),
                      systemImage: "text.word.spacing", tint: AppTheme.warning) { AnyView(SentenceBuilderView()) },
                Entry(id: "explain-text", title: LE("اشرح أي نص", "Explain any text"),
                      detail: LE("صوّر لافتة أو صفحة أو الصق نصًا واحصل على ترجمة وشرح", "Photograph a sign or page, or paste text, for a translation and explanation"),
                      systemImage: "text.viewfinder", tint: AppTheme.brand) { AnyView(ExplainTextView()) },
                Entry(id: "explain", title: L("شرح كلمة أو قاعدة"),
                      detail: LE("اسأل عن أي كلمة أو قاعدة", "Ask about any word or rule"),
                      systemImage: "sparkles", tint: AppTheme.warning) { AnyView(ExplainView()) }
            ]),
            PracticeGroup(id: "quick", title: LE("تحديات قصيرة", "Quick challenges"), entries: [
                Entry(id: "five", title: L("خمس دقائق"),
                      detail: LE("جولة سريعة من أسئلة متنوعة", "A quick round of mixed questions"),
                      systemImage: "timer", tint: AppTheme.streak) { AnyView(FiveMinuteChallengeView()) },
                Entry(id: "dictation", title: L("إملاء"),
                      detail: LE("استمع إلى جمل واكتبها", "Listen to sentences and write them"),
                      systemImage: "pencil.and.outline", tint: AppTheme.streak) { AnyView(DictationChallengeView()) }
            ]),
            PracticeGroup(id: "exams", title: L("اختبارات وأهداف"), entries: [
                Entry(id: "mock", title: LE("اختبار تجريبي كامل", "Full mock test"),
                      detail: LE("Listening أو Reading بتوقيت حقيقي وBand تقريبي", "Timed Listening or Reading with an approximate band"),
                      systemImage: "stopwatch.fill", tint: AppTheme.streak) { AnyView(MockExamHubView()) },
                Entry(id: "ielts6", title: L("منهج IELTS 6.0 المكثف"),
                      detail: LE("خطة مكثفة للوصول إلى 6.0", "An intensive plan to reach band 6.0"),
                      systemImage: "scope", tint: AppTheme.brand) { AnyView(IELTSBandSixView()) },
                Entry(id: "prep", title: L("IELTS وSTEP والمقابلات"),
                      detail: LE("أسئلة تدريبية واختبارات ومقابلات", "Practice questions, tests and interviews"),
                      systemImage: "doc.text.magnifyingglass", tint: AppTheme.brand) { AnyView(AdvancedPreparationHubView()) },
                Entry(id: "placement", title: L("اختبار تحديد المستوى"),
                      detail: placementDetail,
                      systemImage: "chart.bar.doc.horizontal", tint: AppTheme.accentTeal) { AnyView(PlacementTestView(startingLevel: session.selectedLevel)) },
                Entry(id: "pathways", title: L("مسارات التعلّم"),
                      detail: LE("سفر، عمل، دراسة، وغيرها", "Travel, work, study and more"),
                      systemImage: "point.topleft.down.to.point.bottomright.curvepath", tint: AppTheme.accentTeal) { AnyView(LearningPathwaysView()) }
            ]),
            PracticeGroup(id: "reference", title: LE("مراجع", "Reference"), entries: [
                Entry(id: "grammar", title: L("مرجع القواعد"),
                      detail: LE("قواعد مشروحة بأمثلة", "Grammar explained with examples"),
                      systemImage: "function", tint: AppTheme.brandSecondary) { AnyView(GrammarLibraryView()) }
            ])
        ]
    }

    private var filteredGroups: [PracticeGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return groups }
        return groups.compactMap { group in
            let entries = group.entries.filter {
                $0.title.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query)
            }
            return entries.isEmpty ? nil : PracticeGroup(id: group.id, title: group.title, entries: entries)
        }
    }

    var body: some View {
        List {
            if let quota, searchText.isEmpty {
                Section {
                    AccessibleProgressView(
                        title: LfE("رصيد المساعد الذكي اليوم: %@ من %@", "Today's AI allowance: %@ of %@ left",
                                   "\(quota.remainingUnits)", "\(quota.dailyUnits)"),
                        value: Double(quota.remainingUnits) / Double(max(quota.dailyUnits, 1))
                    )
                } footer: {
                    Text(LE("يتجدد عند منتصف الليل بتوقيت الرياض. الدروس والمراجعة والتدريب المحلي لا تستهلك الرصيد.",
                            "Renews at midnight Riyadh time. Lessons, review and offline practice don't use it."))
                }
            }
            if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                NavigationLink { CourseSearchView(initialQuery: searchText) } label: {
                    Label(LfE("ابحث عن «%@» داخل الدروس والمقالات والكلمات", "Search inside lessons, articles and words for “%@”", searchText), systemImage: "magnifyingglass").frame(minHeight: 44)
                }
                .accessibilityIdentifier("practice.searchAll")
            }
            ForEach(filteredGroups) { group in
                Section(group.title) {
                    ForEach(group.entries) { entry in
                        NavigationLink { entry.destination() } label: { row(entry) }
                    }
                }
            }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: LE("ابحث عن تدريب", "Search practice"))
        .diagnosticsScreen("Practice")
        .navigationTitle(L("التدريب"))
        .task {
            let progress = await container.progressRepository.snapshot()
            lastPlacement = progress.placementHistory.last?.date ?? progress.lastPlacementResult?.completedAt
        }
        .task(id: account.isAuthenticated) {
            quota = account.isAuthenticated ? try? await AIStudioService().quota() : nil
        }
    }

    private func row(_ entry: Entry) -> some View {
        HStack(spacing: 14) {
            Image(systemName: entry.systemImage)
                .font(.headline)
                .foregroundStyle(entry.tint)
                .frame(width: 38, height: 38)
                .background(entry.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.body.weight(.semibold))
                Text(entry.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct PronunciationLabView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var speechService: SpeechService
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var target: String
    @State private var report: PronunciationReport?
    @State private var didRecord = false
    private let onComplete: (() -> Void)?

    init(initialTarget: String = "I would like a cup of coffee, please.", onComplete: (() -> Void)? = nil) {
        _target = State(initialValue: initialTarget)
        self.onComplete = onComplete
    }

    var body: some View {
        Form {
            Section(L("النص الذي ستقوله")) {
                TextField(L("الجملة"), text: $target, axis: .vertical)
                    .environment(\.layoutDirection, .leftToRight)
                Picker(L("اللكنة"), selection: $settings.accentVariant) {
                    ForEach(AccentVariant.allCases) { accent in
                        Text(accent.titleAr).tag(accent)
                    }
                }
                Button(L("سماع النموذج")) {
                    textToSpeech.speak(
                        target,
                        accent: settings.accentVariant,
                        rate: Float(settings.speechRate)
                    )
                }
            }

            Section(L("تسجيلك")) {
                Button(speechService.state == .listening ? L("إيقاف التسجيل") : L("ابدأ التسجيل")) {
                    Task {
                        if speechService.state == .listening {
                            speechService.stop()
                        } else {
                            report = nil
                            didRecord = false
                            speechService.resetTranscript()
                            await speechService.start(localeIdentifier: settings.accentVariant.localeIdentifier)
                        }
                    }
                }

                Text(speechService.transcript.isEmpty ? L("لم يلتقط التطبيق كلامًا بعد.") : speechService.transcript)
                    .environment(\.layoutDirection, .leftToRight)

                if !speechService.transcript.isEmpty && speechService.state != .listening {
                    Button(L("عرض التقييم")) { analyze() }
                        .buttonStyle(.borderedProminent)
                }
            }

            if let report {
                Section(L("النتيجة")) {
                    AccessibleProgressView(title: L("النتيجة العامة"), value: report.overall)
                    LabeledContent(L("دقة الكلمات"), value: "\(Int(report.accuracy * 100))٪")
                    LabeledContent(L("اكتمال الجملة"), value: "\(Int(report.completeness * 100))٪")
                    LabeledContent(L("الطلاقة"), value: "\(Int(report.fluency * 100))٪")
                    LabeledContent(L("السرعة"), value: Lf("%@ كلمة في الدقيقة", "\(Int(report.wordsPerMinute))"))
                    Text(L("هذه نتيجة تدريبية تقريبية تعتمد على النص الذي تعرّف إليه النظام والتوقيت. لا تقيس مخارج الحروف قياسًا مخبريًا."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !report.needsPractice.isEmpty {
                    Section(L("كلمات تستحق إعادة المحاولة")) {
                        ForEach(report.needsPractice) { word in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.expected.isEmpty ? word.recognized ?? "" : word.expected)
                                    .font(.headline)
                                    .environment(\.layoutDirection, .leftToRight)
                                Text(word.issue.titleAr).font(.caption.bold())
                                if let tip = word.tipAr {
                                    Text(tip).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }

                if !report.tipsAr.isEmpty {
                    Section(L("ملاحظات")) {
                        ForEach(report.tipsAr, id: \.self) { tip in
                            Label(tip, systemImage: "lightbulb.fill")
                        }
                    }
                }
            }
        }
        .navigationTitle(L("تدريب النطق"))
        .onDisappear { speechService.stop() }
    }

    private func analyze() {
        let value = PronunciationAnalyzer.analyze(
            target: target,
            recognized: speechService.transcript,
            accent: settings.accentVariant,
            duration: speechService.elapsedTime,
            segments: speechService.segments
        )
        report = value
        guard !didRecord else { return }
        didRecord = true
        onComplete?()

        Task {
            await container.learningMemoryRepository.recordPronunciation(value)
            await container.progressRepository.recordSkill(
                .practicalCommunication,
                correct: value.overall >= 0.72,
                at: .now
            )
            for word in value.needsPractice.prefix(3) where !word.expected.isEmpty {
                await container.learningMemoryRepository.recordMistake(.init(
                    id: UUID().uuidString,
                    category: L("النطق"),
                    source: L("تدريب النطق"),
                    prompt: word.expected,
                    learnerAnswer: word.recognized ?? L("لم تُلتقط"),
                    correction: word.expected,
                    explanationAr: word.tipAr ?? L("قل الكلمة وحدها أولًا، ثم ضعها داخل الجملة."),
                    createdAt: .now,
                    reviewCount: 0,
                    resolved: false
                ))
            }
        }
    }
}

struct ListeningLabView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var sentence = "The meeting starts at nine in the morning."
    @State private var answer = ""
    @State private var didRecord = false
    @State private var checked = false

    var body: some View {
        Form {
            Section {
                Text(L("استمع إلى الجملة، ثم اكتب ما سمعته بالإنجليزية."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button(L("تشغيل الجملة")) {
                    textToSpeech.speak(
                        sentence,
                        accent: settings.accentVariant,
                        rate: Float(settings.speechRate)
                    )
                }
                TextField(L("اكتب ما سمعت"), text: $answer, axis: .vertical)
                    .environment(\.layoutDirection, .leftToRight)
                    .onChange(of: answer) { _, _ in checked = false }
                Button(LE("تحقق من إجابتي", "Check my answer")) { check() }
                    .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if checked {
                Section(L("النتيجة")) {
                    AccessibleProgressView(title: L("التطابق"), value: StringSimilarity.score(sentence, answer))
                    Label(LE("حُفظت النتيجة تلقائيًا", "Saved automatically"), systemImage: "checkmark.icloud.fill")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(L("تدريب الاستماع"))
    }

    /// Checking records the attempt straight away (once), so nothing depends on a save button.
    private func check() {
        checked = true
        let score = StringSimilarity.score(sentence, answer)
        AccessibilityNotification.Announcement(LfE("التطابق %@٪", "Match %@%", "\(Int((score * 100).rounded()))")).post()
        guard !didRecord else { return }
        didRecord = true
        Task {
            await container.progressRepository.recordSkill(.listening, correct: score >= 0.82, at: .now)
        }
    }
}

struct SentenceBuilderView: View {
    @State private var subject = "I"
    @State private var verb = "study"
    @State private var complement = "English every day"

    var body: some View {
        Form {
            Section(L("اكتب أجزاء الجملة")) {
                TextField(L("الفاعل"), text: $subject)
                TextField(L("الفعل"), text: $verb)
                TextField(L("بقية الجملة"), text: $complement)
            }
            Section(L("الجملة")) {
                Text("\(subject) \(verb) \(complement).")
                    .font(.title2.bold())
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .navigationTitle(L("بناء الجمل"))
    }
}
