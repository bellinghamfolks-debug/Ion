import SwiftUI

/// After a lesson: a tip written for this learner from this lesson's real answers.
struct CoachTipCard: View {
    let lesson: Lesson
    let level: String
    let score: Double
    let correct: Int
    let total: Int
    let seconds: Int
    let mistakes: [CoachLessonMistake]

    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @EnvironmentObject private var settings: AppSettings
    @State private var tip: CoachTip?
    @State private var problem: String?
    @State private var loading = true

    var body: some View {
        InfoCard(title: LE("رسالة من مدرّبك", "A note from your coach"), systemImage: "sparkles", tint: AppTheme.brand) {
            if loading {
                ProgressView(LE("مدرّبك يكتب لك ملاحظة عن هذا الدرس…", "Your coach is writing you a note about this lesson…"))
            } else if let tip {
                if !tip.headline.isEmpty {
                    Text(tip.headline).font(.headline).accessibilityAddTraits(.isHeader)
                }
                Text(tip.tip)
                if !tip.example.isEmpty {
                    Button {
                        textToSpeech.speak(tip.example, accent: settings.accentVariant)
                    } label: {
                        Label(tip.example, systemImage: "speaker.wave.2.fill")
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .accessibilityHint(LE("يشغّل المثال بالصوت", "Plays the example"))
                }
                if !tip.praise.isEmpty {
                    Label(tip.praise, systemImage: "hand.thumbsup.fill").foregroundStyle(AppTheme.success)
                }
                if !tip.nextStep.isEmpty {
                    Label(tip.nextStep, systemImage: "arrow.forward.circle.fill")
                }
            } else if let problem {
                Text(problem).foregroundStyle(.secondary)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard tip == nil else { return }
        loading = true
        let result = await CoachService.shared.lessonTip(lesson: lesson, level: level, score: score, correct: correct,
                                                         total: total, seconds: seconds, mistakes: mistakes)
        loading = false
        switch result {
        case .success(let value):
            tip = value
            AccessibilityNotification.Announcement(LE("وصلت رسالة من مدرّبك", "Your coach has left you a note")).post()
        case .failure(let error):
            problem = CoachService.message(for: error)
        }
    }
}
