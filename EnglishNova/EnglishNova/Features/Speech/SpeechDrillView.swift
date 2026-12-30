import AVFoundation
import SwiftUI

struct SpeechDrillText: Identifiable { let text: String; var id: String { text } }

/// One button that starts and stops a recording, with its running time. The magic tap does the same.
struct RecordButton: View {
    @ObservedObject var recorder: VoiceRecorder
    var limit = 30.0
    var isBusy = false
    var startTitle = LE("ابدأ التسجيل", "Start recording")
    let onRecorded: (VoiceRecording) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                Group {
                    if isBusy {
                        ProgressView(LE("أستمع إلى نطقك…", "Listening to you…")).tint(.white)
                    } else {
                        Label(recorder.isRecording ? LfE("إيقاف (%@ ث)", "Stop (%@ s)", "\(Int(recorder.seconds))") : startTitle,
                              systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
            }
            .buttonStyle(.borderedProminent)
            .tint(recorder.isRecording ? AppTheme.streak : AppTheme.brand)
            .disabled(isBusy)
            .accessibilityLabel(recorder.isRecording ? LE("إيقاف التسجيل", "Stop recording") : startTitle)
            .accessibilityIdentifier("speech.record")
            switch recorder.failure {
            case .permission: Text(LE("اسمح للتطبيق باستخدام الميكروفون من إعدادات الآيفون.", "Allow the microphone for this app in iPhone Settings."))
            case .unavailable: Text(LE("الميكروفون مشغول في تطبيق آخر. أغلقه ثم حاول.", "Another app is using the microphone. Close it and try again."))
            case nil: EmptyView()
            }
        }
        .accessibilityAction(.magicTap) { toggle() }
        .onDisappear { recorder.cancel() }
    }

    private func toggle() {
        guard !isBusy else { return }
        if recorder.isRecording {
            finish()
        } else {
            Task { await recorder.start(limit: limit) { finish() } }
        }
    }

    private func finish() { if let recording = recorder.stop() { onRecorded(recording) } }
}

/// Say one sentence and get a result for every word, down to the sound that was off.
struct SpeechDrillView: View {
    let text: String
    var onScore: (Int) -> Void = { _ in }

