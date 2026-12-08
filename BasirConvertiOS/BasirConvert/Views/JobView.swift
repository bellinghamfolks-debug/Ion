import SwiftUI
import UIKit

/// Task details, shown as an expandable sheet from the compact task bar or
/// the Tasks tab. It no longer covers the whole app while a task runs.
struct JobView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var viewModel: AppViewModel
    @EnvironmentObject private var library: OutputLibraryStore
    @State private var previewURL: URL?
    @State private var shareURL: URL?
    @State private var preparingReport = false
    @AppStorage("progress_announcements") private var progressAnnouncements = true
    @State private var exportURL: URL?
    @State private var readerURL: URL?
    @State private var showCancelConfirmation = false
    @State private var showReadingPreview = false

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: BasirSpacing.l) {
                        header
                        switch viewModel.status {
                        case .running:
                            runningContent
                        case .queued, .waitingForNetwork:
                            waitingContent
                        case .paused:
                            pausedContent
                        case .completed:
                            completedContent(partial: false)
                        case .partial:
                            completedContent(partial: true)
                        case .failed, .cancelled:
                            failureContent
                        case .idle:
                            EmptyView()
                        }
                    }
                    .appScreenContent(bottomPadding: 28)
                }
            }
            .foregroundStyle(BasirPalette.primaryText)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("إغلاق", "Close")) { viewModel.dismissJob() }
                        .fontWeight(.semibold)
                        .foregroundStyle(BasirPalette.accent)
                }
            }
        }
        .escapeToDismiss { viewModel.dismissJob() }
        .sheet(isPresented: $showReadingPreview) {
            if let job = viewModel.selectedJob, let remote = job.remoteJobID {
                ProvisionalReadingView(jobID: remote, requestID: job.requestID)
            }
        }
        .sheet(item: bindingURL($previewURL)) { QuickLookPreview(url: $0.url).ignoresSafeArea() }
        .fullScreenCover(item: bindingURL($readerURL)) { DocumentReaderView(url: $0.url) }
        .sheet(item: bindingURL($shareURL)) { ActivityShareView(urls: [$0.url]) }
        .sheet(item: bindingURL($exportURL)) { ExportDocumentPicker(urls: [$0.url]) }
        .confirmationDialog(
            l10n.t("إلغاء هذه المهمة؟", "Cancel this task?"),
            isPresented: $showCancelConfirmation,
            titleVisibility: .visible
        ) {
            Button(l10n.t("إلغاء المهمة", "Cancel task"), role: .destructive) {
                OperationFeedback.warningImpact()
                viewModel.cancel()
            }
            Button(l10n.t("متابعة المهمة", "Keep task running"), role: .cancel) { }
        } message: {
            Text(l10n.t("سيُرسل طلب لإلغاء المهمة. سيبقى الملف الأصلي محفوظًا لتتمكن من إعادة المحاولة.",
                        "A cancellation request will be sent. The original file will be kept so you can try again."))
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: BasirSpacing.m) {
            Image(systemName: statusIcon)
                .font(.title)
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: BasirSpacing.xs) {
                Text(navigationTitle)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(viewModel.sourceName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BasirPalette.secondaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let metadata = viewModel.selectedJob?.sourceMetadata {
                    Text(metadataSummary(metadata))
                        .font(.caption)
                        .foregroundStyle(BasirPalette.tertiaryText)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var runningContent: some View {
        let percent = JobStep.overallPercent(for: viewModel.progress)
        return VStack(alignment: .leading, spacing: BasirSpacing.l) {
            VStack(alignment: .leading, spacing: BasirSpacing.s) {
                HStack {
                    Text(JobStep.current(for: viewModel.progress)?.activeTitle(l10n) ?? navigationTitle)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text("\(percent)%").font(.headline.monospacedDigit())
                }
                ProgressView(value: Double(percent), total: 100)
                    .tint(BasirPalette.accent)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(l10n.t("التقدم", "Progress"))
            .accessibilityValue(JobStep.spokenStatus(for: viewModel.progress, l10n: l10n))
            .accessibilityAddTraits(.updatesFrequently)

            PrimaryActionButton(title: l10n.t("أين وصلت المهمة؟", "Where is the task now?"),
                                systemImage: "speaker.wave.2.fill") {
                UIAccessibility.post(notification: .announcement,
                                     argument: viewModel.currentStatusSentence(l10n: l10n))
            }
            .accessibilityHint(l10n.t("يقرأ الحالة كاملة في جملة واحدة دون تحريك التركيز.",
                                      "Reads the full status in one sentence without moving focus."))
            Toggle(l10n.t("إيقاف إعلانات التقدم (يبقى إعلان الانتهاء)", "Mute progress announcements (the finish is still announced)"),
                   isOn: $progressAnnouncements.inverted)
                .tint(BasirPalette.accent)
            if viewModel.selectedJob?.remoteJobID != nil {
                CardActionButton(title: l10n.t("قراءة الصفحات المتاحة الآن", "Read available pages now"), systemImage: "doc.text.magnifyingglass") { showReadingPreview = true }
            }
            JobStepTimeline(progress: viewModel.progress)
            if let updated = viewModel.selectedJob?.updatedAt {
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(l10n.t("آخر نشاط مسجّل: ", "Last recorded activity: ") + updated.formatted(date: .omitted, time: .standard))
                        .font(.caption).foregroundStyle(BasirPalette.secondaryText)
                }
            }

            if let detail = viewModel.progress.detail, !detail.isEmpty {
                Text(localizedDetail(detail))
                    .font(.subheadline)
                    .foregroundStyle(BasirPalette.secondaryText)
            }
            if viewModel.progress.totalBytes > 0 {
                Text("\(ByteCountFormatter.string(fromByteCount: viewModel.progress.transferredBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: viewModel.progress.totalBytes, countStyle: .file))")
                    .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
            }
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                AdaptiveStack {
                    metric(l10n.t("الوقت المنقضي", "Elapsed time"), format(viewModel.elapsedTime))
                    if let remaining = viewModel.estimatedRemaining {
                        metric(l10n.t("الوقت المتبقي تقريبًا", "Estimated time left"), format(remaining))
                    }
                }
                .accessibilityElement(children: .combine)
            }
            AdaptiveStack {
                CardActionButton(title: l10n.t("إيقاف مؤقت", "Pause"), systemImage: "pause.fill", prominent: true) {
                    viewModel.pause()
                }
                CardActionButton(title: l10n.t("إلغاء", "Cancel"), systemImage: "stop.fill") {
                    showCancelConfirmation = true
                }
            }
            Text(l10n.t("مع VoiceOver، انقر مرتين بإصبعين لإيقاف المهمة مؤقتًا أو استئنافها.",
                        "With VoiceOver, double-tap with two fingers to pause or resume the task."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassSurface()
    }

    private var waitingContent: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            Text(viewModel.errorMessage ?? l10n.t("المهمة بانتظار اتصال بالإنترنت يسمح به اختيارك في الإعدادات.",
                                                   "The task will start when a connection matching your network settings is available."))
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryActionButton(title: l10n.t("المحاولة الآن", "Try now"), systemImage: "arrow.clockwise") {
                viewModel.resume()
            }
        }
        .glassSurface(accent: BasirPalette.warning)
    }

    private var pausedContent: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            JobStepTimeline(progress: viewModel.progress)
            Text(viewModel.errorMessage ?? l10n.t(
                "تقدمك محفوظ. عند الاستئناف يُعاد استخدام النتائج المحفوظة المتوافقة.",
                "Your progress is saved. Compatible saved results will be reused on resume."))
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryActionButton(title: viewModel.selectedJob?.isReadyOnServer == true
                ? l10n.t("إعادة تنزيل النتيجة", "Download result again")
                : l10n.t("استئناف المهمة", "Resume task"), systemImage: "play.fill") {
                viewModel.resume()
            }
            .disabled(viewModel.selectedJob?.serverCancelPending == true)
            SecondaryActionButton(title: l10n.t("إلغاء المهمة", "Cancel task"), systemImage: "stop.circle") {
                showCancelConfirmation = true
            }
        }
        .glassSurface(accent: BasirPalette.warning)
    }

    private func completedContent(partial: Bool) -> some View {
        VStack(alignment: .leading, spacing: BasirSpacing.l) {
            VStack(alignment: .leading, spacing: BasirSpacing.m) {
                if let result = viewModel.resultURL {
                    Label(result.lastPathComponent, systemImage: "doc.richtext.fill")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if result.pathExtension.lowercased() == "docx" {
                        PrimaryActionButton(title: l10n.t("قراءة في بصير", "Read in Basir"), systemImage: "text.book.closed.fill") {
                            readerURL = result
                        }
                    }
                    AdaptiveStack {
                        CardActionButton(title: l10n.t("معاينة ملف Word", "Preview Word file"), systemImage: "eye.fill") {
                            previewURL = result
                        }
                        CardActionButton(title: l10n.t("مشاركة", "Share"), systemImage: "square.and.arrow.up") {
                            shareURL = result
                        }
                        CardActionButton(title: l10n.t("حفظ في الملفات", "Save to Files"), systemImage: "folder.badge.plus") {
                            exportURL = result
                        }
                    }
                }
                if let job = viewModel.selectedJob, !job.failedItems.isEmpty {
                    Text(l10n.t(
                        "تعذرت قراءة نص الصفحات التالية: \(pageRanges(job.failedItems)). احتفظ بصير بصورها في مواضعها داخل الملف، مع تنبيه عند كل صفحة. يمكنك إعادة محاولة قراءتها.",
                        "Note: the text of these pages could not be read despite several attempts, so their pictures are kept in place in the file, each with a notice: \(pageRanges(job.failedItems)). You can process them again."
                    ))
                    .font(.footnote)
                    .foregroundStyle(BasirPalette.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    SecondaryActionButton(title: l10n.t("إعادة محاولة قراءة هذه الصفحات", "Retry these pages"),
                                          systemImage: "arrow.clockwise.circle") { viewModel.retryFailedItems() }
                }
            }
            .glassSurface(accent: partial ? BasirPalette.warning : BasirPalette.success)

            if let job = viewModel.selectedJob {
                if !job.failedItems.isEmpty {
                    Text(l10n.t("إعادة معالجة الصفحات المتعثرة تُنشئ ملفًا مستقلًا لهذه الصفحات، وتُبقي النتيجة الحالية محفوظة.", "Retrying failed pages creates a separate file for those pages and preserves the current result."))
                        .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
                }
                if let report = job.qualityReport {
                    QualityReportCard(report: report, resultURL: viewModel.resultURL, sourceURL: job.sourceURL)
                }
                completionAccounting(job)
                Text(modelSummary(job))
                    .font(.caption)
                    .foregroundStyle(BasirPalette.tertiaryText)
            }
            helpLink
        }
    }

    private var failureContent: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.l) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .foregroundStyle(viewModel.status == .failed ? BasirPalette.danger : BasirPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PrimaryActionButton(title: l10n.t("إعادة المحاولة", "Try again"),
                                systemImage: "arrow.clockwise") { viewModel.retry() }
            helpLink
        }
        .glassSurface(accent: viewModel.status == .failed ? BasirPalette.danger : BasirPalette.warning)
    }

    @ViewBuilder private var helpLink: some View {
        if let job = viewModel.selectedJob {
            if let remote = job.remoteJobID {
                HStack(spacing: BasirSpacing.s) {
                    Text(l10n.t("رقم المهمة على الخادم: ", "Server task number: ") + remote)
                        .font(.footnote.monospaced())
                        .foregroundStyle(BasirPalette.secondaryText)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        UIPasteboard.general.string = remote
                        UIAccessibility.post(notification: .announcement,
                                             argument: l10n.t("نُسخ رقم المهمة", "Task number copied"))
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(l10n.t("نسخ رقم المهمة على الخادم", "Copy server task number"))
                }
            }
            Button {
                guard !preparingReport else { return }
                preparingReport = true
                Task {
                    let file = await DiagnosticBundle.make(job: job, arabic: l10n.isArabic)
                    preparingReport = false
                    if let file { shareURL = file }
                }
            } label: {
                Label(preparingReport ? l10n.t("جارٍ تجهيز التقرير…", "Preparing the report…")
                                      : l10n.t("إرسال تقرير تشخيصي كامل", "Send a complete diagnostic report"),
                      systemImage: "lifepreserver")
                    .frame(minHeight: 44)
            }
            .tint(BasirPalette.accent)
            .accessibilityHint(l10n.t("يجمع سجل المهمة وسجل التطبيق وحالة المهمة على الخادم في ملف واحد للمشاركة.",
                                      "Gathers the task log, the app log and the task's server status into one file to share."))
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(BasirPalette.tertiaryText)
            Text(value).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var navigationTitle: String {
        if viewModel.selectedJob?.isContinuingOnServer == true {
            return l10n.t("بصير يواصل معالجة الملف", "Processing continues on the server")
        }
        switch viewModel.status {
        case .idle: return l10n.t("المهمة", "Task")
        case .queued: return l10n.t("بانتظار البدء", "Queued")
        case .waitingForNetwork: return l10n.t("بانتظار الاتصال", "Waiting for connection")
        case .running: return l10n.t("جارٍ تنفيذ المهمة", "Task in progress")
        case .paused:
            return viewModel.selectedJob?.serverCancelPending == true
                ? l10n.t("جارٍ تأكيد التوقف", "Confirming server stop")
                : l10n.t("متوقفة مؤقتًا", "Paused")
        case .partial: return l10n.t("اكتمل جزئيًا", "Partially complete")
        case .completed: return l10n.t("ملف Word جاهز", "Word file ready")
        case .failed: return l10n.t("لم تكتمل المهمة", "Task did not complete")
        case .cancelled: return l10n.t("أُلغيت المهمة", "Task cancelled")
        }
    }

    private var statusIcon: String {
        switch viewModel.status {
        case .running: return "hourglass.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .partial: return "exclamationmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .cancelled: return "stop.circle.fill"
        case .paused: return "pause.circle.fill"
        case .waitingForNetwork: return "wifi.slash"
        case .queued: return "clock.fill"
        case .idle: return "doc"
        }
    }

    private var statusColor: Color {
        switch viewModel.status {
        case .completed: return BasirPalette.success
        case .failed: return BasirPalette.danger
        case .partial, .paused, .waitingForNetwork: return BasirPalette.warning
        default: return BasirPalette.accent
        }
    }

    private func modelSummary(_ job: BasirJob) -> String {
        let requested = (AIModelChoice(rawValue: job.options.effectivePreferredModel) ?? .automatic).title(l10n)
        return l10n.t("طريقة المعالجة: \(requested)", "Processing: \(requested)")
    }

    private func completionAccounting(_ job: BasirJob) -> some View {
        let sourceTotal = job.sourceMetadata?.itemCount ?? job.progress.total
        let retained = job.progress.succeeded
        let skipped = job.skippedBlankItems.count
        let accounted = retained + skipped
        let exact = sourceTotal <= 0 || accounted == sourceTotal
        return VStack(alignment: .leading, spacing: 5) {
            Text(l10n.t(
                "عدد العناصر في المصدر: \(sourceTotal). أُدرج في النتيجة: \(retained). عناصر فارغة جرى تخطيها: \(skipped). الإجمالي: \(accounted) من \(sourceTotal).",
                "Source items: \(sourceTotal). Included in the result: \(retained). Blank items skipped: \(skipped). Total accounted for: \(accounted) of \(sourceTotal)."
            ))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(exact ? BasirPalette.secondaryText : BasirPalette.danger)
            .fixedSize(horizontal: false, vertical: true)

            if !job.skippedBlankItems.isEmpty {
                Text(l10n.t(
                    "الصفحات الفارغة التي تم تخطيها: \(pageRanges(job.skippedBlankItems))",
                    "Blank source pages skipped: \(pageRanges(job.skippedBlankItems))"
                ))
                .font(.caption)
                .foregroundStyle(BasirPalette.tertiaryText)
            }
            if !exact {
                Label(
                    l10n.t(
                        "عدد الصفحات لا يطابق الملف الأصلي. راجع النتيجة قبل الاعتماد عليها.",
                        "The page count does not match the original file. Review the result before relying on it."
                    ),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(BasirPalette.danger)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func pageRanges(_ values: [Int]) -> String {
        let pages = Array(Set(values)).sorted()
        guard let first = pages.first else { return "—" }
        var ranges: [String] = []
        var start = first
        var previous = first
        for page in pages.dropFirst() {
            if page == previous + 1 {
                previous = page
                continue
            }
            ranges.append(start == previous ? "\(start)" : "\(start)–\(previous)")
            start = page
            previous = page
        }
        ranges.append(start == previous ? "\(start)" : "\(start)–\(previous)")
        return ranges.joined(separator: l10n.isArabic ? "، " : ", ")
    }

    private func metadataSummary(_ metadata: DocumentMetadata) -> String {
        var parts = [metadata.humanReadableSize]
        if let count = metadata.itemCount { parts.append(l10n.t("عدد الصفحات أو العناصر: \(count)", "Pages or items: \(count)")) }
        if let width = metadata.pixelWidth, let height = metadata.pixelHeight { parts.append("\(width)×\(height)") }
        return parts.joined(separator: " • ")
    }

    private func localizedDetail(_ detail: String) -> String {
        if detail == "result_verifying" {
            return l10n.t("اكتمل التنزيل، جارٍ فحص الملف وحفظه", "Download complete; checking and saving the file")
        }
        if detail.hasPrefix("download_retry:") {
            let attempt = detail.dropFirst("download_retry:".count)
            let total = ReadyResultRetry.maximumAttempts
            return l10n.t("انقطع التنزيل. يكمل بصير تلقائيًا من حيث توقف دون إعادة ما نُزّل (المحاولة \(attempt) من \(total)).",
                          "The download was interrupted. Basir continues automatically from where it stopped, without downloading again what it already has (attempt \(attempt) of \(total)).")
        }
        if detail == "compact_preparing" {
            return l10n.t("الخادم يجهّز نسخة أصغر من الملف بالنص نفسه، وسيبدأ التنزيل خلال دقائق.",
                          "The server is preparing a smaller copy with the same text; the download starts within minutes.")
        }
        if detail == "Preparing PDF without reducing image quality" {
            return l10n.t("تصغير PDF دون تقليل جودة الصور وفحص الصفحات", "Reducing PDF size without lowering image quality and checking pages")
        }
        if detail.hasPrefix("page "), let number = detail.split(separator: " ").last {
            return l10n.t("الصفحة \(number)", "Page \(number)")
        }
        if detail.hasPrefix("slide "), let number = detail.split(separator: " ").last {
            return l10n.t("الشريحة \(number)", "Slide \(number)")
        }
        return detail
    }

    private func format(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval >= 3600 ? [.hour, .minute] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: interval) ?? "—"
    }

    private func bindingURL(_ source: Binding<URL?>) -> Binding<StablePreviewItem?> {
        Binding<StablePreviewItem?>(
            get: { source.wrappedValue.map { StablePreviewItem(url: $0) } },
            set: { source.wrappedValue = $0?.url }
        )
    }
}


extension Binding where Value == Bool {
    /// The opposite of a Boolean setting, for a switch worded the other way.
    var inverted: Binding<Bool> {
        Binding(get: { !wrappedValue }, set: { wrappedValue = !$0 })
    }
}
