import SwiftUI

/// The teacher's report: how it went, what to fix, practice from your own mistakes, words, homework and the next class.
struct CallReportView: View {
    let report: CallReport
    var saved = false

    @State private var answers: [String: String] = [:]
    @State private var written: [String: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !report.text.isEmpty {
                InfoCard(title: LE("رأي المدرّس", "Your teacher's view"), systemImage: "text.quote") {
                    Text(report.text)
                    if let numbers = report.numbers, numbers.learnerWords > 0 {
                        Text(LfE("قلت %@ كلمة، وكان لك %@٪ من الكلام، وأطول جملة قلتها %@ كلمة.",
                                 "You said %@ words, did %@% of the talking, and your longest turn was %@ words.",
                                 "\(numbers.learnerWords)", "\(numbers.talkShare)", "\(numbers.longestTurn)"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            if !report.scores.isEmpty {
                InfoCard(title: LE("أداؤك في هذه الحصة", "This class"), systemImage: "chart.bar.fill") {
                    ForEach(scoreRows, id: \.0) { row in
                        AccessibleProgressView(title: row.0, value: Double(row.1) / 100)
                    }
                }
            }
            bullets(LE("ما أحسنت فيه", "What went well"), "star.fill", report.wins)
            if !report.corrections.isEmpty {
                InfoCard(title: LE("جمل نصلحها", "Sentences to fix"), systemImage: "pencil.and.outline") {
                    ForEach(report.corrections) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(LE("قلت:", "You said:")).font(.caption.bold()).foregroundStyle(.secondary)
                            SpokenEnglish(item.said)
                            Text(LE("الأفضل:", "Better:")).font(.caption.bold()).foregroundStyle(AppTheme.success)
                            SpokenEnglish(item.better).fontWeight(.semibold)
                            if !item.why.isEmpty { Text(item.why).font(.subheadline).foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if !report.exercises.isEmpty { practice }
            if !report.words.isEmpty {
                InfoCard(title: LE("كلمات هذه الحصة", "Words from this class"), systemImage: "textformat.abc") {
                    ForEach(report.words) { WordRow(english: $0.english, arabic: $0.arabic, example: $0.example) }
                    if saved {
                        Label(LE("أُضيفت الكلمات إلى مراجعتك، والأخطاء إلى «تدرّب على أخطائك»", "Words were added to your review, mistakes to “Practise your mistakes”"),
                              systemImage: "checkmark.circle.fill")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            bullets(LE("للتدرّب عليه", "To practise"), "target", report.toPractise)
            if !report.homework.isEmpty || !report.nextGoal.isEmpty {
                InfoCard(title: LE("الواجب والحصة القادمة", "Homework and next class"), systemImage: "calendar") {
                    if !report.homework.isEmpty { Text(LfE("الواجب: %@", "Homework: %@", report.homework)) }
                    if !report.nextGoal.isEmpty { Text(LfE("هدف الحصة القادمة: %@", "Next goal: %@", report.nextGoal)) }
                }
            }
        }
    }

    private var scoreRows: [(String, Int)] {
        [("fluency", LE("الطلاقة", "Fluency")), ("grammar", LE("القواعد", "Grammar")), ("vocabulary", LE("المفردات", "Vocabulary")),
         ("interaction", LE("التفاعل", "Interaction"))].compactMap { key, title in report.scores[key].map { (title, $0) } }
    }

    private var practice: some View {
        InfoCard(title: LE("تمرّن على أخطائك الآن", "Practise your own mistakes now"), systemImage: "figure.strengthtraining.traditional") {
            ForEach(report.exercises) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.prompt).font(.body.weight(.semibold))
                    if item.type == "choose" {
                        ForEach(item.choices, id: \.self) { choice in
                            Button { check(item, choice) } label: {
                                SpokenEnglish(choice).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.bordered)
                            .disabled(answers[item.id] != nil)
                        }
                    } else {
                        TextField(LE("اكتب الجواب بالإنجليزية", "Write the answer in English"), text: Binding(
                            get: { written[item.id] ?? "" }, set: { written[item.id] = $0 }))
                            .textFieldStyle(.roundedBorder)
                            .environment(\.layoutDirection, .leftToRight)
                            .onSubmit { check(item, written[item.id] ?? "") }
                        Button(LE("تحقق", "Check")) { check(item, written[item.id] ?? "") }
                            .disabled((written[item.id] ?? "").isEmpty || answers[item.id] != nil)
                    }
                    if let answer = answers[item.id] {
                        Label(isRight(item, answer) ? LE("صحيح", "Correct") : LE("ليس تمامًا", "Not quite"),
                              systemImage: isRight(item, answer) ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(isRight(item, answer) ? AppTheme.success : AppTheme.streak)
                        if !isRight(item, answer) { SpokenEnglish(item.answer).fontWeight(.semibold) }
                        if !item.why.isEmpty { Text(item.why).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func isRight(_ item: CallReport.Drill, _ answer: String) -> Bool {
        item.type == "choose" ? answer == item.answer : StringSimilarity.score(item.answer, answer) >= 0.92
    }

    private func check(_ item: CallReport.Drill, _ answer: String) {
        guard answers[item.id] == nil, !answer.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        answers[item.id] = answer
        let right = isRight(item, answer)
        FeedbackSoundEngine.shared.play(right ? .correct : .incorrect)
        AccessibilityNotification.Announcement(right ? LE("صحيح", "Correct") : LfE("ليس تمامًا. الجواب: %@", "Not quite. The answer: %@", item.answer)).post()
    }

    @ViewBuilder
    private func bullets(_ title: String, _ icon: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            InfoCard(title: title, systemImage: icon) { ForEach(items, id: \.self) { Text("• \($0)") } }
        }
    }
}
