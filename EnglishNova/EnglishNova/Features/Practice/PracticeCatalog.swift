import SwiftUI

/// One way in to a kind of practice. Eight in all, and everything in the app is behind one of them.
struct PracticeDoor: Identifiable {
    enum ID: String, Codable, CaseIterable, Hashable { case talk, listening, reading, speaking, writing, grammar, tests, games }

    let id: ID
    let title: String
    let detail: String
    let icon: String
    let tint: Color
    /// What the planner may suggest at the top of the door.
    let kinds: Set<StudyItem.Kind>
    let options: [PracticeOption]
}

struct PracticeOption: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    /// Screens that had their own row before and are now reached from here.
    var covers: [String] = []
    /// Several short things of the same kind share one row.
    var parts: [PracticeOption] = []
    let screen: @MainActor () -> AnyView

    var all: [PracticeOption] { [self] + parts.flatMap(\.all) }
}

@MainActor
enum PracticeCatalog {
    static let mostOptions = 6

    private static func option<Screen: View>(_ id: String, _ title: String, _ detail: String, _ icon: String, covers: [String] = [],
                                             @ViewBuilder _ screen: @escaping @MainActor () -> Screen) -> PracticeOption {
        PracticeOption(id: id, title: title, detail: detail, icon: icon, covers: covers) { AnyView(screen()) }
    }

    private static func group(_ id: String, _ title: String, _ detail: String, _ icon: String, _ parts: [PracticeOption]) -> PracticeOption {
        PracticeOption(id: id, title: title, detail: detail, icon: icon, parts: parts) { AnyView(PracticeGroupView(title: title, options: parts)) }
    }

