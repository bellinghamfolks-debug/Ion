import AVFoundation
import SwiftUI
import Foundation

/// Settings: everyday options here, document and model options
/// under "Advanced", and policies and help under "About Basir".
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var network: NetworkMonitor
    @State private var changingLock = false
    @AppStorage("basir_pronunciation_rules") private var pronunciationRules = ""
    @AppStorage("prefer_compact_result") private var preferCompactResult = true
    @AppStorage("progress_announcements") private var progressAnnouncements = true
    @AppStorage("task_history_days") private var taskHistoryDays = 0
    @AppStorage("weekly_diagnostic_reminder") private var weeklyReminder = false
    @AppStorage("share_starts_conversion") private var shareStartsConversion = true
    @State private var showMoreSettings = false
    @State private var confirmReset = false
    @State private var showTour = false
    @State private var weeklySummary: SharedFile?

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: BasirSpacing.l) {
                        Text(l10n.t("الإعدادات", "Settings"))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        essentialsCard
                        languageCard
                        feedbackCard
                        helpCard
                        DisclosureGroup(isExpanded: $showMoreSettings) {
                            VStack(alignment: .leading, spacing: BasirSpacing.l) {
                                appearanceCard
                                VStack(alignment: .leading, spacing: 12) {
                                    SectionHeading(title: l10n.t("قاموس النطق", "Pronunciation dictionary"))
                                    Text(l10n.t("اكتب الاسم أو الاختصار ثم = ثم طريقة نطقه، كل قاعدة في سطر. يتغير الصوت فقط، ويبقى نص المستند كما هو.", "Enter a name or abbreviation, then = and its spoken form, one rule per line. Only speech changes; document text stays intact."))
                                        .font(.subheadline)
                                    TextField(l10n.t("مثل: STC=إس تي سي", "Example: STC=ess tee see"), text: $pronunciationRules, axis: .vertical)
                                        .lineLimit(3...8).textFieldStyle(.roundedBorder)
                                }.glassSurface()
                                networkCard
                                privacyCard
                            }
                            .padding(.top, BasirSpacing.s)
                        } label: {
                            Text(l10n.t("إعدادات إضافية: المظهر والنطق والشبكة والخصوصية",
                                        "More settings: appearance, pronunciation, network and privacy"))
                                .font(.headline)
                        }
                        .tint(BasirPalette.accent)
                        SectionHeading(title: l10n.t("المزيد", "More"))
                        VStack(spacing: 0) {
                            settingsLink(l10n.t("العمليات والتكلفة", "Operations and costs"),
                                         detail: l10n.t("سجل تفصيلي للمهام والاستهلاك وفق إعدادات الاحتفاظ",
                                                        "A detailed record of tasks and usage under your retention settings"),
                                         systemImage: "chart.bar.doc.horizontal") { OperationsLedgerView() }
                            Divider().padding(.leading, 44)
                            settingsLink(l10n.t("مساحة ملفات التصدير", "Export storage"), detail: l10n.t("مراجعة الأحجام وحذف النسخ المؤقتة باختيارك", "Review sizes and delete temporary copies selectively"), systemImage: "externaldrive") { ExportStorageView() }
                            Divider().padding(.leading, 44)
                            settingsLink(l10n.t("الترجمة", "Translation"),
                                         detail: settings.translation.summary(l10n),
                                         systemImage: "character.bubble") { TranslationSettingsView() }
                            Divider().padding(.leading, 44)
                            settingsLink(l10n.t("خيارات متقدمة", "Advanced options"),
                                         detail: l10n.t("محتوى ملف Word وجودة التحويل وقراءة ملفات PDF",
                                                        "Word file content, conversion quality, and PDF reading"),
                                         systemImage: "slider.horizontal.3") { AdvancedSettingsView() }
                            Divider().padding(.leading, 44)
                            settingsLink(l10n.t("تواصل معنا", "Contact us"),
                                         detail: l10n.t("للاستفسارات والملاحظات والاقتراحات",
                                                        "Questions, feedback, and suggestions"),
                                         systemImage: "envelope") { ContactFormView() }
                            Divider().padding(.leading, 44)
                            settingsLink(l10n.t("عن بصير", "About Basir"),
                                         detail: l10n.t("الشروط والخصوصية والمساعدة", "Terms, privacy, and help"),
                                         systemImage: "info.circle") { AboutBasirView() }
                        }
                        .glassSurface(padding: BasirSpacing.s)
                    }
                    .appScreenContent(bottomPadding: 24)
                }
            }
            .foregroundStyle(BasirPalette.primaryText)
            .navigationTitle(l10n.t("الإعدادات", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("تم", "Done")) {
                        settings.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(BasirPalette.accent)
                }
            }
            .onDisappear { settings.save() }
        }
        .escapeToDismiss {
            settings.save()
            dismiss()
        }
    }

    /// The few choices most people need, first.
    private var essentialsCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("الأساسيات", "Essentials"), systemImage: "star.circle")
            Toggle(l10n.t("تنزيل نسخة أصغر من ملف Word (النص كما هو)", "Download a smaller copy of the Word file (same text)"),
                   isOn: $preferCompactResult)
            Text(l10n.t("النص والعناوين والجداول والأوصاف كما هي تمامًا؛ تُحفظ صور الصفحات بحجم أصغر فيصبح التنزيل أسرع. قد ينتظر بصير بضع دقائق حتى تجهز النسخة الأصغر.",
                        "Text, headings, tables and descriptions stay exactly the same; page pictures are stored smaller so the download is faster. Basir may wait a few minutes for the smaller copy."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(l10n.t("تخطي الصفحات الفارغة", "Skip blank pages"), isOn: $settings.skipBlankPages)
                .onChange(of: settings.skipBlankPages) { _ in settings.save() }
            Toggle(l10n.t("إعلانات التقدم بصوت VoiceOver", "Progress announcements with VoiceOver"), isOn: $progressAnnouncements)
            Toggle(l10n.t("بدء التحويل مباشرة للملفات المرسلة إلى بصير من «مشاركة»", "Start converting files shared to Basir right away"),
                   isOn: $shareStartsConversion)
            LabeledContent(l10n.t("حذف سجل المهام المنتهية", "Remove finished task records")) {
                Picker(l10n.t("حذف سجل المهام المنتهية", "Remove finished task records"), selection: $taskHistoryDays) {
                    Text(l10n.t("أبدًا", "Never")).tag(0)
                    Text(l10n.t("بعد 7 أيام", "After 7 days")).tag(7)
                    Text(l10n.t("بعد 30 يومًا", "After 30 days")).tag(30)
                    Text(l10n.t("بعد 90 يومًا", "After 90 days")).tag(90)
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            Text(l10n.t("يُحذف سجل المهمة فقط؛ تبقى ملفات Word في «ملفاتي».",
                        "Only the task record is removed; Word files stay in My files."))
                .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .sheet(isPresented: $showTour) { AppTourView() }
        .sheet(item: $weeklySummary) { ActivityShareView(urls: [$0.url]) }
    }

    /// Help, diagnostics and reset: useful, but not everyday choices.
    private var helpCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("المساعدة والتشخيص", "Help and diagnostics"), systemImage: "questionmark.circle")
            SecondaryActionButton(title: l10n.t("جولة صوتية سريعة في بصير", "A quick spoken tour of Basir"),
                                  systemImage: "figure.walk.circle") { showTour = true }
            SecondaryActionButton(title: l10n.t("ملخص التشخيص لآخر 7 أيام", "Diagnostic summary for the last 7 days"),
                                  systemImage: "waveform.path.ecg") {
                weeklySummary = WeeklyDiagnostics.makeFile(arabic: l10n.isArabic).map { SharedFile(url: $0) }
            }
            Toggle(l10n.t("تذكير أسبوعي بملخص التشخيص", "Weekly reminder for the diagnostic summary"), isOn: $weeklyReminder)
                .onChange(of: weeklyReminder) { enabled in WeeklyDiagnostics.scheduleReminder(enabled: enabled, arabic: l10n.isArabic) }
            Button(role: .destructive) { confirmReset = true } label: {
                Label(l10n.t("إعادة الإعدادات الموصى بها", "Reset to recommended settings"), systemImage: "arrow.counterclockwise")
                    .frame(minHeight: 44)
            }
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .confirmationDialog(l10n.t("إعادة الإعدادات الموصى بها؟", "Reset to recommended settings?"),
                            isPresented: $confirmReset, titleVisibility: .visible) {
            Button(l10n.t("إعادة الضبط", "Reset"), role: .destructive) {
                settings.resetToRecommended()
                preferCompactResult = true
                progressAnnouncements = true
                taskHistoryDays = 0
                UIAccessibility.post(notification: .announcement,
                                     argument: l10n.t("أُعيدت الإعدادات الموصى بها", "Recommended settings restored"))
            }
        } message: {
            Text(l10n.t("تعود خيارات التحويل والشبكة والأصوات والإشعارات إلى قيمها الموصى بها. تبقى اللغة والمظهر وقفل التطبيق والخصوصية والترجمة كما هي.",
                        "Conversion, network, sound and notification choices return to their recommended values. Language, appearance, app lock, privacy and translation stay as they are."))
        }
    }

    private func settingsLink<Destination: View>(
        _ title: String,
        detail: String,
        systemImage: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: BasirSpacing.m) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(BasirPalette.accent)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(BasirPalette.primaryText)
                    Text(detail).font(.footnote).foregroundStyle(BasirPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BasirPalette.tertiaryText)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .padding(.horizontal, BasirSpacing.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("لغة التطبيق", "App language"), systemImage: "globe")
            AccessibleSelectionRow(
                title: "العربية",
                selected: l10n.language == .arabic,
                selectedValue: l10n.t("محددة", "Selected")
            ) { l10n.language = .arabic }
            AccessibleSelectionRow(
                title: "English",
                selected: l10n.language == .english,
                selectedValue: l10n.t("محددة", "Selected")
            ) { l10n.language = .english }
        }
        .glassSurface()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("المظهر", "Appearance"), systemImage: "circle.lefthalf.filled")
            ForEach(AppAppearance.allCases) { option in
                AccessibleSelectionRow(
                    title: option.title(l10n),
                    selected: settings.appearance == option,
                    selectedValue: l10n.t("محدد", "Selected")
                ) {
                    settings.appearance = option
                    OperationFeedback.selectionChanged()
                }
            }
            if BasirTheme.supportsInAppHighContrast {
                Toggle(isOn: $settings.highContrast) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t("تباين عالٍ", "High contrast"))
                            .font(.body.weight(.semibold))
                        Text(l10n.t("يزيد وضوح النص وحدود العناصر على الخلفية.", "Clearer contrast between text and backgrounds, with more visible borders."))
                            .font(.footnote)
                            .foregroundStyle(BasirPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(BasirPalette.accent)
            } else {
                Text(l10n.t("لتوضيح النص والحدود، فعّل «زيادة التباين» من إعدادات تسهيلات الاستخدام في iPhone.",
                            "For clearer text and borders, turn on Increase Contrast in your iPhone’s Accessibility settings."))
                    .font(.footnote)
                    .foregroundStyle(BasirPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassSurface()
    }

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("الإنترنت واستئناف المهام", "Internet and task resumption"), systemImage: "wifi")
            Toggle(l10n.t("رفع الملفات عبر Wi‑Fi فقط", "Upload only on Wi-Fi"), isOn: $settings.wifiOnly)
            Toggle(l10n.t("السماح بالمعالجة في وضع البيانات المنخفضة", "Allow processing in Low Data Mode"), isOn: $settings.allowLowData)
            Toggle(l10n.t("استئناف المهام تلقائيًا", "Resume tasks automatically"), isOn: $settings.automaticResume)
            Text(networkDescription)
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .onChange(of: settings.wifiOnly) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.allowLowData) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.automaticResume) { _ in settings.save(); OperationFeedback.selectionChanged() }
    }

    /// The switch shows the saved state; flipping it asks for Face ID or the
    /// passcode, and only a successful check changes the setting.
    private var appLockBinding: Binding<Bool> {
        Binding(
            get: { settings.appLock },
            set: { enabled in
                guard !changingLock else { return }
                changingLock = true
                Task { @MainActor in
                    await AppLock.change(to: enabled, settings: settings, l10n: l10n)
                    changingLock = false
                }
            }
        )
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("الخصوصية", "Privacy"), systemImage: "lock.shield.fill")
            Toggle(l10n.t("قفل بصير ببصمة الوجه أو رمز الدخول", "Lock Basir with Face ID or passcode"), isOn: appLockBinding)
                .disabled(changingLock)
            Toggle(l10n.t("حذف الملفات من الخادم بعد التنزيل", "Delete files from the server after download"), isOn: $settings.deleteServerCopy)
            Toggle(l10n.t("الاحتفاظ بالبيانات", "Retain data"), isOn: $settings.collectionEnabled)
            Toggle(l10n.t("استبعاد محتوى الملفات وأسمائها وعناوينها", "Exclude file contents, names and titles"), isOn: $settings.collectionMetadataOnly)
                .disabled(!settings.collectionEnabled)
            Text(l10n.t("مفعّل افتراضيًا لحفظ نشاط الاستخدام وبيانات العمليات ومعلومات الجهاز المتاحة. عند إيقافه يتوقف التسجيل والاحتفاظ الإضافي للطلبات الجديدة من هذا الجهاز. عند استبعاد المحتوى تبقى البيانات التشغيلية فقط. لا تُسجّل كلمات المرور أو رموز الوصول.", "Enabled by default to retain usage activity, operation records and available device metadata. Turning it off stops additional collection and retention for new requests from this device. Excluding content retains operational metadata only. Passwords and access tokens are never logged."))
                .font(.footnote).foregroundStyle(BasirPalette.secondaryText)
            Text(l10n.t("عند تفعيل القفل، يلزم التحقق من هويتك كلما عدت إلى بصير. الحذف بعد التنزيل يزيل النسخة النشطة من المهمة. إذا كان الاحتفاظ مفعّلًا، تبقى نسخة محفوظة وفق سياسة الاحتفاظ. استبعاد المحتوى يمنع تضمين الملفات وأسمائها وعناوينها في النسخ المحفوظة الجديدة. إيقاف الاحتفاظ لا يحذف السجلات السابقة تلقائيًا. يُتاح الإخفاء أثناء القراءة ضمن خيارات القارئ.", "App lock requires verification each time you return. Deletion after download removes the active task copy. With retention enabled, a retained copy remains under the retention policy. Content exclusion prevents files, names and titles from entering new retained copies. Turning retention off does not automatically erase existing records. Reading-time masking is available in reader options."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .onChange(of: settings.deleteServerCopy) { _ in OperationFeedback.selectionChanged() }
    }

    private var feedbackCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("الأصوات والإشعارات", "Sounds and notifications"), systemImage: "speaker.wave.2.fill")
            LabeledContent(l10n.t("الصوت والاهتزاز أثناء المهام", "Task sounds and vibrations")) {
                Picker(l10n.t("الصوت والاهتزاز أثناء المهام", "Task sounds and vibrations"), selection: $settings.soundTheme) {
                    Text(l10n.t("بلا صوت أو اهتزاز", "No sound or haptics")).tag(SoundTheme.off)
                    Text(l10n.t("هادئ", "Gentle")).tag(SoundTheme.gentle)
                    Text(l10n.t("واضح", "Clear")).tag(SoundTheme.clear)
                    Text(l10n.t("اهتزاز فقط", "Haptics only")).tag(SoundTheme.tactile)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(BasirPalette.accent)
            }
            Toggle(l10n.t("إشعار عند اكتمال المهمة", "Notify when a task completes"), isOn: $settings.notificationsEnabled)
                .onChange(of: settings.notificationsEnabled) { enabled in
                    settings.save()
                    if enabled {
                        Task {
                            if await OperationFeedback.requestNotificationPermission() {
                                PushRegistrar.shared.registerForRemoteNotifications()
                            }
                        }
                    }
                }
            NotificationStatusView()
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .onChange(of: settings.soundTheme) { _ in settings.save() }
    }

    private var networkDescription: String {
        guard network.snapshot.isConnected else {
            return l10n.t("لا يوجد اتصال بالإنترنت الآن.", "The device is currently offline.")
        }
        var parts = [network.snapshot.usesWiFi ? l10n.t("متصل عبر Wi‑Fi", "Connected by Wi-Fi")
                                                   : l10n.t("متصل عبر بيانات الهاتف", "Connected by cellular data")]
        if network.snapshot.isConstrained {
            parts.append(l10n.t("وضع البيانات المنخفضة مفعّل", "Low Data Mode is active"))
        }
        return parts.joined(separator: " • ")
    }
}

