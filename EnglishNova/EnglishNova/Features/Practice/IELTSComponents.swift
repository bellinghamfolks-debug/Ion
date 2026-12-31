import SwiftUI

/// One IELTS question of any family. Choices are buttons that VoiceOver reads
/// with their state; completion items are a text field with the word limit.
struct IELTSQuestionCard: View {
    let question: IELTSQuestion
    let number: Int
    @Binding var answer: String
    /// After marking: shows the key, the learner's result and the explanation.
    let marked: Bool
    /// Choice questions of the same family repeat their instruction only on the first item of a group.
    var showsInstruction = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsInstruction {
                Text(L(question.type.instructionAr))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(number). \(question.prompt)")
                .font(.headline)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel(spokenPrompt)
            if question.isTyped {
                typed
            } else {
                ForEach(question.choices, id: \.self) { choice in choiceButton(choice) }
            }
            if marked { feedback }
        }
        .padding(14)
        .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))
    }

    /// "____" is read by VoiceOver as nothing: say "blank" instead.
    private var spokenPrompt: String {
        let prompt = question.prompt.replacingOccurrences(of: #"_{2,}"#, with: " blank ", options: .regularExpression)
        return "\(number). \(prompt)"
    }

    private var typed: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(LE("اكتب الإجابة", "Type the answer"), text: $answer)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .disabled(marked)
                .accessibilityLabel(LfE("إجابة السؤال %@", "Answer to question %@", "\(number)"))
                .accessibilityHint(question.wordLimit.map { LfE("حد الإجابة: %@", "Limit: %@", $0) } ?? "")
            if let limit = question.wordLimit {
                SpokenEnglish(limit).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
            }
        }
    }

    private func choiceButton(_ choice: String) -> some View {
        let selected = answer == choice
        let isKey = marked && choice == question.answer
        let isWrongPick = marked && selected && !isKey
        return Button {
            guard !marked else { return }
            answer = choice
        } label: {
            HStack(alignment: .top) {
                Image(systemName: isKey ? "checkmark.circle.fill" : isWrongPick ? "xmark.circle.fill"
                      : selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isKey ? AppTheme.success : isWrongPick ? AppTheme.streak : .primary)
                    .accessibilityHidden(true)
                Text(choice).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .frame(minHeight: 48)
            .background(selected ? AppTheme.brand.opacity(0.14) : Color(uiColor: .secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityLabel(isKey ? LfE("%@، الإجابة الصحيحة", "%@, correct answer", choice)
                            : isWrongPick ? LfE("%@، إجابتك غير صحيحة", "%@, your answer, incorrect", choice) : choice)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var feedback: some View {
        let right = question.isCorrect(answer)
        return VStack(alignment: .leading, spacing: 4) {
            Label(right ? LE("إجابة صحيحة", "Correct")
                  : LfE("الصحيح: %@", "Correct: %@", question.answer),
                  systemImage: right ? "checkmark.seal.fill" : "info.circle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(right ? AppTheme.success : AppTheme.streak)
            if question.isTyped, !right, !answer.isEmpty {
                Text(LfE("كتبت: %@", "You wrote: %@", answer)).font(.caption)
            }
            if !question.explanationAr.isEmpty {
                Text(L(question.explanationAr)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Plays a listening recording line by line, each speaker in their own natural voice
/// (one long text would exceed what a single natural clip can hold and fall back to the phone's voice).
struct IELTSListeningPlayer: View {
    let module: IELTSObjectiveModule
    @Binding var playCount: Int
    @StateObject private var narrator = NarrationPlayer()

    private var lines: [NarrationPlayer.Line] {
        let spoken = module.spokenLines
        let speakers = Set(spoken.map(\.speaker)).count
        return spoken.map { .init(speaker: $0.speaker, voice: $0.voice, style: speakers > 1 ? "dialogue" : "normal", text: $0.text) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                if narrator.isPlaying {
                    narrator.stop()
                } else {
                    playCount += 1
                    Task { await narrator.play(lines) }
                }
            } label: {
                Label(narrator.isPlaying ? LE("إيقاف التسجيل", "Stop the recording")
                      : playCount == 0 ? LE("تشغيل التسجيل", "Play the recording")
                      : LfE("إعادة التسجيل (شُغّل %@)", "Replay (played %@)", "\(playCount)"),
                      systemImage: narrator.isPlaying ? "stop.circle.fill" : "play.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
            .buttonStyle(.borderedProminent)
            if narrator.isPlaying, let current = narrator.current {
                Text(LfE("المقطع %@ من %@", "Line %@ of %@", "\(current + 1)", "\(lines.count)"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Text(LE("أصوات بشرية طبيعية بلهجات بريطانية وأمريكية، ولكل متحدث صوته. في الاختبار الحقيقي تسمع التسجيل مرة واحدة.",
                    "Natural voices with British and American accents, a voice per speaker. In the real test you hear it once."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .task {
            // The first lines take a few seconds to make the first time: start them now.
            for line in lines.prefix(3) {
                _ = await NaturalVoiceStore.shared.clip(text: line.text, voice: line.voice, style: line.style)
            }
        }
        .onDisappear { narrator.stop() }
    }
}

/// The examiner's marking: overall band, a band and reason per criterion, what to change first.
struct IELTSExaminerReportCard: View {
    let report: IELTSExaminerReport
    let isSpeaking: Bool

    var body: some View {
        InfoCard(title: LE("تقييم المصحّح", "Examiner's marking"), systemImage: "person.crop.circle.badge.checkmark") {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: "Band %.1f", report.band))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text(LE("تقدير تدريبي على معايير IELTS الأربعة، وليس نتيجة رسمية.",
                        "A practice estimate on the four IELTS criteria, not an official score."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            ForEach(report.criteria) { criterion in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(criterion.name).font(.subheadline.bold()).environment(\.layoutDirection, .leftToRight)
                        Spacer()
                        Text(String(format: "%.1f", criterion.band)).font(.headline.monospacedDigit())
                    }
                    Text(criterion.comment).font(.subheadline)
                }
                .accessibilityElement(children: .combine)
                Divider()
            }
            if !report.priorities.isEmpty {
                Text(LE("ما يرفع درجتك أولًا", "What raises your band first")).font(.headline)
                ForEach(Array(report.priorities.enumerated()), id: \.offset) { index, item in
                    Label("\(index + 1). \(item)", systemImage: "arrow.up.right.circle.fill")
                }
            }
            if !report.strengths.isEmpty {
                Text(LE("نقاط القوة", "Strengths")).font(.headline)
                ForEach(report.strengths, id: \.self) { Label($0, systemImage: "checkmark.circle.fill") }
            }
            if !report.corrections.isEmpty {
                Text(LE("تصحيحات", "Corrections")).font(.headline)
                ForEach(report.corrections) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        SpokenEnglish(item.original).strikethrough().foregroundStyle(.secondary)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityLabel(LfE("كتبت: %@", "You wrote: %@", item.original))
                        Text(item.corrected).environment(\.layoutDirection, .leftToRight)
                            .accessibilityLabel(LfE("الأصح: %@", "Better: %@", item.corrected))
                        if !item.why.isEmpty { Text(item.why).font(.caption).foregroundStyle(.secondary) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let better = isSpeaking ? report.betterAnswer : report.improvedParagraph, !better.isEmpty {
                DisclosureGroup(isSpeaking ? LE("إجابتك بمستوى أعلى", "Your answer, one band higher")
                                : LE("فقرة من إجابتك بمستوى أعلى", "One of your paragraphs, one band higher")) {
                    Text(better).environment(\.layoutDirection, .leftToRight).textSelection(.enabled)
                }
            }
        }
    }
}
