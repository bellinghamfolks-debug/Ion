import SwiftUI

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
