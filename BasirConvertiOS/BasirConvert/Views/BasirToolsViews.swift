import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The tools on the New tab beside conversion: video description,
/// the currency reader, images to one PDF, instant offline read, asking about a
/// picture, and comparing two versions.
enum BasirTool: String, Identifiable {
    case video, currency, imagesToPDF, instantRead, compare, privacyReview, operationsLedger
    var id: String { rawValue }
}

struct BasirToolsSection: View {
    @EnvironmentObject private var l10n: L10n
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tool: BasirTool?
    @State private var search = ""
    /// Folded by default so the New screen opens on converting a file.
    @AppStorage("new_screen_tools_expanded") private var expanded = false
    // The operations and cost ledger is the owner's record, not a way to
    // start a task: it lives in Settings › More.
    private var groups: [(String, [BasirTool])] {
        [(l10n.t("الفيديو والعملات", "Video and currency"), [.video, .currency]),
         (l10n.t("إعداد المستندات وحمايتها", "Document preparation and privacy"), [.instantRead, .imagesToPDF, .privacyReview, .compare])]
    }
    private var toolCount: Int { groups.reduce(0) { $0 + $1.1.count } }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            tools.padding(.top, BasirSpacing.m)
        } label: {
            Text(l10n.t("أدوات أخرى (\(toolCount))", "More tools (\(toolCount))"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
        .tint(BasirPalette.accent)
        .fullScreenCover(item: $tool) { selected in
            switch selected {
            case .operationsLedger: OperationsLedgerView()
            case .privacyReview: PrivacyReviewView()
            case .video: VideoDescribeView()
            case .currency: CurrencyReaderView()
            case .imagesToPDF: ImagesToPDFView()
            case .instantRead: InstantReadView()
            case .compare: CompareVersionsView()
            }
        }
    }

    private var tools: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]
        return VStack(alignment: .leading, spacing: 24) {
            TextField(l10n.t("البحث في الأدوات", "Search tools"), text: $search)
                .submitLabel(.search)
                .padding(.horizontal, BasirSpacing.m)
                .frame(minHeight: 48)
                .background(BasirPalette.subtleFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(BasirPalette.accent.opacity(0.45), lineWidth: 1))
                .accessibilityHint(l10n.t("تصفية الأدوات حسب الاسم أو الوصف", "Filter tools by name or description"))
            ForEach(groups.indices, id: \.self) { index in
                let group = groups[index]
                let visible = group.1.filter { item in
                    let info = metadata(item)
                    return search.isEmpty || (info.0 + info.1).localizedCaseInsensitiveContains(search)
                }
                if !visible.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeading(title: group.0)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(visible) { item in
                                let info = metadata(item)
                                SourceTile(title: info.0, detail: info.1, systemImage: info.2) { tool = item }
                            }
                        }
                    }
                }
            }
        }
    }
    private func metadata(_ tool: BasirTool) -> (String, String, String) {
        switch tool {
        case .privacyReview: return (l10n.t("حماية بيانات المستند", "Document privacy"), l10n.t("حجب المعلومات الحساسة محليًا قبل المشاركة", "Redact sensitive information locally before sharing"), "hand.raised.square.fill")
        case .operationsLedger: return (l10n.t("العمليات والتكلفة", "Operations and costs"), l10n.t("سجل تفصيلي وفق إعدادات الاحتفاظ", "Detailed ledger under your retention settings"), "chart.bar.doc.horizontal")
        case .video: return (l10n.t("وصف الفيديو وترجمة الحوار", "Video description and translation"), l10n.t("تحليل المشاهد والنصوص والحوار", "Analyze scenes, visible text and dialogue"), "play.rectangle.on.rectangle.fill")
        case .currency: return (l10n.t("التعرّف على العملات", "Currency recognition"), l10n.t("قراءة قيمة الورقة النقدية بالكاميرا", "Read banknote denominations using the camera"), "banknote.fill")
        case .imagesToPDF: return (l10n.t("إنشاء PDF من الصور", "Create PDF from images"), l10n.t("ترتيب الصور وتجميعها في مستند واحد", "Arrange and combine images in one document"), "photo.stack.fill")
        case .instantRead: return (l10n.t("القراءة دون اتصال", "Offline reading"), l10n.t("استخراج النص على الجهاز دون إرساله", "Extract text on your device without uploading"), "bolt.horizontal.circle.fill")
        case .compare: return (l10n.t("مقارنة المستندات", "Document comparison"), l10n.t("عرض الإضافات والحذف والتغييرات بين نسختين", "Review additions, deletions and changes between versions"), "arrow.left.arrow.right.circle.fill")
        }
    }
}