    @EnvironmentObject private var container: AppContainer
    @StateObject private var recorder = VoiceRecorder()
    @State private var assessment: SpeechAssessment?
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SpokenEnglish(text).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                ModelVoiceButtons(text: text)
                RecordButton(recorder: recorder, limit: min(60, 8 + Double(text.count) * 0.2), isBusy: busy) { recording in Task { await assess(recording) } }
                if let problem { Text(problem) }
                if let assessment { AssessmentView(assessment: assessment) }
                Text(LE("يُرسل التسجيل ليُقيَّم ثم يُحذف، ولا يُحفظ على الخادم.", "The recording is sent to be assessed, then deleted. It is not kept on the server."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("SpeechDrill")
        .navigationTitle(LE("قيّم نطقي", "Check my pronunciation"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func assess(_ recording: VoiceRecording) async {
        busy = true
        defer { busy = false }
        assessment = nil
        problem = nil
        switch await LearningService.shared.assess(recording, text: text) {
        case .success(let result):
            assessment = result
            guard result.usable, let score = result.score else {
                AccessibilityNotification.Announcement(LE("لم أسمع الجملة بوضوح. حاول مرة أخرى أقرب إلى الهاتف.", "I couldn't hear the sentence clearly. Try again closer to the phone.")).post()
                return
            }
            FeedbackSoundEngine.shared.play(score >= 80 ? .correct : .info)
            AccessibilityNotification.Announcement(LfE("النتيجة %@ من 100. %@", "Score %@ of 100. %@", "\(score)", result.focus)).post()
            await container.progressRepository.recordSkill(.practicalCommunication, correct: score >= 70, at: .now)
            onScore(score)
        case .failure(let error):
            problem = error.message
            AccessibilityNotification.Announcement(error.message).post()
        }
    }
}

struct ModelVoiceButtons: View {
    let text: String
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService

    var body: some View {
        HStack(spacing: 10) {
            Button { textToSpeech.speak(text, accent: settings.accentVariant) } label: {
                Label(LE("استمع", "Listen"), systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity, minHeight: 48)
            }
            Button { textToSpeech.speak(text, accent: settings.accentVariant, rate: 0.32) } label: {
                Label(LE("ببطء", "Slowly"), systemImage: "tortoise.fill").frame(maxWidth: .infinity, minHeight: 48)
            }
        }
        .buttonStyle(.bordered)
        .onDisappear { textToSpeech.stop() }
    }
}

struct AssessmentView: View {
    let assessment: SpeechAssessment
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @Namespace private var rotor

    var body: some View {
        if !assessment.usable || assessment.score == nil {
            InfoCard(title: LE("لم أسمع الجملة بوضوح", "I couldn't hear that clearly"), systemImage: "ear.trianglebadge.exclamationmark", tint: AppTheme.warning) {
                Text(LE("سجّل في مكان أهدأ، والهاتف قريب منك. لم تُحسب هذه المحاولة عليك.", "Record somewhere quieter with the phone close. This try doesn't count against you."))
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                InfoCard(title: LfE("النتيجة %@ من 100", "Score %@ of 100", "\(assessment.score ?? 0)"), systemImage: "waveform.and.mic") {
                    if !assessment.focus.isEmpty { Text(assessment.focus).font(.headline) }
                    if !assessment.heard.isEmpty { SpokenEnglish(LfE("سمعتُ: %@", "I heard: %@", assessment.heard)).font(.subheadline) }
                    if !assessment.stress.comment.isEmpty { SpokenEnglish(LfE("النبر: %@", "Stress: %@", assessment.stress.comment)) }
                    if !assessment.intonation.comment.isEmpty { SpokenEnglish(LfE("النغمة: %@", "Tune: %@", assessment.intonation.comment)) }
                    Text(paceText)
                }
                Text(LE("كلمة كلمة", "Word by word")).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(Array(assessment.words.enumerated()), id: \.offset) { index, word in
                    row(word).accessibilityRotorEntry(id: index, in: rotor)
                }
                if !assessment.drill.isEmpty {
                    InfoCard(title: LE("تدرّب على هذه", "Practise these"), systemImage: "repeat") {
                        ForEach(assessment.drill, id: \.self) { WordRow(english: $0, arabic: "") }
                    }
                }
            }
            .accessibilityRotor(LE("أخطاء النطق", "Pronunciation mistakes")) {
                ForEach(Array(assessment.words.enumerated()).filter { $0.element.status != "good" }, id: \.offset) { index, word in
                    AccessibilityRotorEntry(word.word, index, in: rotor)
                }
            }
        }
    }

    private var paceText: String {
        switch assessment.pace {
        case "slow": return LE("السرعة: أبطأ من الكلام الطبيعي", "Pace: slower than natural speech")
        case "fast": return LE("السرعة: أسرع من اللازم", "Pace: too fast")
        default: return LE("السرعة: طبيعية", "Pace: natural")
        }
    }

    private func row(_ word: SpeechAssessment.Word) -> some View {
        let (label, icon, tint): (String, String, Color) = switch word.status {
        case "good": (LE("سليمة", "Good"), "checkmark.circle.fill", AppTheme.success)
        case "close": (LE("قريبة", "Close"), "circle.lefthalf.filled", AppTheme.warning)
        case "missing": (LE("لم تُنطق", "Not said"), "minus.circle.fill", AppTheme.streak)
        case "unclear": (LE("غير واضحة، لم تُحسب", "Unclear, not counted"), "questionmark.circle", .secondary)
        default: (LE("تحتاج تدريبًا", "Needs work"), "xmark.circle.fill", AppTheme.streak)
        }
        return Button { textToSpeech.speak(word.word, accent: settings.accentVariant, rate: 0.34) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: icon).foregroundStyle(tint).accessibilityHidden(true)
                    SpokenEnglish(word.word).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text(label).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(word.sounds, id: \.self) { sound in
                    SpokenEnglish(sound.heardAs.isEmpty ? sound.tip : LfE("سُمع %@ بدل %@. %@", "Heard %@ instead of %@. %@", sound.heardAs, sound.sound, sound.tip))
                        .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(LE("انقر مرتين لسماعها ببطء", "Double-tap to hear it slowly"))
    }
}
