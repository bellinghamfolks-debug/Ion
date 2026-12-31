import SwiftUI

/// Opens the content a plan item points to.
struct StudyItemScreen: View {
    let item: StudyItem
    var lesson: Lesson?
    @EnvironmentObject private var container: AppContainer
    @State private var screen: AnyView?

    var body: some View {
        Group {
            if let screen { screen } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .task { if screen == nil { screen = await open() } }
    }

    private func open() async -> AnyView {
        let store = LibraryStore.shared
        switch item.kind {
        case .review: return AnyView(DayReviewView(minutes: item.minutes))
        case .lesson: if let lesson { return AnyView(LessonPlayerView(lesson: lesson, part: item.part)) }
        case .lessonReview:
            if let catalog = try? await container.courseRepository.catalog(),
               let candidate = LessonReviewEngine.allCandidates(catalog: catalog, snapshot: await container.progressRepository.snapshot(), now: .now).first(where: { $0.id == item.id }) {
                return AnyView(LessonReviewSessionView(candidate: candidate))
            }
        case .target: if let topic = TargetTopic(rawValue: item.id) { return AnyView(TargetPracticeView(topic: topic)) }
        case .mistakes: return AnyView(RemedialPracticeView())
        case .say: return AnyView(SayItView())
        case .recall: return AnyView(RecallView())
        case .tutor: return AnyView(LiveTutorCallView(lesson: DayPlanStore.shared.lessonOfTheDay))
        case .exam: return examScreen
        case .check:
            if let rule = await store.grammar().first(where: { $0.id == item.id }) {
                return AnyView(LaterCheckView(id: rule.id, title: rule.title, titleAr: rule.titleAr, level: rule.level, domain: .grammar, tasks: rule.later))
            }
            if let set = await store.produceSets().first(where: { $0.id == item.id }) {
                return AnyView(LaterCheckView(id: set.id, title: set.title, titleAr: set.titleAr, level: set.level, domain: .writing, tasks: LaterCheckView.sample(set.produce, id: set.id)))
            }
        case .unitTest, .unitCheck:
            for level in (try? await container.courseRepository.catalog())?.levels ?? [] {
                if let unit = level.units.first(where: { $0.id == item.id }) { return AnyView(UnitTestView(unit: unit, level: level.level)) }
            }
        case .scenario: if let x = ConversationLibrary.scenarios.first(where: { $0.id == item.id }) { return AnyView(ConversationSessionView(scenario: x)) }
        case .story:
            if let x = InteractiveStoryLibrary.stories.first(where: { $0.id == item.id }) { return AnyView(InteractiveStoryPlayerView(story: x)) }
            if let x = ReferenceLibrary.stories.first(where: { $0.recordID == item.id }) { return AnyView(StoryReaderView(story: x)) }
        case .sound: if let x = await store.sounds().first(where: { $0.id == item.id }) { return AnyView(SoundLessonView(lesson: x)) }
        case .rhythm:
            if let x = await store.stress().first(where: { $0.id == item.id }) { return AnyView(StressLessonView(lesson: x)) }
            if let x = await store.fastSpeech().first(where: { $0.id == item.id }) { return AnyView(FastSpeechView(lesson: x)) }
        case .own: if let x = ImportedPieces.all().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x, domain: .reading)) }
        case .interview: if let x = AdvancedPracticeLibrary.interviewQuestions.first(where: { $0.id == item.id }) { return AnyView(InterviewQuestionView(question: x)) }
        case .stepForm:
            let forms = await store.stepForms()
            if let index = forms.firstIndex(where: { $0.id == item.id }) { return AnyView(STEPTestView(form: forms[index], number: index + 1)) }
        case .activity, .game: if let view = PracticeCatalog.screen(item.id) { return view }
        case .project: if let level = CEFRLevel(rawValue: item.id) { return AnyView(LevelProjectView(level: level)) }
        case .levelTest: return AnyView(PlacementTestView(startingLevel: CEFRLevel(rawValue: item.id) ?? container.session.selectedLevel))
        case .made: if let set = CoachGuideStore.shared.guide?.sets?.first(where: { $0.id == item.id }) { return AnyView(MadeSetView(set: set)) }
        case .mytext: if let text = CoachGuideStore.shared.guide?.texts?.first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: text.library, domain: .reading)) }
        case .probe: if let rule = await store.grammar().first(where: { $0.id == item.id }) { return AnyView(ProbeView(rule: rule)) }
        case .surprise: return AnyView(SurpriseView())
        case .foundation: if let x = await store.foundation().first(where: { $0.id == item.id }) { return AnyView(FoundationLessonView(lesson: x)) }
        case .grammar: if let x = await store.grammar().first(where: { $0.id == item.id }) { return AnyView(GrammarLessonView(lesson: x)) }
        case .contrast: if let x = await store.contrast().first(where: { $0.id == item.id }) { return AnyView(ContrastLessonView(lesson: x)) }
        case .produce: if let x = await store.produceSets().first(where: { $0.id == item.id }) { return AnyView(ProduceSetView(set: x)) }
        case .writing: if let x = await store.writing().first(where: { $0.id == item.id }) { return AnyView(WritingLessonView(lesson: x)) }
        case .article: if let x = await store.articles().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x.piece, domain: .reading)) }
        case .situation: if let x = await store.situations().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x, hearFirst: true)) }
        case .episode: if let x = await store.podcasts().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x)) }
        case .part:
            for series in await store.seasons() + store.books() {
                if let index = series.parts.firstIndex(where: { $0.id == item.id }) {
                    return AnyView(PieceView(piece: series.parts[index], following: Array(series.parts.dropFirst(index + 1))))
                }
            }
        case .career: if let x = await store.careers().first(where: { $0.id == item.id }) { return AnyView(PieceView(piece: x, domain: .speaking)) }
        case .mission: if let x = await store.missions().first(where: { $0.id == item.id }) { return AnyView(MissionView(mission: x)) }
        case .drill: if let x = await store.drills().first(where: { $0.id == item.id }) { return AnyView(SoundDrillView(drill: x)) }
        case .talk: return AnyView(OneMinuteTalkView())
        case .words: if let x = await store.wordSets().first(where: { $0.id == item.id }) { return AnyView(ExtraWordSetView(words: x.words)) }
        case .phrases: if let x = await store.phrases().first(where: { $0.id == item.id }) { return AnyView(PhraseSetView(phrases: x)) }
        }
        return AnyView(ContentUnavailableView(LE("لم نجد هذا النشاط", "This activity wasn't found"), systemImage: "questionmark.circle",
                                              description: Text(LE("ارجع وتخطَّ هذه الخطوة أو غيّرها.", "Go back and skip this step or change it."))))
    }

    /// The parts of the IELTS plan.
    private var examScreen: AnyView {
        switch item.id {
        case "listening": return AnyView(IELTSObjectivePracticeView(section: .listening))
        case "reading": return AnyView(IELTSObjectivePracticeView(section: .reading))
        case "writing": return AnyView(IELTSWritingPracticeView())
        case "speaking": return AnyView(IELTSSpeakingSimulatorView())
        case "correction": return AnyView(MistakeNotebookView())
        case "mock": return AnyView(MockExamHubView())
        default: return AnyView(IELTSBandSixView())
        }
    }
}