// MARK: - Instant read

struct InstantReadView: View {
    @EnvironmentObject private var l10n: L10n
    @Environment(\.dismiss) private var dismiss
    @State private var showCapture = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var working = false
    @State private var message: String?
    @State private var result: ReaderSession?
    @State private var pageProgress: (done: Int, total: Int)?

    struct ReaderSession: Identifiable {
        let id = UUID()
        let title: String
        let blocks: [ReaderBlock]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    Text(l10n.t("اقرأ النص مباشرة على جهازك دون إنترنت. إذا كان المستند يحتوي على جداول أو نص عربي معقد، فاستخدم «تحويل إلى Word» للحصول على تنسيق أكثر تفصيلًا.",
                                "Extract text on your device and open it in the reader without an internet connection. For tables or complex Arabic text, try Convert to Word for a more detailed result."))
                        .fixedSize(horizontal: false, vertical: true)
                    if !InstantReader.supportsArabic {
                        InlineMessage(text: l10n.t("التعرف على النص داخل الصور متاح بالإنجليزية فقط في إصدار iOS الحالي على جهازك. أما ملفات PDF التي تحتوي على نص قابل للتحديد، فيمكن استخراج نصها بلغته الأصلية.",
                                                   "Text recognition in images is available only in English on your current iOS version. Selectable text in PDFs can still be extracted in its original language."),
                                      isError: false)
                    }
                    PrimaryActionButton(title: l10n.t("تصوير موجَّه", "Guided capture"), systemImage: "viewfinder") {
                        showCapture = true
                    }
                    SecondaryActionButton(title: l10n.t("اختيار صورة", "Photo from library"), systemImage: "photo") {
                        showPhotos = true
                    }
                    SecondaryActionButton(title: l10n.t("اختيار PDF أو صورة", "PDF or image file"), systemImage: "folder") {
                        showFiles = true
                    }
                    if working {
                        if let pageProgress, pageProgress.total > 1 {
                            ProgressView(value: Double(pageProgress.done), total: Double(pageProgress.total)) {
                                Text(l10n.t("الصفحات المقروءة: \(pageProgress.done) من \(pageProgress.total)",
                                            "Pages read: \(pageProgress.done) of \(pageProgress.total)"))
                            }
                            .accessibilityElement(children: .combine)
                        } else {
                            ProgressView(l10n.t("جارٍ استخراج النص على جهازك…", "Extracting text on your device…"))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    if let message { InlineMessage(text: message, isError: true) }
                }
                .appScreenContent()
            }
            .background(BasirPalette.background.ignoresSafeArea())
            .foregroundStyle(BasirPalette.primaryText)
            .navigationTitle(l10n.t("قراءة فورية", "Instant read"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(l10n.t("إغلاق", "Close")) { dismiss() } }
            }
        }
        .escapeToDismiss { dismiss() }
        .fullScreenCover(isPresented: $showCapture) {
            GuidedCaptureView { pages in
                showCapture = false
                read(pages)
            } onCancel: { showCapture = false }
        }
        .fullScreenCover(isPresented: $showPhotos) {
            PhotoLibraryPicker { urls in
                showPhotos = false
                read(urls)
            } onError: { error in
                showPhotos = false
                message = error.localizedDescription
            } onCancel: { showPhotos = false }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showFiles) {
            BasirDocumentPicker(contentTypes: [.pdf, .image], allowsMultipleSelection: false) { urls in
                showFiles = false
                read(urls)
            } onCancel: { showFiles = false }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $result) { session in
            DocumentReaderView(title: session.title, blocks: session.blocks)
        }
    }

    private func read(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        working = true
        message = nil
        let arabic = l10n.isArabic
        let title = urls.count == 1 ? urls[0].deletingPathExtension().lastPathComponent : l10n.t("قراءة فورية", "Instant read")
        pageProgress = nil
        Task {
            let outcome = await Task.detached(priority: .userInitiated) {
                try? await InstantReader.read(urls, isArabic: arabic) { done, total in
                    Task { @MainActor in
                        pageProgress = (done, total)
                        // A spoken note every few pages, not on each one.
                        if total > 3, done < total, done % 3 == 0 {
                            UIAccessibility.post(notification: .announcement,
                                                 argument: l10n.t("الصفحات المقروءة: \(done) من \(total)", "Pages read: \(done) of \(total)"))
                        }
                    }
                }
            }.value
            working = false
            pageProgress = nil
            guard let outcome, !outcome.blocks.isEmpty else {
                message = l10n.t("تعذر استخراج نص قابل للقراءة على جهازك. جرّب «تحويل إلى Word».",
                                 "No readable text could be extracted on your device. Try Convert to Word.")
                UIAccessibility.post(notification: .announcement, argument: message ?? "")
                return
            }
            if outcome.pagesSkipped > 0 {
                message = l10n.t("تقتصر القراءة الفورية على أول \(InstantReader.maximumPages) صفحة. لمعالجة الملف كاملًا، استخدم «تحويل إلى Word».",
                                 "Instant read is limited to the first \(InstantReader.maximumPages) pages. Use Convert to Word to process the whole file.")
            }
            result = ReaderSession(title: title, blocks: outcome.blocks)
        }
    }
}

