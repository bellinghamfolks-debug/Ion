import SwiftUI

/// Sixty grammar lessons from A1 to C1. Each is explained, written ten times, and checked again days later.
struct GrammarCourseView: View {
    @State private var lessons: [GrammarLesson] = []

    var body: some View {
        CourseList(items: lessons.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr) }, icon: "textformat") { id in
            if let lesson = lessons.first(where: { $0.id == id }) { GrammarLessonView(lesson: lesson) }
        }
        .diagnosticsScreen("GrammarCourse")
        .navigationTitle(LE("دروس القواعد", "Grammar lessons"))
        .task { lessons = await LibraryStore.shared.grammar() }
    }
}

struct GrammarLessonView: View {
    let lesson: GrammarLesson
    @EnvironmentObject private var container: AppContainer
    @State private var quizScore: Double?
    @State private var stage: DelayedMastery.Stage = .new
    @State private var grade: KnowledgeGrade = .unseen
    @State private var belief = 0.0
    @State private var certainty = 0.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: lesson.title, titleAr: lesson.titleAr, level: lesson.level)
                if let label = DelayedMastery.label(stage) { Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accentTeal) }
                if grade > .unseen {
                    Text(LfE("درجة إتقانك %@ من 6: %@.", "Your mastery is %@ of 6: %@.", "\(grade.rawValue)", grade.title) + " " + (certainty < 0.5
                         ? LE("إجاباتك فيها قليلة، فلا نحكم بعد بثقة.", "There are few answers so far, so we can't judge with confidence yet.")
                         : LfE("احتمال أنك تعرفها الآن %@٪، وثقتنا في هذا الحكم %@٪.", "The chance that you know it now is %@%, and we are %@% sure of that.",
                               "\(Int((belief * 100).rounded()))", "\(Int((certainty * 100).rounded()))")))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if stage.isAsked {
                    NavigationLink { LaterCheckView(id: lesson.id, title: lesson.title, titleAr: lesson.titleAr, level: lesson.level, domain: .grammar, tasks: lesson.later) } label: {
                        Label(LE("ابدأ اختبار التثبيت قبل قراءة الشرح", "Take the second check before reading the explanation"), systemImage: "checkmark.seal")
                            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.borderedProminent)
                }
                ForEach(lesson.explain, id: \.self) { SpokenEnglish($0) }
                InfoCard(title: LE("متى تستخدم كل صيغة", "When to use each form"), systemImage: "list.bullet") {
                    ForEach(lesson.forms, id: \.self) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            SpokenEnglish(item.form).fontWeight(.semibold)
                            SpokenEnglish(item.when).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                InfoCard(title: LE("أمثلة", "Examples"), systemImage: "text.quote") { ForEach(lesson.examples) { WordRow(english: $0.en, arabic: $0.ar) } }
                InfoCard(title: LE("أخطاء شائعة", "Common mistakes"), systemImage: "exclamationmark.bubble.fill", tint: AppTheme.streak) {
                    ForEach(lesson.mistakes) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            SpokenEnglish(LfE("خطأ: %@", "Wrong: %@", item.wrong))
                            SpokenEnglish(LfE("الصواب: %@", "Right: %@", item.right)).fontWeight(.semibold)
                            SpokenEnglish(item.whyAr).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                QuizBlock(questions: lesson.quiz, title: LE("تأكد أنك فهمت", "Make sure you got it")) { quizScore = $0 }
                ProduceBlock(tasks: lesson.produce, source: lesson.titleAr) { finish($0) }
                InfoCard(title: LE("استخدمها في حديث", "Use it in a conversation"), systemImage: "phone.bubble.fill") {
                    Text(LE("يسألك المدرّس عن حياتك أسئلة تحتاج هذه القاعدة، ويصحح لك فيها.", "Your teacher asks about your life in ways that need this rule, and corrects you on it."))
                    NavigationLink(LE("اتصل بمدرّسك", "Call your tutor")) { LiveTutorCallView(customScenario: Self.scenario(lesson)) }.frame(minHeight: 44)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("GrammarLesson")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await refresh() } }
    }

    /// At most 500 characters reach the teacher.
    static func scenario(_ lesson: GrammarLesson) -> String {
        let models = lesson.examples.prefix(2).map { "\"\($0.en)\"" }.joined(separator: " ")
        return String("A relaxed chat to practice one grammar rule: \(lesson.title). The tutor asks about the learner's real life so that every answer needs this rule, and corrects this rule first. Model sentences: \(models)".prefix(490))
    }

    private func refresh() async {
        let states = await container.progressRepository.snapshot().knowledgeStates, id = LibraryBookmarks.knowledgeID(lesson.id)
        stage = DelayedMastery.stage(id, in: states)
        grade = KnowledgeGrade.of(id, in: states)
        belief = Belief.ofRule(lesson.id, in: states)
        certainty = Certainty.of(asked: [id, DelayedMastery.laterID(id), Diagnosis.probeID(lesson.id)].compactMap { states[$0] }).share
    }

    /// Writing the rule counts far more than recognising it.
    private func finish(_ written: Double) {
        let score = quizScore.map { $0 * 0.25 + written * 0.75 } ?? written
        Task {
            await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .grammar, level: lesson.level, score: score, minutes: 15)
            await refresh()
        }
    }
}