extension StudyItem.Kind {
    var title: String {
        switch self {
        case .review: return LE("مراجعة الكلمات", "Word review")
        case .check, .unitCheck: return LE("اختبار التثبيت", "Second check")
        case .unitTest: return LE("اختبار إتقان الوحدة", "Unit mastery test")
        case .lesson: return LE("درس جديد", "New lesson")
        case .lessonReview: return LE("مراجعة درس", "Lesson review")
        case .target: return LE("هدفك", "Your goal")
        case .mistakes: return LE("أخطاؤك", "Your mistakes")
        case .say: return LE("تكلّم", "Speak")
        case .tutor: return LE("مكالمة", "A call")
        case .recall: return LE("من ذاكرتك", "From memory")
        case .exam: return "IELTS"
        case .project: return LE("مشروع المستوى", "Level project")
        case .levelTest: return LE("اختبار المستوى", "Level test")
        case .made: return LE("كتبه لك مدرّبك", "Written by your coach")
        case .mytext: return LE("نص لك أنت", "A text for you")
        case .scenario: return LE("محادثة", "Conversation")
        case .story: return LE("قصة", "Story")
        case .sound: return LE("صوت صعب", "A hard sound")
        case .rhythm: return LE("نبر ونغمة", "Stress and tune")
        case .own: return LE("من نصوصك", "From your own texts")
        case .interview: return LE("سؤال مقابلة", "Interview question")
        case .stepForm: return "STEP"
        case .activity: return LE("تدريب", "Practice")
        case .game: return LE("لعبة", "Game")
        case .probe: return LE("نتأكد من الأساس", "Checking the base")
        case .surprise: return LE("على غير موعد", "Without warning")
        case .foundation: return LE("الحروف والأصوات", "Letters and sounds")
        case .grammar: return LE("قواعد", "Grammar")
        case .contrast: return LE("بين العربية والإنجليزية", "Arabic and English")
        case .produce: return LE("اكتب الجملة بنفسك", "Write the sentence yourself")
        case .writing: return LE("درس كتابة", "Writing lesson")
        case .article: return LE("قراءة", "Reading")
        case .situation: return LE("موقف واقعي", "Real-life listening")
        case .episode: return LE("حلقة استماع", "Podcast episode")
        case .part: return LE("كتاب أو مسلسل", "Book or series")
        case .career: return LE("موقف من العمل", "Work situation")
        case .mission: return LE("مهمة تكلّم", "Speaking mission")
        case .drill: return LE("نطق داخل الجمل", "Sounds in sentences")
        case .talk: return LE("طلاقة", "Fluency")
        case .words: return LE("كلمات جديدة", "New words")
        case .phrases: return LE("تعابير", "Expressions")
        }
    }