// MARK: - Compare two versions

struct CompareVersionsView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: OutputLibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var oldItem: OutputRecord?
    @State private var newItem: OutputRecord?
    @State private var changes: [TextComparison.Change]?
    @State private var summary: DocumentComparison?
    @State private var oldText = ""
    @State private var newText = ""
    @State private var working = false
    @State private var errorText: String?

    private var readable: [OutputRecord] { library.items.filter(\.isReadable) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    Text(l10n.t("اختر نسختين من ملفاتك المحوّلة لعرض الاختلافات بين نصيهما. تتم المقارنة على جهازك، ويمكنك بعدها طلب ملخص لأهم التغييرات.",
                                "Choose two converted files to compare their text on your device. After reviewing the changes, you can request a summary of the main differences."))
                        .fixedSize(horizontal: false, vertical: true)
                    picker(l10n.t("النسخة السابقة", "Earlier version"), selection: $oldItem)
                    picker(l10n.t("النسخة الجديدة", "New version"), selection: $newItem)
                    PrimaryActionButton(title: l10n.t("مقارنة النسختين", "Compare versions"), systemImage: "arrow.left.arrow.right") { compare() }
                        .disabled(oldItem == nil || newItem == nil || oldItem == newItem || working)
                    if working { ProgressView().frame(maxWidth: .infinity) }
                    if let errorText { InlineMessage(text: errorText, isError: true) }
                    if let changes { results(changes) }
                }
                .appScreenContent()
            }
            .background(BasirPalette.background.ignoresSafeArea())
            .foregroundStyle(BasirPalette.primaryText)
            .navigationTitle(l10n.t("قارن نسختين", "Compare versions"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(l10n.t("إغلاق", "Close")) { dismiss() } }
            }
        }
        .escapeToDismiss { dismiss() }
        .onAppear { library.refresh() }
    }

    private func picker(_ title: String, selection: Binding<OutputRecord?>) -> some View {
        Menu {
            ForEach(readable) { item in
                Button(item.displayName) { selection.wrappedValue = item; changes = nil; summary = nil }
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(BasirPalette.secondaryText)
                Text(selection.wrappedValue?.displayName ?? l10n.t("اختر ملفًا", "Choose a file"))
                    .font(.headline)
                    .foregroundStyle(BasirPalette.primaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .glassSurface(padding: BasirSpacing.m)
        }
        .accessibilityLabel(title)
        .accessibilityValue(selection.wrappedValue?.displayName ?? l10n.t("لم يُحدد ملف", "No file selected"))
    }

    @ViewBuilder
    private func results(_ changes: [TextComparison.Change]) -> some View {
        SectionHeading(title: changes.isEmpty ? l10n.t("النص متطابق في النسختين", "The text is identical")
                                              : l10n.t("الفروق: \(changes.count)", "Differences: \(changes.count)"))
        if !changes.isEmpty {
            if let summary {
                VStack(alignment: .leading, spacing: BasirSpacing.s) {
                    Text(l10n.t("الملخص", "Summary")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(summary.summary).fixedSize(horizontal: false, vertical: true)
                    ForEach(summary.changes.filter(\.important)) { change in
                        Text("• " + (change.after.isEmpty ? change.before : change.after))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .glassSurface()
            } else {
                SecondaryActionButton(title: l10n.t("تلخيص أبرز الفروق", "Summarize key differences"), systemImage: "sparkles") {
                    summarize()
                }
                .disabled(working)
            }
            ForEach(changes) { change in changeRow(change) }
        }
    }

    private func changeRow(_ change: TextComparison.Change) -> some View {
        let label: String
        switch change.kind {
        case .added: label = l10n.t("أُضيف", "Added")
        case .removed: label = l10n.t("حُذف", "Removed")
        case .changed: label = l10n.t("تغيّر", "Changed")
        }
        return VStack(alignment: .leading, spacing: BasirSpacing.xs) {
            Text(label).font(.subheadline.weight(.bold))
                .foregroundStyle(change.kind == .removed ? BasirPalette.danger : BasirPalette.accent)
            if !change.before.isEmpty {
                Text((change.kind == .changed ? l10n.t("قبل التعديل: ", "Before: ") : "") + change.before)
                    .strikethrough(change.kind == .removed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !change.after.isEmpty {
                Text((change.kind == .changed ? l10n.t("بعد التعديل: ", "After: ") : "") + change.after)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(padding: BasirSpacing.m)
        .accessibilityElement(children: .combine)
    }

    private func compare() {
        guard let oldItem, let newItem else { return }
        working = true
        errorText = nil
        summary = nil
        Task {
            let parsed = await Task.detached(priority: .userInitiated) { () -> ([ReaderBlock], [ReaderBlock])? in
                guard let old = try? DocxExtractor.parse(url: oldItem.url),
                      let new = try? DocxExtractor.parse(url: newItem.url) else { return nil }
                return (ReaderContent.blocks(from: old), ReaderContent.blocks(from: new))
            }.value
            working = false
            guard let parsed else {
                errorText = l10n.t("تعذر فتح أحد الملفين.", "One of the files could not be opened.")
                return
            }
            let result = TextComparison.compare(old: TextComparison.paragraphs(of: parsed.0),
                                                new: TextComparison.paragraphs(of: parsed.1))
            oldText = DocumentAssistant.text(of: parsed.0)
            newText = DocumentAssistant.text(of: parsed.1)
            changes = result
            UIAccessibility.post(notification: .announcement, argument: result.isEmpty
                ? l10n.t("النسختان متطابقتان في النص.", "The two versions have the same text.")
                : l10n.t("اكتملت المقارنة. الفروق: \(result.count).", "Comparison complete. Differences found: \(result.count)."))
        }
    }

    private func summarize() {
        working = true
        errorText = nil
        Task {
            defer { working = false }
            do {
                let result = try await DocumentAssistant.send(
                    AssistRequestBody(task: .compare, language: l10n.isArabic ? "ar" : "en", text: newText, otherText: oldText),
                    as: DocumentComparison.self, configuration: settings.configuration)
                summary = result
                UIAccessibility.post(notification: .announcement, argument: result.summary)
            } catch {
                errorText = DocumentAssistant.message(for: error, l10n: l10n)
            }
        }
    }
}