/// Model, Word content, and PDF / presentation options.
struct AdvancedSettingsView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: SettingsStore
    @AppStorage("keep_screen_awake_download") private var keepScreenAwake = true
    @AppStorage("announce_download_progress") private var announceDownload = true

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    Text(l10n.t("خيارات متقدمة", "Advanced options"))
                        .font(.title.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    modelCard
                    outputCard
                    documentCard
                }
                .appScreenContent(bottomPadding: 24)
            }
        }
        .foregroundStyle(BasirPalette.primaryText)
        .navigationTitle(l10n.t("خيارات متقدمة", "Advanced options"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var modelCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("طريقة المعالجة", "Processing"), systemImage: "brain.head.profile")
            Picker(l10n.t("طريقة المعالجة", "Processing"), selection: $settings.preferredModel) {
                ForEach(AIModelChoice.allCases) { model in
                    Text(model.title(l10n)).tag(model)
                }
            }
            .pickerStyle(.segmented)
            .tint(BasirPalette.accent)
            Text(settings.preferredModel.detail(l10n))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Picker(l10n.t("توازي صفحات PDF", "PDF page concurrency"), selection: $settings.concurrentPages) {
                Text(l10n.t("محدود", "Limited")).tag(1)
                Text(l10n.t("متوسط", "Moderate")).tag(2)
                Text(l10n.t("السعة الكاملة", "Full capacity")).tag(3)
            }
            .pickerStyle(.segmented)
            Text(l10n.t("السعة الكاملة تتيح معالجة مزيد من الصفحات بالتوازي، مع إبقاء محتوى الملف وإعدادات الجودة كما اخترتها. تتأثر السرعة بتعقيد الصفحات وسعة الخدمة المتاحة. يسري التغيير على المهام الجديدة.", "Full capacity allows more pages to run in parallel while preserving your selected content and quality settings. Speed depends on page complexity and available service capacity. Changes apply to new tasks."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassSurface()
        .onChange(of: settings.concurrentPages) { _ in
            settings.save()
            OperationFeedback.selectionChanged()
        }
        .onChange(of: settings.preferredModel) { _ in
            settings.save()
            OperationFeedback.selectionChanged()
        }
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("محتوى ملف Word", "Word file content"), systemImage: "doc.richtext.fill")
            ForEach(OutputMode.allCases) { mode in
                AccessibleSelectionRow(
                    title: mode.title(l10n),
                    detail: mode.detail(l10n),
                    selected: settings.outputMode == mode,
                    selectedValue: l10n.t("محدد", "Selected")
                ) { settings.outputMode = mode }
            }
            Toggle(l10n.t("إدراج الصور والشعارات", "Include images and logos"), isOn: $settings.embedVisuals)
            Toggle(l10n.t("شرح المعادلات الرياضية", "Explain mathematical equations"), isOn: $settings.includeMath)
            Toggle(l10n.t("الاحتفاظ بالرموز ومعانيها", "Keep symbols and their meanings"), isOn: $settings.preserveSymbols)
            Toggle(l10n.t("الاحتفاظ بالروابط", "Keep links"), isOn: $settings.preserveLinks)
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .onChange(of: settings.outputMode) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.embedVisuals) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.includeMath) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.preserveSymbols) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.preserveLinks) { _ in settings.save(); OperationFeedback.selectionChanged() }
    }

    private var documentCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("خيارات PDF والعروض", "PDF and presentation options"), systemImage: "doc.on.doc")
            Picker(l10n.t("جودة معالجة PDF", "PDF processing quality"), selection: $settings.pdfQuality) {
                Text(l10n.t("سريعة", "Fast")).tag(PDFQuality.fast)
                Text(l10n.t("متوازنة", "Balanced")).tag(PDFQuality.balanced)
                Text(l10n.t("عالية", "High")).tag(PDFQuality.accurate)
            }
            .pickerStyle(.menu)
            VStack(alignment: .leading, spacing: 7) {
                Picker(l10n.t("طريقة قراءة ملفات PDF", "How PDFs are read"), selection: $settings.pdfReading) {
                    Text(l10n.t("قراءة جميع الصفحات بالذكاء الاصطناعي", "Read every page with AI")).tag(PDFReadingMode.full)
                    Text(l10n.t("قراءة النص مباشرة عند الإمكان (أسرع)", "Read text directly when possible (faster)")).tag(PDFReadingMode.hybrid)
                }
                .pickerStyle(.menu)
                Text(settings.pdfReading == .hybrid
                     ? l10n.t("يسرّع هذا الخيار قراءة الملفات التي تحتوي على نص قابل للتحديد. يستخدم بصير الذكاء الاصطناعي للصفحات المصوّرة أو التي تتضمن صورًا أو جداول أو معادلات أو أعمدة. وإذا أظهر فحص عينة من الصفحات أن النص لا يطابق محتواها، يستخدم الذكاء الاصطناعي لقراءة الملف كاملًا.",
                              "Speeds up reading PDFs with selectable text. Basir uses AI for scanned pages and pages with images, tables, equations, or columns. If a sample check finds that the stored text does not match the pages, Basir reads the entire file with AI.")
                     : l10n.t("يستخدم بصير الذكاء الاصطناعي لقراءة صورة كل صفحة. يناسب هذا الخيار المستندات المعقدة، وقد يستغرق وقتًا أطول مع الكتب الكبيرة.",
                              "Basir uses AI to read an image of every page. This suits complex documents but can take longer for large books."))
                    .font(.footnote)
                    .foregroundStyle(BasirPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle(l10n.t("تخطي الصفحات الفارغة", "Skip blank pages"), isOn: $settings.skipBlankPages)
            Text(l10n.t("عند إيقافه تبقى كل صفحة فارغة في الملف بعبارة «صفحة فارغة»، فتطابق أرقام الصفحات الكتاب الورقي.",
                        "When off, each blank page stays in the file as “Blank page”, so page numbers match the printed book."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(l10n.t("إبقاء الشاشة مضاءة أثناء تنزيل النتيجة", "Keep the screen on while the result downloads"), isOn: $keepScreenAwake)
            Toggle(l10n.t("قراءة نسبة التنزيل بصوت VoiceOver", "Read the download percentage with VoiceOver"), isOn: $announceDownload)
            Toggle(l10n.t("استخدام النص الأصلي في PDF متى كان موثوقًا", "Use the PDF’s original text when reliable"), isOn: $settings.preferPDFText)
            VStack(alignment: .leading, spacing: 7) {
                Text(l10n.t("صفحات PDF المطلوبة", "PDF pages"))
                    .font(.subheadline.weight(.semibold))
                TextField(l10n.t("مثل: 1-20، 25", "For example: 1-20, 25"), text: $settings.pageSelection)
                    .keyboardType(.numbersAndPunctuation)
                    .padding(BasirSpacing.m)
                    .background(BasirPalette.subtleFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(l10n.t("اتركه فارغًا لمعالجة كل الصفحات.", "Leave blank to process every page."))
                    .font(.footnote)
                    .foregroundStyle(BasirPalette.secondaryText)
            }
            Toggle(l10n.t("إدراج ملاحظات الشرائح", "Include slide notes"), isOn: $settings.includeSpeakerNotes)
            Toggle(l10n.t("إدراج الشرائح المخفية", "Include hidden slides"), isOn: $settings.includeHiddenSlides)
            Picker(l10n.t("تدوير صفحات PDF", "PDF page rotation"), selection: $settings.rotationCorrection) {
                Text(l10n.t("تلقائي", "Automatic")).tag(0)
                Text("90°").tag(90)
                Text("180°").tag(180)
                Text("270°").tag(270)
            }
            .pickerStyle(.menu)
        }
        .tint(BasirPalette.accent)
        .glassSurface()
        .onChange(of: settings.pdfQuality) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.pdfReading) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.skipBlankPages) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.preferPDFText) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.pageSelection) { _ in settings.save() }
        .onChange(of: settings.includeSpeakerNotes) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.includeHiddenSlides) { _ in settings.save(); OperationFeedback.selectionChanged() }
        .onChange(of: settings.rotationCorrection) { _ in settings.save(); OperationFeedback.selectionChanged() }
    }
}