    var icon: String {
        switch self {
        case .review: return "rectangle.stack.fill"
        case .check, .unitCheck, .unitTest: return "seal"
        case .lesson: return "play.circle.fill"
        case .lessonReview: return "arrow.triangle.2.circlepath"
        case .target: return "scope"
        case .mistakes: return "arrow.uturn.backward"
        case .say: return "mic.fill"
        case .tutor: return "phone.bubble.fill"
        case .recall: return "brain.head.profile"
        case .exam: return "graduationcap.fill"
        case .project: return "flag.checkered"
        case .levelTest: return "ruler.fill"
        case .made: return "person.crop.circle.badge.checkmark"
        case .mytext: return "heart.text.square.fill"
        case .scenario: return "person.2.wave.2.fill"
        case .story: return "book.pages.fill"
        case .sound: return "mouth.fill"
        case .rhythm: return "waveform.path"
        case .own: return "doc.text.fill"
        case .interview: return "briefcase.fill"
        case .stepForm: return "doc.text.magnifyingglass"
        case .activity: return "figure.mind.and.body"
        case .game: return "gamecontroller.fill"
        case .probe: return "stethoscope"
        case .surprise: return "questionmark.bubble.fill"
        case .foundation: return "textformat.abc"
        case .grammar: return "textformat"
        case .contrast: return "arrow.left.arrow.right"
        case .produce: return "square.and.pencil"
        case .writing: return "pencil.line"
        case .article: return "doc.richtext"
        case .situation: return "ear.and.waveform"
        case .episode: return "headphones"
        case .part: return "book.fill"
        case .career: return "briefcase.fill"
        case .mission: return "person.wave.2.fill"
        case .drill: return "waveform.and.mic"
        case .talk: return "speedometer"
        case .words: return "text.book.closed.fill"
        case .phrases: return "quote.bubble.fill"
        }
    }
}