    /// Every row, by its id.
    static func names() -> [String: String] {
        var names = Dictionary(doors(.standard).flatMap(\.options).flatMap(\.all).map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        names["news"] = LE("أخبار اليوم بمستواك", "Today's news at your level")
        names["step-practice"] = LE("عشرة أسئلة STEP", "Ten STEP questions")
        return names
    }

    static func screen(_ id: String) -> AnyView? {
        switch id {
        case "news": return AnyView(NewsView())
        case "step-practice": return AnyView(STEPPracticeView())
        // The day opens today's challenge itself, not the list of games.
        case "games": return AnyView(AudioGameView(kind: GameKind.today()))
        default: return doors(.standard).flatMap(\.options).flatMap(\.all).first { $0.id == id }?.screen()
        }
    }

    static func door(_ id: PracticeDoor.ID) -> PracticeDoor {
        switch id {
        case .talk: return talk
        case .listening: return listening
        case .reading: return reading
        case .speaking: return speaking
        case .writing: return writing
        case .grammar: return grammar
        case .tests: return tests
        case .games: return games
        }
    }

    /// In the order of the current rules. A door the rules don't name is still there, at the end.
    static func doors(_ rules: PlanRules = PlanRulesStore.current()) -> [PracticeDoor] {
        let named = rules.doors.compactMap(PracticeDoor.ID.init(rawValue:))
        var seen = Set<PracticeDoor.ID>()
        return (named + PracticeDoor.ID.allCases).filter { seen.insert($0).inserted }.map { door($0) }
    }

    private static var talk: PracticeDoor {
        PracticeDoor(id: .talk, title: LE("تكلّم مع المدرّس", "Talk with the tutor"),
                     detail: LE("مكالمة صوتية أو محادثة مكتوبة، وتمارين مصنوعة لك", "A voice call or a written chat, and exercises made for you"),
                     icon: "phone.bubble.fill", tint: AppTheme.brand, kinds: [.mission, .talk, .career, .scenario, .activity], options: [
            option("live-call", LE("اتصل بمدرّسك", "Call your tutor"), LE("مكالمة مباشرة: يعرف مستواك ويتذكّرك، ويمكنك مقاطعته", "A live call: your tutor knows your level, remembers you, and you can interrupt"), "phone.bubble.fill", covers: ["me.call"]) { LiveTutorCallView() },
            option("voice", LE("محادثة بالصوت", "Speak with the coach"), LE("جملة بعد جملة، مع ملاحظة على كل رد", "One sentence after another, with a note on each reply"), "waveform.badge.mic") { VoiceCoachView() },
            option("tutor", LE("محادثة مكتوبة", "Written chat"), LE("اكتب واسأل، والتصحيح فوري", "Write, ask, and get corrections at once"), "bubble.left.and.bubble.right.fill") { TutorView() },
            option("scenarios", L("مواقف محادثة"), LE("مطعم، مطار، عمل، وغيرها", "Restaurant, airport, work and more"), "person.2.wave.2.fill") { ConversationStudioView() },
            option("custom", LE("تمارين في موضوع تختاره", "Exercises on your own topic"), LE("اكتب الموضوع، أو خذها من أخطائك الأخيرة", "Type a topic, or take them from your latest mistakes"), "wand.and.stars") { AIExerciseView() },
            option("coach", LE("مدرّبك", "Your coach"), LE("سبب أخطائك وعلاجها، ومكان تخبره فيه عن هدفك", "Why your mistakes happen, the cure, and a place to say what you want"), "sparkles", covers: ["me.coach"]) { CoachFileView() }
        ])
    }

    private static var listening: PracticeDoor {
        PracticeDoor(id: .listening, title: LE("الاستماع", "Listening"), detail: LE("حلقات وكتب ومواقف حقيقية بمستواك", "Episodes, books and real situations at your level"),
                     icon: "headphones", tint: AppTheme.accentTeal, kinds: [.situation, .episode, .part, .activity], options: [
            option("library", LE("مكتبة الاستماع", "Listening library"), LE("بودكاست وكتب ومسلسل وأخبار اليوم", "Podcasts, books, a drama series and today's news"), "books.vertical.fill") { LibraryView() },
            option("situations", LE("مواقف واقعية", "Real-life listening"), LE("أربعون حوارًا تسمعها أولًا دون النص", "Forty conversations, heard first without the text"), "ear.and.waveform") { SituationsView() },
            option("audio-lessons", LE("دروس والهاتف مقفل", "Lessons with the phone locked"), LE("في السيارة أو المشي، وبصوتك فقط إن أردت", "In the car or walking, by voice alone if you like"), "lock.fill") { AudioLessonsView() },
            option("daily-episode", LE("حلقتك اليومية", "Your daily episode"), LE("بودكاست قصير جديد كل يوم", "A short new podcast every day"), "headphones") { DailyEpisodeView() },
            group("hear-write", LE("اكتب ما تسمعه", "Write what you hear"), LE("إملاء وتدريبات فهم قصيرة", "Dictation and short comprehension practice"), "pencil.and.outline", [
                option("dictation", L("إملاء"), LE("استمع إلى جمل واكتبها", "Listen to sentences and write them"), "pencil.and.outline") { DictationChallengeView() },
                option("listening", L("تدريب الاستماع"), LE("ست جمل من مستواك تسمعها وتكتبها", "Six sentences at your level to hear and write"), "ear.fill") { ListeningLabView() },
                option("skills-listening", LE("مقاطع قصيرة بأسئلة", "Short passages with questions"), LE("تعمل دون إنترنت", "They work offline"), "headphones", covers: ["skills"]) { ListeningComprehensionLabView() }
            ])
        ])
    }

    private static var reading: PracticeDoor {
        PracticeDoor(id: .reading, title: LE("القراءة", "Reading"), detail: LE("مقالات وقصص، وشرح أي نص عندك", "Articles and stories, and help with any text of yours"),
                     icon: "book.fill", tint: AppTheme.brandSecondary, kinds: [.article, .foundation, .story, .own, .mytext, .activity], options: [
            option("articles", LE("مقالات بمستواك", "Articles at your level"), LE("ستون مقالًا بأسئلتها", "Sixty articles with their questions"), "doc.richtext") { ArticlesView() },
            option("stories", LE("القصص", "Stories"), LE("قصص تختار نهايتها، وأخرى تقرؤها بأسئلة", "Stories whose ending you choose, and others to read with questions"), "book.pages.fill") { StoryLibraryView() },
            option("own-text", LE("حوّل نصك إلى درس", "Turn your text into a lesson"), LE("مقال تلصقه أو ملف تختاره", "An article you paste or a file you choose"), "doc.text.fill") { ImportTextView() },
            group("explain-any", LE("اشرح نصًا أو كلمة", "Explain a text or a word"), LE("صوّر لافتة، أو الصق نصًا، أو اكتب كلمة", "Photograph a sign, paste a text or write a word"), "text.viewfinder", [
                option("explain-text", LE("اشرح أي نص", "Explain any text"), LE("ترجمة وشرح لما تصوّره أو تلصقه", "A translation and explanation of what you photograph or paste"), "text.viewfinder") { ExplainTextView() },
                option("explain", L("شرح كلمة أو قاعدة"), LE("اسأل عن أي كلمة أو قاعدة", "Ask about any word or rule"), "sparkles") { ExplainView() }
            ]),
            option("skills-reading", LE("نصوص قصيرة بأسئلة", "Short texts with questions"), LE("تعمل دون إنترنت", "They work offline"), "text.book.closed.fill", covers: ["skills"]) { ReadingComprehensionLabView() },
            option("braille", LE("القراءة بنقاط برايل الإنجليزية", "English braille"), LE("الحروف والاختصارات الشائعة على السطر الإلكتروني", "Letters and common wordsigns, on a braille display"), "circle.grid.2x2.fill", covers: ["tracks"]) { BrailleTrackView() }
        ])
    }

    private static var speaking: PracticeDoor {
        PracticeDoor(id: .speaking, title: LE("النطق والتكلم", "Pronunciation and speaking"), detail: LE("أصوات ونغمة ومواقف تتكلم فيها", "Sounds, tune, and situations to speak in"),
                     icon: "waveform.and.mic", tint: AppTheme.streak, kinds: [.drill, .mission, .talk, .sound, .rhythm, .activity], options: [
            option("missions", LE("مهمات تكلّم", "Speaking missions"), LE("ثمانون موقفًا، كل موقف ثلاث مرات بوقت أقصر", "Eighty situations, each three times with less time"), "person.wave.2.fill") { MissionsView() },
            group("hard-sounds", LE("الأصوات الصعبة", "Difficult sounds"), LE("p وb، وth، وغيرها: وحدها ثم داخل الجمل", "p and b, th and more: alone, then inside sentences"), "mouth.fill", [
                option("sounds", LE("أصوات يصعب نطقها", "Hard sounds"), LE("كيف يخرج الصوت، ثم تسمعه، ثم تقوله", "How it is made, then hear it, then say it"), "mouth.fill") { SoundCourseView() },
                option("sound-drills", LE("الأصوات الصعبة داخل الجمل", "Hard sounds in sentences"), LE("عشرون تدريبًا", "Twenty drills"), "waveform.and.mic") { SoundDrillsView() }
            ]),
            option("rhythm", LE("النبر والنغمة والكلام السريع", "Stress, tune and fast speech"), LE("لتُفهم من أول مرة", "To be understood the first time"), "waveform.path") { RhythmCourseView() },
            group("repeat", LE("ردّد وقلّد", "Repeat and imitate"), LE("جمل من دروسك، مع تقييم", "Sentences from your lessons, with a result"), "person.2.wave.2.fill", [
                option("shadowing", LE("قلّد النطق", "Imitate the pronunciation"), LE("قلّد جملًا من دروسك واعرف ما يحتاج تدريبًا", "Imitate sentences from your lessons and find what needs work"), "person.wave.2.fill") { ShadowingCoachView() },
                option("pronunciation", LE("قل جملة من عندك", "Say a sentence of your own"), LE("واعرف الكلمات التي تحتاج تدريبًا", "And see which words need work"), "text.bubble.fill") { PronunciationLabView() },
                option("echo", LE("ترديد في اللحظة نفسها", "Speak along"), LE("تكلّم مع الصوت نفسه، بالسماعة", "Talk together with the voice, with earphones"), "earbuds") { EchoShadowingView() }
            ]),
            option("one-minute", LE("دقيقة بلا توقف", "One minute non-stop"), LE("تُقاس سرعتك وصمتك من التسجيل نفسه", "Your speed and pauses, measured from the recording"), "speedometer") { OneMinuteTalkView() },
            option("voice-diary", LE("صوتي كل شهر", "My voice each month"), LE("سجّل النص نفسه واسمع الفرق", "Record the same text and hear the difference"), "calendar.badge.clock") { VoiceDiaryView() }
        ])
    }

    private static var writing: PracticeDoor {
        PracticeDoor(id: .writing, title: LE("الكتابة", "Writing"), detail: LE("من الجملة إلى المقال، مع تصحيح", "From a sentence to an essay, with corrections"),
                     icon: "pencil.line", tint: AppTheme.brand, kinds: [.writing, .produce, .activity], options: [
            option("writing-course", LE("تعلّم الكتابة", "Learn to write"), LE("ستون درسًا: خطة ونموذج ومسودة وقائمة تحقق", "Sixty lessons: plan, model, draft and checklist"), "pencil.line") { WritingCourseView() },
            option("produce", LE("اكتب الجملة بنفسك", "Write the sentence yourself"), LE("ترجمة وتصحيح وردود، دون خيارات جاهزة", "Translate, correct and reply, with nothing to choose from"), "square.and.pencil") { ProduceSetsView() },
            option("writing", LE("صحّح ما كتبته", "Correct what I wrote"), LE("اكتب فقرة واحصل على تقييم وتصحيح", "Write a paragraph and get feedback"), "pencil.and.scribble") { WritingCoachView() },
            option("sentences", LE("رتّب الجملة", "Build the sentence"), LE("ترى المعنى وتختار الكلمات بترتيبها", "See the meaning and choose the words in order"), "text.word.spacing") { SentenceBuilderView() },
            option("writing-studio", LE("رسائل وتقارير", "Letters and reports"), LE("مواضيع بتقييم يعمل دون إنترنت", "Topics with feedback that works offline"), "envelope.open.fill", covers: ["skills"]) { WritingStudioView() }
        ])
    }

    private static var grammar: PracticeDoor {
        PracticeDoor(id: .grammar, title: LE("القواعد والكلمات", "Grammar and words"), detail: LE("قواعد خطوة خطوة، والكلمات الأكثر استخدامًا", "Rules step by step, and the most-used words"),
                     icon: "textformat", tint: AppTheme.accentTeal, kinds: [.grammar, .contrast, .words, .phrases, .made], options: [
            group("grammar-all", LE("القواعد خطوة خطوة", "Grammar step by step"), LE("ستون درسًا، ومقارنة مع العربية، ومرجع سريع", "Sixty lessons, a comparison with Arabic and a quick reference"), "textformat", [
                option("grammar-course", LE("دروس القواعد", "Grammar lessons"), LE("تكتب القاعدة بنفسك، ثم تُختبر بها بعد أيام", "Write each rule yourself, then be tested on it days later"), "textformat") { GrammarCourseView() },
                option("contrast", LE("قواعد بالمقارنة مع العربية", "Grammar compared with Arabic"), LE("لماذا نخطئ هنا، وكيف نتجنب الخطأ", "Why we slip here, and how to avoid it"), "arrow.left.arrow.right", covers: ["tracks"]) { ContrastView() },
                option("grammar", L("مرجع القواعد"), LE("القاعدة وأمثلتها في صفحة واحدة", "Each rule and its examples on one page"), "function") { GrammarLibraryView() }
            ]),
            option("top-words", LE("الكلمات الأكثر استخدامًا", "Most-used words"), LE("عشر كلمات في كل مجموعة، داخل عبارات حقيقية", "Ten in each set, inside real phrases"), "text.book.closed.fill", covers: ["tracks"]) { ExtraWordsView() },
            option("phrases", LE("تعابير وعبارات جاهزة", "Expressions and ready phrases"), LE("بمعانيها الحقيقية ومواقف استخدامها", "With real meanings and when to use them"), "quote.bubble.fill", covers: ["tracks"]) { PhraseSetsView() },
            option("letters", LE("الحروف والأصوات والتهجئة", "Letters, sounds and spelling"), LE("لمن يبدأ القراءة من الصفر", "For anyone starting to read from zero"), "textformat.abc", covers: ["tracks"]) { FoundationTrackView() },
            option("remedial", LE("تدرّب على أخطائك", "Practise your mistakes"), LE("تعود إليك حتى تتقنها", "They come back until you master them"), "arrow.uturn.backward.circle.fill", covers: ["me.mistakes"]) { RemedialPracticeView() },
            option("careers", LE("الإنجليزية لمهنتك", "English for your job"), LE("أعمال وصحة وتقنية وسفر", "Business, health, technology and travel"), "briefcase.fill", covers: ["tracks"]) { CareerTracksView() }
        ])
    }

    private static var tests: PracticeDoor {
        PracticeDoor(id: .tests, title: LE("الاختبارات", "Tests"), detail: LE("مستواك، وIELTS، وSTEP، والمقابلات", "Your level, IELTS, STEP and interviews"),
                     icon: "checkmark.seal.fill", tint: AppTheme.gold, kinds: [], options: [
            option("placement", L("اختبار تحديد المستوى"), LE("يدخل في يومك في وقته، ويمكنك أخذه الآن", "It joins your day when it is time, and you can take it now"), "chart.bar.doc.horizontal") { PlacementTestView(startingLevel: DayPlanStore.shared.level) },
            option("mock", LE("اختبار IELTS تجريبي", "IELTS mock test"), LE("استماع أو قراءة بتوقيت حقيقي", "Timed listening or reading"), "stopwatch.fill") { MockExamHubView() },
            option("ielts6", LE("الوصول إلى 6.0 في IELTS", "Reach 6.0 in IELTS"), LE("منهج مكثف بخطته ومؤشر جاهزيته", "An intensive programme with its plan and readiness"), "scope") { IELTSBandSixView() },
            option("step-forms", LE("نماذج STEP كاملة", "Full STEP tests"), LE("مئة سؤال موزعة كالاختبار الحقيقي", "A hundred questions, divided like the real test"), "doc.text.fill", covers: ["tracks"]) { STEPFormsView() },
            option("prep", LE("STEP والمقابلات والمحادثة", "STEP, interviews and speaking"), LE("أسئلة STEP قصيرة، ومقابلات عمل، ومحادثة IELTS", "Short STEP questions, job interviews and IELTS speaking"), "doc.text.magnifyingglass") { AdvancedPreparationHubView() },
            option("pathways", LE("هدفك من التعلّم", "Your reason for learning"), LE("طلاقة، أو عمل، أو IELTS، أو STEP", "Fluency, work, IELTS or STEP"), "signpost.right.fill") { LearningPathwaysView() }
        ])
    }

    private static var games: PracticeDoor {
        PracticeDoor(id: .games, title: LE("الألعاب والقصص", "Games and stories"), detail: LE("تعلّم خفيف حين تريد أن ترتاح", "Light learning for when you want a break"),
                     icon: "gamecontroller.fill", tint: AppTheme.brandSecondary, kinds: [], options: [
            option("games", LE("ألعاب صوتية", "Audio games"), LE("ست ألعاب، وتحدٍّ كل يوم", "Six games and a daily challenge"), "gamecontroller.fill") { AudioGamesView() },
            option("story-adventure", LE("قصة تفاعلية", "Interactive story"), LE("أنت تختار ماذا يحدث", "You choose what happens"), "theatermasks.fill") { StoryAdventureView() },
            option("five", L("خمس دقائق"), LE("جولة سريعة من أسئلة متنوعة", "A quick round of mixed questions"), "timer") { FiveMinuteChallengeView() }
        ])
    }
}

/// A new learner meets one new door a day. Nothing is locked: "Show everything" and search are always there.
enum FirstWeek {
    static let startKey = "firstWeek.start", seenKey = "firstWeek.seen", allKey = "firstWeek.all"
    static let order: [PracticeDoor.ID] = [.grammar, .listening, .speaking, .reading, .writing, .talk, .games, .tests]
    /// Doors on the first day.
    static let atFirst = 2

    static func begin(_ defaults: UserDefaults = .standard, now: Date = .now) { defaults.set(DayPlanStore.dayKey(now), forKey: startKey) }

    static func day(_ defaults: UserDefaults = .standard, now: Date = .now) -> Int? {
        guard !defaults.bool(forKey: allKey), let key = defaults.string(forKey: startKey), let start = DayPlanStore.date(of: key) else { return nil }
        let day = (Calendar.current.dateComponents([.day], from: start, to: now.startOfDay).day ?? 0) + 1
        return (1...(order.count - atFirst + 1)).contains(day) ? day : nil
    }

    /// Nil when everything is shown.
    static func doors(_ defaults: UserDefaults = .standard, now: Date = .now) -> [PracticeDoor.ID]? { day(defaults, now: now).map { Array(order.prefix(atFirst + $0 - 1)) } }

    /// The door that opened today, from the second day.
    static func newDoor(_ defaults: UserDefaults = .standard, now: Date = .now) -> PracticeDoor.ID? {
        guard let day = day(defaults, now: now), day > 1 else { return nil }
        return doors(defaults, now: now)?.last
    }
}