/// Public website addresses. Terms and the privacy policy are legal
/// documents, so they open on the website (always the current version);
/// help pages stay inside the app.
enum BasirPublicLinks {
    static func url(_ path: String, isArabic: Bool) -> URL? {
        guard let base = BundledServerConfiguration.current().secureBaseURL,
              var components = URLComponents(url: base.appendingPathComponent(path),
                                             resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = [URLQueryItem(name: "lang", value: isArabic ? "ar" : "en")]
        return components.url
    }
    static func endpoint(_ path: String) -> URL? {
        BundledServerConfiguration.current().secureBaseURL?.appendingPathComponent(path)
    }
}

/// Native About screen: what Basir does, version, links, and the tour.
struct AboutBasirView: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var viewModel: AppViewModel
    @Environment(\.openURL) private var openURL
    @AppStorage("onboarding_completed_v3_1") private var onboardingCompleted = true

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(short) (\(build))"
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    BasirHeroCard(title: l10n.t("بصير", "Basir"),
                                  subtitle: l10n.t("الإصدار \(version)", "Version \(version)"),
                                  systemImage: "eye.fill")
                    aboutCard
                    featuresCard
                    InfoCard(
                        title: l10n.t("الخصوصية", "Privacy"),
                        text: l10n.t(
                            "يستخدم بصير اتصالًا مشفّرًا بخادمه، ولا يتضمن إعلانات أو أدوات تتبع. لا تُستخدم ملفاتك لتدريب نموذج خاص ببصير. احتفظ بنسخك الأصلية في مكان آمن.",
                            "Basir uses an encrypted connection to its server, with no ads or tracking. Your files are not used to train a Basir-specific model. Keep your original files in a safe place."
                        ),
                        systemImage: "hand.raised.fill"
                    )
                    legalCard
                    helpCard
                    SecondaryActionButton(title: l10n.t("عرض دليل البدء", "Show getting started guide"),
                                          systemImage: "sparkles") {
                        // Close Settings first so the tour can be presented over the app.
                        viewModel.isSettingsPresented = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { onboardingCompleted = false }
                    }
                }
                .appScreenContent(bottomPadding: 24)
            }
        }
        .foregroundStyle(BasirPalette.primaryText)
        .navigationTitle(l10n.t("عن بصير", "About Basir"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            GlassSectionTitle(title: l10n.t("ما هو بصير؟", "What is Basir?"), systemImage: "eye")
            Text(l10n.t(
                "يساعدك بصير على قراءة المستندات المصوّرة بتحويلها إلى ملفات Word منظمة. تتضمن الملفات عناوين وجداول وأوصافًا نصية للصور، لتسهيل القراءة والتنقل باستخدام قارئ الشاشة. صُمم التطبيق ليراعي احتياجات المكفوفين وضعاف البصر.",
                "Basir helps you read scanned documents by turning them into structured Word files, with headings, navigable tables, and text descriptions of images. It is designed with blind and low-vision readers and screen reader use in mind."
            ))
            .font(.body)
            .foregroundStyle(BasirPalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .glassSurface()
    }

    private var featuresCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.m) {
            GlassSectionTitle(title: l10n.t("مزايا بصير", "What you can do with Basir"), systemImage: "checklist")
            feature("doc.richtext", l10n.t("تحويل PDF والصور والعروض إلى Word.", "Convert PDFs, images, and presentations to Word."))
            feature("waveform", l10n.t("تحويل التسجيلات الصوتية إلى نص مكتوب.", "Transcribe audio recordings into text."))
            feature("character.book.closed", l10n.t("ترجمة المستندات إلى 15 لغة.", "Translate documents into 15 languages."))
            feature("text.below.photo", l10n.t("وصف الصور والشعارات والرسوم داخل الملف.", "Describe images, logos, and charts inside the file."))
            feature("checkmark.shield", l10n.t("فحص النتائج قبل حفظها، مع تقرير يوضح ما يحتاج إلى مراجعة.", "Check results before saving, with a report showing any points to review."))
        }
        .glassSurface()
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: BasirSpacing.m) {
            Image(systemName: icon)
                .foregroundStyle(BasirPalette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Terms and privacy open on the website in Safari.
    private var legalCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            GlassSectionTitle(title: l10n.t("الشروط والخصوصية", "Terms and privacy"), systemImage: "doc.text.fill")
            externalLink(l10n.t("الشروط والأحكام", "Terms and Conditions"), icon: "doc.text", path: "/legal/terms")
            externalLink(l10n.t("سياسة الخصوصية", "Privacy Policy"), icon: "hand.raised", path: "/legal/privacy")
            // Required by the dataset's CC BY 4.0 licence.
            Text(l10n.t("يعتمد قارئ العملات على نموذج دُرّب باستخدام «مجموعة بيانات العملة السعودية» التي أعدّها ماروف وباصهيل وعادل من جامعة الملك عبدالعزيز، والمتاحة بترخيص CC BY 4.0، وعلى صور أوراق نقدية منشورة في Numista لأصحابها hex7ech وgyoschak وHammad Numismatics وmasterguru وsivavarma وDaniel LeBowsky وAkhtaruzzaman Prodhan، بتراخيص المشاع الإبداعي، إلى جانب صور مولّدة منها.",
                        "The currency reader uses a model trained on the Saudi Currency Dataset by Maruf, Basuhail and Adil of King Abdulaziz University, licensed under CC BY 4.0, and on banknote photos published on Numista by hex7ech, gyoschak, Hammad Numismatics, masterguru, sivavarma, Daniel LeBowsky and Akhtaruzzaman Prodhan under Creative Commons licences, along with images generated from them."))
                .font(.footnote)
                .foregroundStyle(BasirPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassSurface()
    }

    /// Help pages stay inside the app. Contact us lives once, in Settings.
    private var helpCard: some View {
        VStack(alignment: .leading, spacing: BasirSpacing.s) {
            GlassSectionTitle(title: l10n.t("المساعدة", "Help"), systemImage: "questionmark.circle.fill")
            internalLink(l10n.t("الأسئلة الشائعة", "Frequently Asked Questions"), icon: "questionmark.bubble", slug: "faq")
        }
        .glassSurface()
    }

    private func externalLink(_ title: String, icon: String, path: String) -> some View {
        Button {
            if let url = BasirPublicLinks.url(path, isArabic: l10n.isArabic) { openURL(url) }
        } label: {
            HStack(spacing: BasirSpacing.m) {
                Label(title, systemImage: icon)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.forward.square")
                    .foregroundStyle(BasirPalette.tertiaryText)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .tint(BasirPalette.accent)
        .accessibilityHint(l10n.t("يفتح في Safari", "Opens in Safari"))
    }

    private func internalLink(_ title: String, icon: String, slug: String) -> some View {
        NavigationLink {
            ServerPublicDocumentView(slug: slug, isArabic: l10n.isArabic)
        } label: {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
        }
        .tint(BasirPalette.accent)
    }
}


// R21_LEGACY_CI_MARKERS_BEGIN
// basirPublicURL("/legal/terms")
// basirPublicURL("/legal/privacy")
// basirPublicURL("/help/faq")
// basirPublicURL("/contact")
// basirPublicURL("/about")
// R21_LEGACY_CI_MARKERS_END


struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// A one-minute spoken tour: the three tabs and the main buttons. Each
/// paragraph is its own VoiceOver stop; "Listen" reads it all aloud.
struct AppTourView: View {
    @EnvironmentObject private var l10n: L10n
    @Environment(\.dismiss) private var dismiss
    @State private var speaker = AVSpeechSynthesizer()

    private var paragraphs: [String] {
        [
            l10n.t("مرحبًا بك في بصير. في أسفل الشاشة ثلاثة تبويبات: «جديد» و«ملفاتي» و«المهام».",
                   "Welcome to Basir. At the bottom of the screen are three tabs: New, My files and Tasks."),
            l10n.t("في «جديد» تختار ملفًا أو تصوّر صفحة، ثم تختار التحويل أو الترجمة أو التلخيص. يخبرك بصير بعدد الصفحات والوقت المتوقع قبل البدء.",
                   "In New you choose a file or photograph a page, then convert, translate or summarize. Basir tells you the pages and the expected time before starting."),
            l10n.t("أثناء العمل، زر «أين وصلت المهمة؟» يقرأ الحالة كاملة في جملة واحدة. يمكنك ترك بصير واستخدام تطبيق آخر؛ يصلك إشعار عند الاكتمال.",
                   "While it works, the “Where is the task now?” button reads the full status in one sentence. You can leave Basir and use another app; you are notified when it is done."),
            l10n.t("في «ملفاتي» تجد المهام قيد العمل أولًا ثم ملفاتك الجاهزة. على كل ملف اسحب لأعلى أو لأسفل لاختيار: قراءة أو مشاركة أو حذف أو غيرها.",
                   "In My files, tasks in progress come first, then your ready files. On each file swipe up or down to choose read, share, delete and more."),
            l10n.t("في تقرير الجودة جملة واحدة تلخص النتيجة، ثم قائمة الصفحات التي قد تحتاج مراجعة؛ انقر مرتين على صفحة لفتحها في القارئ.",
                   "The quality report starts with one sentence, then the pages that may need a review; double-tap a page to open it in the reader."),
            l10n.t("إن واجهتك مشكلة، افتح المهمة واضغط «إرسال تقرير تشخيصي كامل».",
                   "If something goes wrong, open the task and press “Send a complete diagnostic report”."),
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BasirSpacing.l) {
                    PrimaryActionButton(title: l10n.t("استمع إلى الجولة", "Listen to the tour"), systemImage: "play.fill") {
                        speak()
                    }
                    ForEach(paragraphs, id: \.self) { text in
                        Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .appScreenContent()
            }
            .navigationTitle(l10n.t("جولة سريعة", "Quick tour"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("تم", "Done")) { speaker.stopSpeaking(at: .immediate); dismiss() }
                }
            }
        }
        .onDisappear { speaker.stopSpeaking(at: .immediate) }
    }

    private func speak() {
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: paragraphs.joined(separator: " "))
        utterance.voice = AVSpeechSynthesisVoice(language: l10n.isArabic ? "ar-SA" : "en-US")
        if UIAccessibility.isVoiceOverRunning {
            // Let VoiceOver finish announcing the button first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { speaker.speak(utterance) }
        } else {
            speaker.speak(utterance)
        }
    }
}
