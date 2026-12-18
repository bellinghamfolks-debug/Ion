import Accessibility
import SwiftUI
import UIKit

/// How the person wants a video summarised: length, form, focus, language
/// and their own words on what matters. Used before summarising and to write
/// a finished summary again in another form.
struct VideoSummaryOptionsForm: View {
    @EnvironmentObject private var l10n: L10n
    @Binding var options: VideoSummaryOptions

    var body: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            choice(l10n.t("الطول", "Length"), selection: $options.length) {
                Text(l10n.t("مختصر", "Short")).tag(VideoSummaryOptions.Length.short)
                Text(l10n.t("متوسط", "Medium")).tag(VideoSummaryOptions.Length.medium)
                Text(l10n.t("مفصّل", "Detailed")).tag(VideoSummaryOptions.Length.long)
            }
            choice(l10n.t("الشكل", "Form"), selection: $options.format) {
                Text(l10n.t("نقاط", "Points")).tag(VideoSummaryOptions.Format.points)
                Text(l10n.t("فقرات", "Paragraphs")).tag(VideoSummaryOptions.Format.paragraph)
                Text(l10n.t("خط زمني", "Timeline")).tag(VideoSummaryOptions.Format.timeline)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("التركيز", "Focus")).font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Picker(l10n.t("التركيز", "Focus"), selection: $options.focus) {
                    ForEach(VideoSummaryOptions.Focus.allCases) { focus in
                        Text(Self.name(of: focus, l10n: l10n)).tag(focus)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .background(BasirPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            choice(l10n.t("لغة الملخص", "Summary language"), selection: languageBinding) {
                Text("العربية").tag("ar")
                Text("English").tag("en")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("ما الذي يهمك أكثر؟ (اختياري)", "What matters most to you? (optional)"))
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                TextField(l10n.t("مثال: ركّز على نصائح الادخار والأرقام", "For example: focus on the saving tips and the figures"),
                          text: $options.custom, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(12)
                    .background(BasirPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(l10n.t("ما الذي يهمك أكثر؟ اختياري", "What matters most to you? Optional"))
                    .onChange(of: options.custom) { value in
                        if value.count > 300 { options.custom = String(value.prefix(300)) }
                    }
            }
            Toggle(l10n.t("اقتباسات مهمة بنصّها", "Key quotes word for word"), isOn: $options.quotes)
            Toggle(l10n.t("لغة مبسّطة", "Simple language"), isOn: $options.simple)
            Toggle(l10n.t("أوقات النقاط في الفيديو", "Times of the points in the video"), isOn: $options.showTimes)
            Text(Self.preview(options, l10n: l10n))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A labelled segmented choice: the label is said with the picker, not twice.
    private func choice<Value: Hashable, Content: View>(_ label: String, selection: Binding<Value>,
                                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            Picker(label, selection: selection, content: content)
                .pickerStyle(.segmented)
                .accessibilityLabel(label)
        }
    }

    private var languageBinding: Binding<String> {
        Binding(get: { options.language.isEmpty ? (l10n.isArabic ? "ar" : "en") : options.language },
                set: { options.language = $0 })
    }

    static func name(of focus: VideoSummaryOptions.Focus, l10n: L10n) -> String {
        switch focus {
        case .general: return l10n.t("شامل", "Overall")
        case .ideas: return l10n.t("الأفكار والدروس", "Ideas and lessons")
        case .steps: return l10n.t("الخطوات والتعليمات", "Steps and instructions")
        case .facts: return l10n.t("الحقائق والأرقام", "Facts and figures")
        case .story: return l10n.t("الأحداث والقصة", "Events and story")
        }
    }

    /// What the person will get, in one sentence: heard after every change.
    static func preview(_ options: VideoSummaryOptions, l10n: L10n) -> String {
        let length: String
        switch options.length {
        case .short: length = l10n.t("ملخص مختصر (نحو دقيقة استماعًا)", "A short summary (about a minute to hear)")
        case .medium: length = l10n.t("ملخص متوسط (دقيقتان تقريبًا)", "A medium summary (about two minutes)")
        case .long: length = l10n.t("ملخص مفصّل لا يُغفل المهم", "A detailed summary that leaves out nothing important")
        }
        let form: String
        switch options.format {
        case .points: form = l10n.t("في نقاط", "in points")
        case .paragraph: form = l10n.t("في فقرات متصلة", "in flowing paragraphs")
        case .timeline: form = l10n.t("على خط زمني بأوقاته", "as a timeline with times")
        }
        let focus = options.focus == .general ? "" : l10n.t("، يركّز على ", ", focused on ") + name(of: options.focus, l10n: l10n)
        let extra = options.focus == .steps ? l10n.t("، مع ما تحتاجه قبل البدء", ", with what you need first") : ""
        return l10n.t("ستحصل على: ", "You'll get: ") + "\(length) \(form)\(focus)\(extra)" + l10n.t(
            "، وخلاصة بما يُتذكَّر. يمكنك تغيير الشكل بعدها في ثوانٍ دون إعادة مشاهدة الفيديو.",
            ", and the takeaways. You can change the form afterwards in seconds, without watching the video again.")
    }
}

/// A finished summary: hear it, read it section by section, copy, share,
/// write it again in another form, and ask about the video.
struct VideoSummaryPanel: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: SettingsStore
    let entry: VideoLibrary.Entry
    @Binding var video: VideoDescription
    @Binding var reading: Bool
    @State private var changing = false
    @State private var draft = VideoSummaryOptions()
    @State private var rewriting = false
    @State private var rewriteError: String?
    @State private var previous: VideoSummary?
    @State private var copied = false

    private var digest: VideoSummary { video.digest ?? VideoSummary() }
    private var times: Bool { digest.options.showTimes }
    private var summaryLanguage: String { digest.options.language.isEmpty ? video.language : digest.options.language }

    var body: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.l) {
            header
            if rewriting {
                ProgressView(l10n.t("بصير يعيد كتابة الملخص…", "Basir is rewriting the summary…"))
                    .frame(maxWidth: .infinity)
            }
            if let rewriteError { InlineMessage(text: rewriteError, isError: true) }
            ForEach(VideoSummaryContent.sections(video, arabic: l10n.isArabic)) { section($0) }
        }
        .sheet(isPresented: $changing) { changeSheet }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            if !digest.headline.isEmpty {
                spoken(digest.headline).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            Text(meta).font(.footnote).foregroundStyle(BasirPalette.secondaryText)
            if video.isPartial {
                InlineMessage(text: l10n.t("تعذّر على بصير قراءة جزء من الفيديو، فالملخص يشمل الباقي فقط.",
                                           "Basir couldn't read part of the video, so the summary covers the rest only."),
                              isError: false)
            }
            PrimaryActionButton(title: l10n.t("اسمع الملخص", "Hear the summary"), systemImage: "speaker.wave.2.fill") {
                reading = true
            }
            AdaptiveStack {
                CardActionButton(title: copied ? l10n.t("نُسخ", "Copied") : l10n.t("انسخ", "Copy"),
                                 systemImage: copied ? "checkmark" : "doc.on.doc") { copy() }
                ShareLink(item: plainText) {
                    Label(l10n.t("شارك", "Share"), systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            CardActionButton(title: l10n.t("غيّر شكل الملخص أو طوله", "Change the summary's form or length"),
                             systemImage: "slider.horizontal.3") {
                draft = digest.options
                changing = true
            }
            .disabled(rewriting)
            if let previous, !rewriting {
                CardActionButton(title: l10n.t("ارجع إلى الملخص السابق", "Back to the previous summary"),
                                 systemImage: "arrow.uturn.backward") {
                    apply(previous, keepPrevious: false)
                    announce(l10n.t("عاد الملخص السابق.", "The previous summary is back."))
                }
            }
        }
        .glassSurface()
    }

    private var meta: String {
        let length: String
        switch digest.options.length {
        case .short: length = l10n.t("مختصر", "short")
        case .medium: length = l10n.t("متوسط", "medium")
        case .long: length = l10n.t("مفصّل", "detailed")
        }
        let minutes = digest.listeningMinutes
        return [l10n.t("مدة الفيديو \(VideoDescription.clock(video.durationSeconds))",
                       "Video length \(VideoDescription.clock(video.durationSeconds))"),
                l10n.t("ملخص \(length)", "\(length.capitalized) summary"),
                digest.wordCount > 0 ? l10n.t(minutes == 1 ? "نحو دقيقة استماعًا" : "نحو \(minutes) دقائق استماعًا",
                                              minutes == 1 ? "about a minute to hear" : "about \(minutes) minutes to hear") : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func section(_ section: VideoSummaryContent.Section) -> some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            SectionHeading(title: section.title)
            ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                spoken(paragraph).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            ForEach(Array(section.lines.enumerated()), id: \.offset) { index, line in
                let showTime = times || section.kind == .chapters
                let marker = section.numbered ? "\(index + 1)." : "•"
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(marker).foregroundStyle(BasirPalette.secondaryText)
                    spoken(VideoSummaryContent.written(line, times: showTime))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel((section.numbered ? "\(index + 1). " : "")
                                                + VideoSummaryContent.spoken(line, times: showTime, arabic: l10n.isArabic)))
            }
        }
    }

    private var changeSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    VideoSummaryOptionsForm(options: $draft)
                    PrimaryActionButton(title: l10n.t("أعد كتابة الملخص", "Rewrite the summary"),
                                        systemImage: "wand.and.stars") {
                        changing = false
                        rewrite(with: draft)
                    }
                }
                .appScreenContent()
            }
            .background(BasirPalette.background.ignoresSafeArea())
            .navigationTitle(l10n.t("شكل الملخص", "Summary form"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(l10n.t("إلغاء", "Cancel")) { changing = false } }
            }
        }
        .environmentObject(l10n)
    }

    // MARK: Actions

    private var plainText: String {
        VideoSummaryContent.plainText(video, title: entry.title, arabic: l10n.isArabic)
    }

    private func copy() {
        UIPasteboard.general.string = plainText
        copied = true
        announce(l10n.t("نُسخ الملخص.", "The summary was copied."))
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); copied = false }
    }

    private func rewrite(with options: VideoSummaryOptions) {
        let wanted = options.request(appLanguage: l10n.isArabic ? "ar" : "en")
        wanted.save()
        // Only how it is shown changed: nothing to ask the server.
        if VideoRunner.sameSummaryRequest(digest.options, wanted) {
            var shown = digest
            shown.options.showTimes = wanted.showTimes
            apply(shown, keepPrevious: false)
            return
        }
        rewriting = true
        rewriteError = nil
        announce(l10n.t("بصير يعيد كتابة الملخص.", "Basir is rewriting the summary."))
        Task {
            do {
                var made = try await ProxyClient(configuration: settings.configuration)
                    .summarizeVideo(description: video, options: wanted)
                made.options.showTimes = wanted.showTimes
                apply(made, keepPrevious: true)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                announce(l10n.t("الملخص الجديد جاهز.", "The new summary is ready.") + " " + made.headline)
            } catch {
                rewriteError = DocumentAssistant.message(for: error, l10n: l10n)
                announce(rewriteError ?? "")
            }
            rewriting = false
        }
    }

    private func apply(_ summary: VideoSummary, keepPrevious: Bool) {
        previous = keepPrevious ? video.digest : nil
        video.digest = summary
        VideoLibrary.save(video, entry: entry)
    }

    // MARK: Speech

    /// Text in the summary's language, so VoiceOver reads an English summary
    /// with an English voice inside the Arabic app, and the other way round.
    private func spoken(_ text: String) -> Text {
        Text(attributed(text))
    }

    private func spokenLabel(_ text: String) -> Text {
        Text(attributed(text))
    }

    private func attributed(_ text: String) -> AttributedString {
        var value = AttributedString(text)
        let appLanguage = l10n.isArabic ? "ar" : "en"
        if summaryLanguage != appLanguage {
            value.accessibilitySpeechLanguage = summaryLanguage == "en" ? "en-US" : "ar-SA"
        }
        return value
    }

    private func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
