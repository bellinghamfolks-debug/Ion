import SwiftUI

/// What the AI features may keep or use, chosen by the learner and enforced by the server.
struct PrivacyControlsView: View {
    @EnvironmentObject private var account: AccountService
    @AppStorage(DiagnosticsCenter.enabledKey) private var diagnosticsOn = true
    @AppStorage(ItemStats.agreedKey) private var qualityAgreed = false
    @State private var settings: [String: Bool] = [:]
    @State private var required: [String] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var confirm: Deletion?

    enum Deletion: String, Identifiable {
        case tutorMemory = "tutor-memory", coach
        var id: String { rawValue }
    }

    var body: some View {
        List {
            if !account.isAuthenticated {
                Section {
                    Text(LE("بدون حساب لا يُحفظ عنك شيء على الخادم. تعلّمك كله على جهازك.",
                            "Without an account nothing about you is kept on the server; all your learning stays on your device."))
                }
            } else if loading {
                ProgressView(LE("جارٍ التحميل…", "Loading…"))
            } else {
                Section {
                    toggle("tutorMemory", LE("المدرّس يتذكّر مكالماتي", "My tutor remembers my calls"),
                           LE("يحفظ ملاحظات قصيرة وأخطاءك ليكمل معك من حيث توقفتما. إيقافه يحذف ما حُفظ.",
                              "Keeps short notes and your mistakes to pick up where you left off. Turning it off deletes what was kept."))
                    toggle("personalization", LE("التخصيص من تقدّمي", "Personalise from my progress"),
                           LE("يقرأ المدرّب والمدرّس تقدّمك المتزامن ليعرفا سبب أخطائك، ويكتبا لك تدريبًا، ويوجّها أيامك. ويُحفظ سنةً سجل لما اختاره النظام كل يوم وسببه ونتيجته، لإصلاحه وتحسينه، دون نص إجاباتك. عند إيقافه لا يُستخدم تقدّمك، ويُحذف السجل وما استنتجه مدرّبك، وتسير أيامك بقواعد التطبيق وحدها.",
                              "The coach and tutor read your synced progress to find out why your mistakes happen, write practice for you and guide your days. A record of what the system chose each day, why and with what result is kept for a year, to repair and improve it, without the text of your answers. Off: your progress is not used, the record and what the coach concluded are deleted, and your days follow the app's own rules."))
                    toggle("callSummaries", LE("حفظ ملخّصات المكالمات", "Keep call summaries"),
                           LE("يحفظ ملخّصًا قصيرًا لكل مكالمة.", "Keeps a short summary of each call."))
                } header: {
                    Text(LE("ما يحفظه ويستخدمه الذكاء الاصطناعي", "What the AI keeps and uses"))
                }

                Section(LE("احذف ما حُفظ", "Delete what was kept")) {
                    Button(role: .destructive) { confirm = .tutorMemory } label: {
                        Text(LE("احذف ذاكرة المدرّس عنّي", "Delete my tutor's memory"))
                    }
                    Button(role: .destructive) { confirm = .coach } label: {
                        Text(LE("احذف ما يعرفه مدرّبك عنّي", "Delete what my coach knows about me"))
                    }
                }
            }

            Section {
                Toggle(LE("تسجيل التشخيص على جهازي", "Record diagnostics on my device"), isOn: $diagnosticsOn)
                if account.isAuthenticated && !loading {
                    toggle("diagnosticsAutoSend", LE("إرسال التشخيص تلقائيًا عند حدوث مشكلة", "Send diagnostics automatically when a problem happens"),
                           LE("بيانات وصفية فقط، بدون إجاباتك أو كلامك.", "Metadata only, never your answers or what you say."))
                }
                Toggle(isOn: $qualityAgreed) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(LE("المساعدة في اكتشاف الأسئلة الخطأ", "Help find questions with mistakes"))
                        Text(LE("عدد الإجابات الصحيحة والخاطئة لكل سؤال، دون اسمك أو إجابتك.", "How many times each question was right or wrong, without your name or answer."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .onChange(of: qualityAgreed) { _, on in if !on { ItemStats.forget() } }
                NavigationLink(LE("التشخيص والدعم", "Diagnostics and support")) { DiagnosticsView() }
            } header: {
                Text(LE("التشخيص", "Diagnostics"))
            }

            if !required.isEmpty {
                Section {
                    ForEach(required, id: \.self) { Label($0, systemImage: "lock.fill") }
                } header: {
                    Text(LE("ما نحتاجه دائمًا لتشغيل الخدمة", "What we always need to run the service"))
                } footer: {
                    Text(LE("يمكنك حذف حسابك وكل ما يخصه من صفحة الحساب في أي وقت.",
                            "You can delete your account and everything in it from the Account page at any time."))
                }
            }

            Section {
                NavigationLink(L("سياسة الخصوصية")) { PrivacyView() }
            }

            if let problem {
                Text(problem).foregroundStyle(.red)
            }
        }
        .navigationTitle(LE("الخصوصية", "Privacy"))
        .diagnosticsScreen("Privacy")
        .task { await load() }
        .confirmationDialog(LE("تأكيد الحذف", "Confirm deletion"), isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible) {
            Button(LE("احذف", "Delete"), role: .destructive) {
                if let confirm { Task { await delete(confirm) } }
            }
            Button(L("إلغاء"), role: .cancel) {}
        }
    }

    private func toggle(_ key: String, _ title: String, _ detail: String) -> some View {
        Toggle(isOn: Binding(get: { settings[key] ?? true }, set: { value in
            settings[key] = value
            Task { await save() }
        })) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Server

    private struct PrivacyResponse: Decodable {
        let settings: [String: Bool]
        let required: [String]
    }

    private let api = APIClient(configuration: APIConfiguration(baseURL: nil))

    private func load() async {
        guard let token = account.token else { loading = false; return }
        do {
            let response = try await api.get(path: "privacy", response: PrivacyResponse.self, bearerToken: token)
            settings = response.settings
            required = response.required
            UserDefaults.standard.set(response.settings["diagnosticsAutoSend"] ?? false, forKey: DiagnosticsCenter.autoSendKey)
        } catch {
            problem = LE("تعذر تحميل إعدادات الخصوصية.", "Privacy settings could not be loaded.")
        }
        loading = false
    }

    private func save() async {
        guard let token = account.token else { return }
        do {
            let response = try await api.send(path: "privacy", method: "PUT", body: settings,
                                              response: PrivacyResponse.self, bearerToken: token)
            settings = response.settings
            UserDefaults.standard.set(response.settings["diagnosticsAutoSend"] ?? false, forKey: DiagnosticsCenter.autoSendKey)
            // The server has deleted it; the phone forgets it too.
            if response.settings["personalization"] == false { CoachGuideStore.shared.forget() }
            AccessibilityNotification.Announcement(LE("حُفظ", "Saved")).post()
        } catch {
            problem = LE("تعذر حفظ الإعداد. حاول مرة أخرى.", "The setting could not be saved. Try again.")
        }
    }

    private func delete(_ what: Deletion) async {
        guard let token = account.token else { return }
        struct Deleted: Decodable { let deleted: Bool }
        do {
            _ = try await api.send(path: "privacy/\(what.rawValue)", method: "DELETE", body: Optional<EmptyBody>.none,
                                   response: Deleted.self, bearerToken: token)
            if what == .coach { CoachGuideStore.shared.forget() }
            AccessibilityNotification.Announcement(LE("حُذف", "Deleted")).post()
        } catch {
            problem = LE("تعذر الحذف الآن.", "Could not delete right now.")
        }
        confirm = nil
    }
}
