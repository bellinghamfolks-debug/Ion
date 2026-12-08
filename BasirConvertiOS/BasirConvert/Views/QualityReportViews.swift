import PDFKit
import SwiftUI

/// Five named steps with clear done / current / waiting states.
struct JobStepTimeline: View {
    @EnvironmentObject private var l10n: L10n
    let progress: ConversionProgress
    var finished = false

    var body: some View {
        let current = finished ? nil : JobStep.current(for: progress)
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            ForEach(JobStep.allCases) { step in
                let state = stepState(step, current: current)
                HStack(spacing: BasirSpacing.m) {
                    Image(systemName: state.icon)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(state.color)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    Text(step.title(l10n))
                        .font(.body.weight(state == .current ? .bold : .regular))
                        .foregroundStyle(state == .waiting ? BasirPalette.tertiaryText : BasirPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if state == .current, let fraction = JobStep.stepFraction(for: progress) {
                        Text("\(Int((fraction * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(BasirPalette.secondaryText)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(l10n.t("الخطوة \(step.rawValue + 1) من 5: \(step.title(l10n))",
                                           "Step \(step.rawValue + 1) of 5: \(step.title(l10n))"))
                .accessibilityValue(state.spoken(l10n))
            }
        }
    }

    private enum StepState: Equatable {
        case done, current, waiting

        var icon: String {
            switch self {
            case .done: return "checkmark.circle.fill"
            case .current: return "circle.dotted.circle"
            case .waiting: return "circle"
            }
        }

        var color: Color {
            switch self {
            case .done: return BasirPalette.success
            case .current: return BasirPalette.accent
            case .waiting: return BasirPalette.tertiaryText
            }
        }

        @MainActor
        func spoken(_ l10n: L10n) -> String {
            switch self {
            case .done: return l10n.t("مكتملة", "Done")
            case .current: return l10n.t("قيد التنفيذ", "In progress")
            case .waiting: return l10n.t("لم تبدأ", "Not started")
            }
        }
    }

    private func stepState(_ step: JobStep, current: JobStep?) -> StepState {
        guard let current else { return .done }
        if step.rawValue < current.rawValue { return .done }
        if step == current { return .current }
        return .waiting
    }
}

/// One-line summary of the verification result, used on result cards.
struct QualityBadge: View {
    @EnvironmentObject private var l10n: L10n
    let report: QualityReport

    var body: some View {
        Label(text, systemImage: report.hasConcerns ? "checkmark.shield" : "checkmark.shield.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(report.hasConcerns ? BasirPalette.warning : BasirPalette.success)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var text: String {
        if report.hasConcerns {
            return l10n.t("اكتمل الفحص مع ملاحظات", "Checked with notes")
        }
        return l10n.t("اكتمل فحص الجودة", "Quality check complete")
    }
}

/// The server quality manifest and the app's own Word check, in plain words.
struct QualityReportCard: View {
    @EnvironmentObject private var l10n: L10n
    let report: QualityReport
    /// The Word result, to open a page to review in Basir's reader.
    var resultURL: URL? = nil
    /// The original PDF, to share the pages to review with a helper.
    var sourceURL: URL? = nil
    @State private var showDetails = false
    @State private var readerPage: ReaderTarget?
    @State private var helperFile: ReaderTarget?
    @State private var preparingHelper = false

