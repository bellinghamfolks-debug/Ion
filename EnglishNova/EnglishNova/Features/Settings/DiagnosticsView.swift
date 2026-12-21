import SwiftUI

/// Diagnostics and support: what the app recorded, and sending it to the developer.
struct DiagnosticsView: View {
    @AppStorage(DiagnosticsCenter.enabledKey) private var enabled = true
    @State private var events: [DiagnosticsCenter.Event] = []
    @State private var note = ""
    @State private var sending = false
    @State private var sentCode: String?
    @State private var failed = false
    @State private var filter = "all"
    @State private var reportURL: URL?

    private let categories: [(String, String)] = [
        ("all", LE("الكل", "All")), ("hang", LE("تعليق", "Hangs")), ("error", LE("أخطاء", "Errors")),
        ("network", LE("الخادم", "Server")), ("voice", LE("الصوت الطبيعي", "Natural voice")),
        ("call", LE("المكالمات", "Calls")), ("nav", LE("التنقّل", "Screens")), ("crash", LE("انهيارات", "Crashes")),
    ]

    var body: some View {
        List {
            Section {
                Toggle(LE("تسجيل التشخيص على جهازي", "Record diagnostics on my device"), isOn: $enabled)
            } footer: {
                Text(LE("يسجّل التطبيق ما يحدث فيه: الشاشات، ومدة طلبات الخادم، وتحميل الأصوات، والأخطاء، وأي تعليق في الواجهة. لا يسجّل إجاباتك ولا ما تكتبه أو تقوله، ويحذف البريد والمفاتيح. يبقى السجل على جهازك ولا يُرسل إلا عندما تختار ذلك.",
                        "The app records what happens in it: screens, server request times, voice loading, errors and any interface hang. It never records your answers or what you type or say, and removes emails and keys. The log stays on your device and is only sent when you choose."))
            }

            Section(LE("ملخّص", "Summary")) {
                LabeledContent(LE("الأحداث المسجّلة", "Recorded events"), value: "\(events.count)")
                LabeledContent(LE("حالات تعليق", "Hangs"), value: "\(events.filter { $0.category == "hang" }.count)")
                LabeledContent(LE("أخطاء", "Errors"), value: "\(events.filter { $0.category == "error" }.count)")
                let voice = events.filter { $0.category == "voice" }.compactMap { Int($0.info["ms"] ?? "") }
                if !voice.isEmpty {
                    LabeledContent(LE("متوسط تحميل الصوت الطبيعي", "Average natural-voice load"),
                                   value: LfE("%@ ث", "%@ s", String(format: "%.1f", Double(voice.reduce(0, +)) / Double(voice.count) / 1000)))
                }
            }

            Section(LE("أرسل للمطوّر", "Send to the developer")) {
                TextField(LE("صف المشكلة باختصار (اختياري)", "Describe the problem briefly (optional)"), text: $note, axis: .vertical)
                Button {
                    Task {
                        sending = true
                        failed = false
                        sentCode = await DiagnosticsCenter.shared.send(note: note)
                        failed = sentCode == nil
                        sending = false
                        if let sentCode {
                            AccessibilityNotification.Announcement(LfE("أُرسل التقرير. رمزه %@", "Report sent. Its code is %@", sentCode)).post()
                        }
                    }
                } label: {
                    Label(sending ? LE("جارٍ الإرسال…", "Sending…") : LE("أرسل تقرير التشخيص", "Send the diagnostics report"),
                          systemImage: "paperplane.fill")
                }
                .disabled(sending)
                if let sentCode {
                    LabeledContent(LE("رمز التقرير", "Report code"), value: sentCode)
                        .textSelection(.enabled)
                    Text(LE("أرسل هذا الرمز للمطوّر مع وصف المشكلة. يُحتفظ بالتقرير 30 يومًا ثم يُحذف.",
                            "Give this code to the developer with a description. The report is kept for 30 days, then deleted."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if failed {
                    Text(LE("تعذر الإرسال الآن. يمكنك مشاركة الملف بدلًا من ذلك.", "Could not send right now. You can share the file instead."))
                        .foregroundStyle(.red)
                }
                if let reportURL {
                    ShareLink(item: reportURL) {
                        Label(LE("شارك ملف التقرير", "Share the report file"), systemImage: "square.and.arrow.up")
                    }
                }
            }

            Section(LE("السجل", "Log")) {
                Picker(LE("النوع", "Type"), selection: $filter) {
                    ForEach(categories, id: \.0) { Text($0.1).tag($0.0) }
                }
                ForEach(shown.prefix(300)) { event in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.message).font(.subheadline.weight(.semibold))
                        Text(event.time.formatted(date: .omitted, time: .standard)).font(.caption).foregroundStyle(.secondary)
                        if !event.info.isEmpty {
                            Text(event.info.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: " • "))
                                .font(.caption2).foregroundStyle(.secondary)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Button(role: .destructive) {
                    DiagnosticsCenter.shared.clear()
                    events = []
                } label: {
                    Text(LE("امسح السجل", "Clear the log"))
                }
            }
        }
        .navigationTitle(LE("التشخيص والدعم", "Diagnostics and support"))
        .diagnosticsScreen("Diagnostics")
        .task { await reload() }
        .refreshable { await reload() }
    }

    /// Reads the log and writes the shareable file off the main thread.
    private func reload() async {
        let result = await Task.detached(priority: .userInitiated) {
            (DiagnosticsCenter.shared.snapshot(), DiagnosticsCenter.shared.reportFile())
        }.value
        events = result.0
        reportURL = result.1
    }

    private var shown: [DiagnosticsCenter.Event] {
        let list = filter == "all" ? events : events.filter { $0.category == filter }
        return list.reversed()
    }
}
