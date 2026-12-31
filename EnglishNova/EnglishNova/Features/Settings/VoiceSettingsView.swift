import SwiftUI

/// Choose the English voice used everywhere in the app. iOS ships compact
/// voices; the enhanced and premium ones sound far more natural and are a
/// free download in iOS Settings.
struct VoiceSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var textToSpeech: TextToSpeechService
    @State private var refresh = UUID()
    @AppStorage(NaturalVoicePreferences.enabledKey) private var naturalEnabled = true
    @AppStorage(NaturalVoicePreferences.genderKey) private var naturalGender = "female"
    @State private var cacheSize: Int64 = 0
    @State private var serverPaused = false

    private var language: String { settings.accentVariant.localeIdentifier }

    var body: some View {
        List {
            Section {
                Picker(L("اللكنة"), selection: $settings.accentVariant) {
                    ForEach(AccentVariant.allCases) { accent in
                        Text("\(accent.titleAr) • \(accent.titleEn)").tag(accent)
                    }
                }
            }

            Section {
                Toggle(LE("الأصوات الطبيعية", "Natural voices"), isOn: $naturalEnabled)
                if naturalEnabled, serverPaused {
                    Label(LE("تسجيل أصوات جديدة متوقف مؤقتًا في الخادم. ما سُجّل من قبل يعمل كالعادة، وما لم يُسجّل تسمعه بصوت جوالك حتى يعود.",
                             "Making new voices is paused on the server for now. Everything recorded before works as usual; the rest uses your phone's voice until it is back."),
                          systemImage: "pause.circle.fill")
                        .font(.subheadline)
                }
                if naturalEnabled {
                    Picker(LE("نوع الصوت", "Voice type"), selection: $naturalGender) {
                        Text(LE("نسائي", "Female")).tag("female")
                        Text(LE("رجالي", "Male")).tag("male")
                    }
                    Button {
                        textToSpeech.speak(sample, language: language, rate: Float(settings.speechRate))
                    } label: {
                        Label(LE("استمع إلى عيّنة", "Play a sample"), systemImage: "play.circle.fill")
                    }
                    LabeledContent(LE("المحفوظ على الجهاز", "Saved on this device"),
                                   value: ByteCountFormatter.string(fromByteCount: cacheSize, countStyle: .file))
                    Button(role: .destructive) {
                        Task {
                            await NaturalVoiceStore.shared.clearCache()
                            cacheSize = await NaturalVoiceStore.shared.cacheSize()
                        }
                    } label: {
                        Text(LE("حذف الأصوات المحفوظة", "Delete saved voices"))
                    }
                }
            } header: {
                Text(LE("صوت بشري طبيعي", "Natural human voice"))
            } footer: {
                Text(LE("تُنطق الكلمات والجمل بصوت بشري طبيعي عالي الجودة، وتُحفظ على جهازك بعد أول تشغيل فتعمل بدون إنترنت. إذا لم يتوفر الصوت المطلوب نستخدم أقرب صوت بشري مسجّل للجملة نفسها، وإن لم يوجد فصوت جهازك المختار بالأسفل.",
                        "Words and sentences are spoken by a high-quality natural human voice and saved on your device after the first play, so they work offline. When the exact one is not available, the closest human recording of the same sentence is used, and only then your device voice below."))
            }
            .task {
                cacheSize = await NaturalVoiceStore.shared.cacheSize()
                serverPaused = await NaturalVoiceStore.shared.serverPaused
            }

            if TextToSpeechService.hasOnlyBasicVoices(for: language) {
                Section {
                    Label(LE("الأصوات المثبّتة أساسية فقط", "Only basic voices are installed"), systemImage: "exclamationmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(AppTheme.warning)
                    Text(downloadSteps)
                        .font(.subheadline)
                }
            }

            Section {
                let options = TextToSpeechService.voices(for: language)
                let chosen = UserDefaults.standard.string(forKey: TextToSpeechService.preferenceKey(for: language))
                Button {
                    textToSpeech.choose(nil, for: language)
                    refresh = UUID()
                } label: {
                    row(title: LE("تلقائي: أفضل صوت متاح", "Automatic: best available voice"), detail: nil, selected: chosen == nil)
                }
                ForEach(options) { option in
                    Button {
                        textToSpeech.choose(option, for: language)
                        refresh = UUID()
                        textToSpeech.speak(sample, language: language, rate: Float(settings.speechRate))
                    } label: {
                        row(title: option.name, detail: qualityTitle(option), selected: chosen == option.id)
                    }
                }
            } header: {
                Text(LE("الصوت", "Voice"))
            } footer: {
                Text(LE("اختر صوتًا لتسمعه مباشرة. الأصوات المحسّنة والمميزة أوضح وأقرب للنطق الطبيعي.",
                        "Pick a voice to hear it. Enhanced and premium voices are clearer and more natural."))
            }
            .id(refresh)

            Section(LE("السرعة", "Speed")) {
                Slider(value: $settings.speechRate, in: 0.3...0.58) {
                    Text(L("سرعة النطق"))
                } minimumValueLabel: {
                    Image(systemName: "tortoise.fill").accessibilityHidden(true)
                } maximumValueLabel: {
                    Image(systemName: "hare.fill").accessibilityHidden(true)
                }
                .accessibilityValue(LfE("%@ بالمئة", "%@ percent", "\(Int((settings.speechRate / 0.58) * 100))"))
                Button {
                    textToSpeech.speak(sample, language: language, rate: Float(settings.speechRate))
                } label: {
                    Label(LE("استمع إلى عيّنة", "Play a sample"), systemImage: "play.circle.fill")
                }
            }
        }
        .diagnosticsScreen("VoiceSettings")
        .navigationTitle(LE("الأصوات", "Voices"))
    }

    private var sample: String { "Hello! This is how English lessons will sound in EnglishNova." }

    private var downloadSteps: String {
        LE("لتنزيل صوت طبيعي مجانًا: افتح «الإعدادات» ثم «تسهيلات الاستخدام» ثم «المحتوى المنطوق» ثم «الأصوات» ثم «الإنجليزية»، واختر صوتًا مكتوبًا بجانبه «محسّن» أو «مميز». ارجع بعدها إلى هذه الشاشة.",
           "To download a natural voice for free: open Settings › Accessibility › Spoken Content › Voices › English and pick a voice marked Enhanced or Premium. Then come back to this screen.")
    }

    private func qualityTitle(_ option: TextToSpeechService.VoiceOption) -> String {
        switch option.qualityRank {
        case 3: return LE("مميز", "Premium")
        case 2: return LE("محسّن", "Enhanced")
        default: return LE("أساسي", "Basic")
        }
    }

    private func row(title: String, detail: String?, selected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundStyle(AppTheme.brand).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