    struct ReaderTarget: Identifiable {
        let id = UUID()
        let url: URL
        let page: Int?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("تقرير الجودة", "Quality report"),
                              systemImage: report.hasConcerns ? "checkmark.shield" : "checkmark.shield.fill")
            Text(summarySentence)
                .font(.body.weight(.semibold))
                .foregroundStyle(report.hasConcerns ? BasirPalette.warning : BasirPalette.success)
                .fixedSize(horizontal: false, vertical: true)
            if let review = report.reviewPages, !review.isEmpty {
                reviewList(review)
            }
            DisclosureGroup(isExpanded: $showDetails) {
                VStack(alignment: .leading, spacing: BasirSpacing.m) {
                    Text(headline)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(l10n.t("يعرض هذا التقرير نتائج الفحص المتاحة، ولا تمثّل الدرجة ضمانًا لدقة كل كلمة أو ترجمة.", "This report presents available checks. A score does not guarantee every word or translation is accurate."))
                        .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
                    AdaptiveStack {
                        metric(l10n.t("الصفحات المحفوظة", "Included pages"), report.retainedPages)
                        metric(l10n.t("تعذرت قراءتها", "Could not be read"), report.fallbackPages)
                        metric(l10n.t("أوصاف صور مفقودة", "Missing descriptions"), report.imagesMissingDescription)
                    }
                    ShareLink(item: exportedReport) {
                        Label(l10n.t("مشاركة تقرير الجودة", "Share quality report"), systemImage: "square.and.arrow.up")
                    }
                    ForEach(lines, id: \.self) { line in
                        HStack(alignment: .top, spacing: BasirSpacing.s) {
                            Image(systemName: line.icon)
                                .foregroundStyle(line.isConcern ? BasirPalette.warning : BasirPalette.accent)
                                .frame(width: 22)
                                .accessibilityHidden(true)
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(BasirPalette.primaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Divider()
                    Text(l10n.t("تفاصيل الصفحات والتحقق", "Page details and verification"))
                        .font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(pageDetails, id: \.self) { detail in
                        Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, BasirSpacing.s)
            } label: {
                Text(showDetails ? l10n.t("إخفاء التفاصيل", "Hide details") : l10n.t("عرض التفاصيل", "Show details"))
                    .font(.subheadline.weight(.semibold))
            }
            .tint(BasirPalette.accent)
        }
        .glassSurface(accent: report.hasConcerns ? BasirPalette.warning : BasirPalette.success)
        .fullScreenCover(item: $readerPage) { target in DocumentReaderView(url: target.url, startAtPage: target.page) }
        .sheet(item: $helperFile) { target in ActivityShareView(urls: [target.url]) }
    }

    /// The whole report in one sentence, said first.
    private var summarySentence: String {
        let total = report.sourcePages ?? (report.retainedPages + report.fallbackPages + report.skippedBlankPages)
        let readable = max(0, total - report.skippedBlankPages)
        var text: String
        if report.fallbackPages == 0 {
            text = l10n.t("قُرئت كل الصفحات (\(report.retainedPages) من \(readable))",
                          "Every page was read (\(report.retainedPages) of \(readable))")
        } else {
            text = l10n.t("قُرئت \(report.retainedPages) من \(readable) صفحة، وتعذّرت قراءة \(report.fallbackPages)",
                          "\(report.retainedPages) of \(readable) pages were read; \(report.fallbackPages) could not be read")
        }
        if report.skippedBlankPages > 0 {
            text += l10n.t("، وتُخطيت \(report.skippedBlankPages) صفحة فارغة", ", \(report.skippedBlankPages) blank pages skipped")
        }
        let review = report.reviewPages?.count ?? 0
        text += review > 0
            ? l10n.t("، و\(review) صفحة قد تحتاج مراجعة سريعة.", ", and \(review) pages may need a quick review.")
            : l10n.t(".", ".")
        return text
    }

    @ViewBuilder
    private func reviewList(_ review: [ReviewPage]) -> some View {
        Text(l10n.t("صفحات للمراجعة: \(review.count)", "Pages to review: \(review.count)"))
            .font(.headline).accessibilityAddTraits(.isHeader)
        Text(resultURL != nil
             ? l10n.t("كل سطر صفحة واحدة. انقر مرتين لفتحها في قارئ بصير.",
                      "One page per line. Double-tap to open it in Basir's reader.")
             : l10n.t("كل سطر صفحة واحدة.", "One page per line."))
            .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
        if let sourceURL, sourceURL.pathExtension.lowercased() == "pdf",
           FileManager.default.fileExists(atPath: sourceURL.path) {
            SecondaryActionButton(title: preparingHelper
                                    ? l10n.t("جارٍ تجهيز الصفحات…", "Preparing the pages…")
                                    : l10n.t("مشاركة هذه الصفحات مع مساعد مبصر", "Share these pages with a sighted helper"),
                                  systemImage: "person.2.fill") {
                guard !preparingHelper else { return }
                preparingHelper = true
                let pages = review.map(\.page)
                let title = sourceURL.deletingPathExtension().lastPathComponent
                let arabic = l10n.isArabic
                Task {
                    let file = await Task.detached(priority: .userInitiated) {
                        ReviewPagesExport.pdf(from: sourceURL, pages: pages, title: title, arabic: arabic)
                    }.value
                    preparingHelper = false
                    if let file { helperFile = ReaderTarget(url: file, page: nil) }
                }
            }
            .accessibilityHint(l10n.t("ينشئ ملف PDF بصور صفحات المراجعة فقط من الكتاب الأصلي لترسله لمن يساعدك.",
                                      "Creates a PDF with only the pages to review, from the original, to send to someone who can help."))
        }
        ForEach(review, id: \.self) { item in
            if let resultURL {
                Button {
                    readerPage = ReaderTarget(url: resultURL, page: item.page)
                } label: {
                    Text(item.spoken(arabic: l10n.isArabic))
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityHint(l10n.t("يفتح هذه الصفحة في القارئ", "Opens this page in the reader"))
            } else {
                Text(item.spoken(arabic: l10n.isArabic))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private func metric(_ title: String, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(count.formatted()).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(BasirPalette.subtleFill, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
    }

    private func pages(_ numbers: [Int]?) -> String {
        guard let numbers, !numbers.isEmpty else { return l10n.t("غير متاحة", "Not available") }
        return Set(numbers).sorted().map { String($0) }.joined(separator: l10n.t("، ", ", "))
    }

    private var pageDetails: [String] {
        var rows = [
            l10n.t("أرقام الصفحات المحفوظة: ", "Included page numbers: ") + pages(report.retainedPageNumbers),
            l10n.t("الصفحات المحفوظة كصور لتعذر قراءة نصها: ", "Pages preserved as images because text extraction failed: ") + pages(report.fallbackPageNumbers),
            l10n.t("الصفحات الفارغة المتجاوزة: ", "Skipped blank pages: ") + pages(report.skippedPageNumbers),
            l10n.t("الصفحات ذات التخطيط المبسّط: ", "Pages with simplified layout: ") + pages(report.simplifiedPageNumbers)
        ]
        for (label, value) in [(l10n.t("مطابقة عدد الصفحات", "Page accounting"), report.pageAccountingVerified),
                               (l10n.t("مطابقة ترقيم الصفحات", "Page numbering"), report.pageNumberingVerified)] {
            rows.append(label + ": " + (value.map { $0 ? l10n.t("تم التحقق", "Verified") : l10n.t("تحتاج مراجعة", "Needs review") } ?? l10n.t("لم يقدّم الخادم نتيجة", "Not reported by the server")))
        }
        rows.append(l10n.t("سلامة ملف Word على الجهاز: ", "On-device Word integrity: ") + (report.wordPackageVerified ? l10n.t("اجتاز الفحص", "Passed") : l10n.t("لم يُسجّل تحقق محلي", "No local verification recorded")))
        rows.append(l10n.t("الأحرف المستخرجة: ", "Extracted characters: ") + report.textCharacters.formatted())
        if let bytes = report.artifactBytes { rows.append(l10n.t("حجم النتيجة: ", "Result size: ") + ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) }
        if report.fallbackPages > 0 { rows.append(l10n.t("الإجراء المقترح: راجع الصفحات المحددة في المصدر، ثم أعد معالجة هذه الصفحات وحدها من خيارات نطاق الصفحات.", "Suggested action: inspect the listed source pages, then process only those page numbers using the page-range setting.")) }
        if report.imagesMissingDescription > 0 { rows.append(l10n.t("الإجراء المقترح: اطلب وصف الصور الناقصة قبل الاعتماد على المعلومات المرئية.", "Suggested action: request descriptions for missing images before relying on visual information.")) }
        if report.retainedPageNumbers == nil { rows.append(l10n.t("هذا سجل سابق لا يتضمن تفاصيل الصفحات؛ لا يمكن استنتاجها من الدرجة الإجمالية.", "This older record has no page-level evidence; it cannot be inferred from the overall score.")) }
        return rows
    }

    private var exportedReport: String {
        ([l10n.t("بصير — تقرير جودة المستند", "Basir — Document quality report"), headline] + lines.map(\.text)
         + (report.reviewPages ?? []).map { $0.spoken(arabic: l10n.isArabic) } + pageDetails).joined(separator: "\n\n")
    }

    private var headline: String {
        if let score = report.percentScore {
            return report.hasConcerns
                ? l10n.t("تقييم الفحص الآلي: \(score) من 100. توجد ملاحظات للمراجعة.",
                         "Automated check score: \(score) out of 100. Review the notes below.")
                : l10n.t("تقييم الفحص الآلي: \(score) من 100.",
                         "Automated check score: \(score) out of 100.")
        }
        return report.hasConcerns
            ? l10n.t("اكتمل فحص الملف. راجع الملاحظات التالية.", "The file check is complete. Review the notes below.")
            : l10n.t("اكتمل فحص الملف دون ملاحظات.", "The file check is complete with no issues reported.")
    }

    private struct Line: Hashable {
        let icon: String
        let text: String
        var isConcern = false
    }

    private var lines: [Line] {
        var result: [Line] = []
        if let pages = report.sourcePages, pages > 0 {
            result.append(Line(icon: "doc.on.doc",
                               text: l10n.t("الصفحات المدرجة في الملف: \(report.retainedPages) من \(pages).",
                                            "Pages included in the result: \(report.retainedPages) of \(pages).")))
        } else if report.retainedPages > 0 {
            result.append(Line(icon: "doc.on.doc",
                               text: l10n.t("الصفحات المدرجة في الملف: \(report.retainedPages).", "Pages included in the result: \(report.retainedPages).")))
        }
        if report.skippedBlankPages > 0 {
            result.append(Line(icon: "doc",
                               text: l10n.t("الصفحات الفارغة التي جرى تخطيها: \(report.skippedBlankPages).",
                                            "Blank pages skipped: \(report.skippedBlankPages).")))
        }
        if report.fallbackPages > 0 {
            result.append(Line(icon: "photo.on.rectangle",
                               text: l10n.t("عدد الصفحات التي تعذرت قراءة نصها: \(report.fallbackPages). احتفظ بصير بصورها في مواضعها مع تنبيه. يمكنك إعادة محاولة قراءتها.",
                                            "Pages whose text could not be read: \(report.fallbackPages). Basir kept their images in place with a notice. You can try reading them again."),
                               isConcern: true))
        }
        if report.tables > 0 {
            result.append(Line(icon: "tablecells",
                               text: l10n.t("الجداول القابلة للتنقل بقارئ الشاشة: \(report.tables).",
                                            "Tables you can navigate with a screen reader: \(report.tables).")))
        }
        if report.images > 0 {
            if report.imagesMissingDescription == 0 {
                result.append(Line(icon: "text.below.photo",
                                   text: l10n.t("جميع الصور لها وصف نصي. عدد الصور: \(report.images).",
                                                "All images have text descriptions. Total images: \(report.images).")))
            } else {
                result.append(Line(icon: "text.below.photo",
                                   text: l10n.t("الصور التي لا يتوفر لها وصف نصي: \(report.imagesMissingDescription) من \(report.images).",
                                                "Images without text descriptions: \(report.imagesMissingDescription) of \(report.images)."),
                                   isConcern: true))
            }
        }
        if report.textCharacters > 0 {
            let words = max(1, report.textCharacters / 6)
            result.append(Line(icon: "text.alignleft",
                               text: l10n.t("عدد الكلمات التقريبي: \(words).", "Approximate word count: \(words).")))
        }
        if let deep = report.deepReadPages, deep > 0 {
            result.append(Line(icon: "sparkle.magnifyingglass",
                               text: l10n.t("عدد الصفحات التي عولجت بالتفصيل: \(deep).",
                                            "Pages read using detailed processing: \(deep).")))
        }
        if let escalated = report.escalatedPages, escalated > 0 {
            result.append(Line(icon: "arrow.triangle.2.circlepath",
                               text: l10n.t("عدد الصفحات التي أعاد بصير قراءتها بمعالجة مفصّلة بعد الفحص الأول: \(escalated).",
                                            "Pages reread using detailed processing after the first check: \(escalated).")))
        }
        if let hybrid = report.hybridTextPages, hybrid > 0 {
            result.append(Line(icon: "bolt.horizontal",
                               text: l10n.t("عدد الصفحات التي استُخرج نصها مباشرة من الملف بعد فحصه: \(hybrid). استُخدم الذكاء الاصطناعي لقراءة بقية الصفحات.",
                                            "Pages read directly from the file’s text after checking it: \(hybrid). AI was used to read the remaining pages.")))
        } else if report.hybridStatus == "untrusted" {
            result.append(Line(icon: "bolt.horizontal",
                               text: l10n.t("لم يطابق النص المخزّن في الملف محتوى الصفحات. استخدم بصير الذكاء الاصطناعي لقراءة جميع الصفحات.",
                                            "The stored text did not match the pages. Basir used AI to read every page.")))
        }
        if report.summaryIncluded == true {
            result.append(Line(icon: "text.badge.star",
                               text: l10n.t("يبدأ الملف بملخص للمستند.", "The file opens with a summary of the document.")))
        }
        if report.wordPackageVerified {
            result.append(Line(icon: "checkmark.seal",
                               text: l10n.t("اجتاز ملف Word فحص السلامة على جهازك قبل حفظه.",
                                            "The Word file passed an integrity check on your device before it was saved.")))
        }
        if let count = report.numbersRequiringReview {
            result.append(Line(icon: "number", text: l10n.t("مقارنة الأرقام بالنص القابل للاستخراج: \(count) قيمة لم تُطابق حرفيًا. قد يفسّر التنسيق أو طريقة كتابة الأرقام بعض الاختلافات؛ راجع المصدر قبل اعتماد المبالغ والتواريخ.", "Numeric comparison against extractable source text: \(count) values did not match literally. Formatting may explain differences; verify amounts and dates against the source."), isConcern: count > 0))
        }
        if let count = report.glossaryTermsRequiringReview {
            result.append(Line(icon: "character.book.closed", text: l10n.t("مصطلحات القاموس التي تحتاج مراجعة: \(count). يُقارن اللفظ المعتمد حرفيًا، ولا يُحكم على صحة الأسماء من التخمين.", "Glossary terms requiring review: \(count). Checks use approved literal terms and do not infer names."), isConcern: count > 0))
        }
        // Codes the lines above already state in plain words.
        let redundant: Set<String> = ["quality_review_required", "partial_source_pages_failed", "fallback_pages"]
        for warning in report.warnings where !redundant.contains(warning.lowercased()) {
            result.append(Line(icon: "exclamationmark.triangle", text: Self.describe(warning, l10n: l10n), isConcern: true))
        }
        return result
    }

    /// Turns a server warning code such as "low_contrast_pages" into words.
    @MainActor
    static func describe(_ code: String, l10n: L10n) -> String {
        let known: [String: (String, String)] = [
            "quality_report_unavailable": ("تقرير الجودة غير متاح؛ حُفظ الملف المتاح للمراجعة.", "Quality report unavailable; the available file was saved for review."),
            "quality_review_required": ("تحتاج النتيجة إلى مراجعة؛ يمكنك تنزيلها والاطلاع على الملاحظات.", "This result needs review; you can download it and inspect the findings."),
            "artifact_integrity_needs_review": ("تعذر تأكيد سلامة بنية الملف؛ احتُفظ بالنسخة المتاحة.", "The file structure could not be verified; the available copy was retained."),
            "processing_incomplete_result_preserved": ("توقفت المعالجة قبل اكتمالها؛ حُفظت النتيجة المتاحة.", "Processing stopped early; the available result was preserved."),
            "low_confidence_pages": ("قد تحتوي بعض الصفحات على أخطاء في قراءة النص. يُنصح بمراجعتها.", "Text recognition may be less accurate on some pages. Please review them."),
            "handwriting_detected": ("يحتوي المستند على نص بخط اليد. راجع هذا النص للتأكد من صحة قراءته.", "The document contains handwriting; review those parts."),
            "fallback_pages": ("تعذرت قراءة نص بعض الصفحات، فحُفظت صورها في أماكنها مع تنبيه.", "Some pages could not be read and were kept in place as pictures with a notice."),
            "missing_alt_text": ("بعض الصور ليس لها وصف نصي.", "Some images have no text description."),
            "relaxed_layout": ("بُسّط تخطيط بعض الصفحات للحفاظ على النص.", "Some page layouts were simplified to preserve the text."),
            "summary_unavailable": ("تم حفظ المستند كاملًا، لكن تعذر إعداد ملخصه. افتح الملف في القارئ لإعادة طلب الملخص.", "The full document was saved, but its summary could not be prepared. Open the document in the reader to request the summary again."),
            "partial_source_pages_failed": ("تعذرت قراءة بعض الصفحات فحُفظت صورها.", "Some pages could not be read and were kept as images."),
            "translation_quality_degraded_retained": ("قد تكون بعض الأجزاء غير مترجمة بالكامل. راجعها في الملف.", "A few parts may not be fully translated. Please review them.")
        ]
        let key = code.lowercased()
        if let match = known[key] { return l10n.t(match.0, match.1) }
        let readable = code.replacingOccurrences(of: "_", with: " ")
        return l10n.t("ملاحظة في تقرير الجودة: \(readable)", "Quality report note: \(readable)")
    }
}


/// The pages to review, copied from the original PDF into a small PDF to
/// send to a sighted helper. Pages that are not in the file are skipped.
enum ReviewPagesExport {
    static func pdf(from source: URL, pages: [Int], title: String, arabic: Bool) -> URL? {
        guard let original = PDFDocument(url: source) else { return nil }
        let output = PDFDocument()
        for number in Set(pages).sorted() where number >= 1 && number <= original.pageCount {
            if let page = original.page(at: number - 1)?.copy() as? PDFPage {
                output.insert(page, at: output.pageCount)
            }
        }
        guard output.pageCount > 0 else { return nil }
        let name = (arabic ? "صفحات للمراجعة - " : "Pages to review - ") + title
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name).appendingPathExtension("pdf")
        try? FileManager.default.removeItem(at: file)
        return output.write(to: file) ? file : nil
    }
}
