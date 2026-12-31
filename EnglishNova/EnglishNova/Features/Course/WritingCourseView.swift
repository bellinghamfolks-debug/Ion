import SwiftUI

/// Sixty writing lessons: from one true sentence to a reasoned essay.
struct WritingCourseView: View {
    @State private var lessons: [WritingLesson] = []

    var body: some View {
        CourseList(items: lessons.map { CourseItem(id: $0.id, level: $0.level, title: $0.title, titleAr: $0.titleAr) }, icon: "pencil.line", usesChecks: false) { id in
            if let lesson = lessons.first(where: { $0.id == id }) { WritingLessonView(lesson: lesson) }
        }
        .diagnosticsScreen("WritingCourse")
        .navigationTitle(LE("تعلّم الكتابة", "Learn to write"))
        .task { lessons = await LibraryStore.shared.writing() }
    }
}

/// Plan, model, exercises, then the learner's own text with its checklist. The assistant's correction is optional.
struct WritingLessonView: View {
    let lesson: WritingLesson
    @EnvironmentObject private var container: AppContainer
    @State private var draft = ""
    @State private var ticked: Set<String> = []
    @State private var handedIn: Double?
    @State private var comeback: [VocabularyWord] = []

    private var results: [(check: WritingLesson.Check, passes: Bool)] {
        lesson.checks.map { ($0, WritingCheck.passes($0.test, in: draft) ?? ticked.contains($0.id)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: lesson.title, titleAr: lesson.titleAr, level: lesson.level)
                SpokenEnglish(lesson.goalAr)
                InfoCard(title: LE("المهمة", "Your task"), systemImage: "flag.fill") { SpokenEnglish(lesson.task).font(.headline) }
                InfoCard(title: LE("خطط قبل أن تكتب", "Plan before you write"), systemImage: "list.number") {
                    ForEach(Array(lesson.plan.enumerated()), id: \.offset) { number, step in SpokenEnglish("\(number + 1). \(step)") }
                }
                InfoCard(title: LE("عبارات تساعدك", "Phrases that help"), systemImage: "quote.bubble.fill") { ForEach(lesson.phrases) { WordRow(english: $0.en, arabic: $0.ar) } }
                InfoCard(title: LE("نموذج جيد", "A good model"), systemImage: "hand.thumbsup.fill", tint: AppTheme.success) { ForEach(lesson.good, id: \.self) { SpokenEnglish($0) } }
                InfoCard(title: LE("نموذج ضعيف للمقارنة", "A weak one, to compare"), systemImage: "hand.thumbsdown.fill", tint: AppTheme.streak) {
                    ForEach(lesson.weak, id: \.self) { SpokenEnglish($0) }
                    Text(LE("ما الفرق؟", "What is the difference?")).font(.headline)
                    ForEach(lesson.differences, id: \.self) { SpokenEnglish($0) }
                }
                ProduceBlock(tasks: lesson.produce, title: LE("تمرّن قبل المسودة", "Warm up for your draft"), source: lesson.titleAr)
                draftCard
                if handedIn != nil { next }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("WritingLesson")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if draft.isEmpty { draft = WritingDrafts.text(lesson.id) } }
        .onChange(of: draft) { _, text in WritingDrafts.save(text, id: lesson.id) }
        .task {
            let cards = await container.vocabularyRepository.allCards().filter { !ProgressForecast.isMastered($0) && $0.lastReviewedAt != nil }
            comeback = cards.sorted { ($0.lastReviewedAt ?? .distantPast) > ($1.lastReviewedAt ?? .distantPast) }.prefix(3).map(\.word)
        }
    }

    private var draftCard: some View {
        InfoCard(title: LE("مسودتك", "Your draft"), systemImage: "square.and.pencil") {
            TextEditor(text: $draft)
                .frame(minHeight: 180)
                .environment(\.layoutDirection, .leftToRight)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel(LE("مسودتك بالإنجليزية", "Your draft in English"))
                .accessibilityIdentifier("writing.draft")
            Text(LfE("%@ كلمة. تُحفظ المسودة في جهازك وحده.", "%@ words. The draft is saved on this device only.", "\(WritingCheck.wordCount(draft))")).font(.footnote).foregroundStyle(.secondary)
            if !comeback.isEmpty {
                Text(LE("من كلماتك الأخيرة. حاول أن تستخدم واحدة إن ناسبت:", "From your recent words. Use one if it fits:")).font(.subheadline.weight(.semibold))
                ForEach(comeback) { word in
                    SpokenEnglish("\(word.english) = \(word.arabic)" + (uses(word) ? LE("، استخدمتها", ", used") : ""))
                }
            }
            Text(LE("قائمة التحقق", "Checklist")).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(results, id: \.check.id) { check, passes in
                if WritingCheck.passes(check.test, in: draft) == nil {
                    Toggle(isOn: Binding(get: { ticked.contains(check.id) }, set: { if $0 { ticked.insert(check.id) } else { ticked.remove(check.id) } })) { SpokenEnglish(check.ar) }
                } else {
                    HStack(alignment: .top) {
                        Image(systemName: passes ? "checkmark.circle.fill" : "circle").foregroundStyle(passes ? AppTheme.success : .secondary).accessibilityHidden(true)
                        SpokenEnglish(check.ar)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(passes ? LE("تحقق", "Done") : LE("لم يتحقق بعد", "Not yet"))
                }
            }
            PrimaryButton(title: handedIn == nil ? LE("سلّم المسودة", "Hand in the draft") : LE("سلّم النسخة المحسنة", "Hand in the improved version"), systemImage: "paperplane.fill",
                          isDisabled: WritingCheck.wordCount(draft) < 5) { handIn() }
        }
    }

    private var next: some View {
        InfoCard(title: LE("حسّن نصك", "Improve your text"), systemImage: "arrow.triangle.2.circlepath", tint: AppTheme.accentTeal) {
            let open = results.filter { !$0.passes }.map(\.check.ar)
            if open.isEmpty { Text(LE("تحقق كل ما في القائمة. اقرأ نصك بصوت عالٍ مرة، ثم عدّل ما يتعثر فيه لسانك.", "Everything on the list is done. Read your text aloud once, then change whatever you stumble on.")) }
            else { Text(LE("عدّل المسودة حتى يتحقق ما بقي:", "Edit the draft until these are done too:")); ForEach(open, id: \.self) { SpokenEnglish($0) } }
            NavigationLink { WritingCoachView(startText: draft, startTask: lesson.task) } label: {
                Label(LE("اطلب تصحيح المدرّب (اختياري)", "Ask the coach to correct it (optional)"), systemImage: "checkmark.bubble.fill").frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
        }
    }

    private func uses(_ word: VocabularyWord) -> Bool { WritingCheck.passes("has " + word.english, in: draft) == true }

    private func handIn() {
        let first = handedIn == nil
        let score = Double(results.filter(\.passes).count) / Double(max(1, results.count))
        handedIn = score
        AccessibilityNotification.Announcement(LfE("تحقق %@ من %@ في القائمة", "%@ of %@ on the list are done", "\(results.filter(\.passes).count)", "\(results.count)")).post()
        Task {
            await container.finishedLibrary(lesson.id, title: lesson.titleAr, domain: .writing, level: lesson.level, score: score,
                                            minutes: first ? max(6, WritingCheck.wordCount(draft) / 8 + 6) : 5)
        }
    }
}

/// Drafts stay on this device until the learner clears them.
enum WritingDrafts {
    private static let key = "writing.drafts"
    static func text(_ id: String, defaults: UserDefaults = .standard) -> String { (defaults.dictionary(forKey: key) as? [String: String])?[id] ?? "" }
    static func save(_ text: String, id: String, defaults: UserDefaults = .standard) {
        var all = (defaults.dictionary(forKey: key) as? [String: String]) ?? [:]
        all[id] = text.isEmpty ? nil : text
        defaults.set(all, forKey: key)
    }
}
