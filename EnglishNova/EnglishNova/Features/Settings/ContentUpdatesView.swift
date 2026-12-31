import SwiftUI

@MainActor
final class ContentUpdatesViewModel: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case needsAppUpdate(minimum: String)
        case available(version: Int, notes: String, size: Int)
        case installing(Double)
        case installed(version: Int)
        case failed(String)
    }

    @Published var status: Status = .idle
    @Published var currentVersion = ContentFiles.shared.version
    private var pack: ContentPack?

    var isBusy: Bool {
        switch status {
        case .checking, .installing: return true
        default: return false
        }
    }

    func check(service: ContentUpdateService) async {
        status = .checking
        AccessibilityNotification.Announcement(L("جارٍ التحقق من التحديثات")).post()
        currentVersion = ContentFiles.shared.version
        do {
            let value = try await service.check()
            pack = value
            if value.version <= currentVersion {
                status = .upToDate
            } else if Self.isOlder(Self.appVersion, than: value.minimumAppVersion) {
                status = .needsAppUpdate(minimum: value.minimumAppVersion)
            } else {
                let size = await service.downloads(for: value).map(\.download).reduce(0, +)
                status = .available(version: value.version, notes: value.notesAr, size: size)
            }
        } catch APIError.server(let code, _) where code == 404 {
            status = .upToDate
        } catch {
            DiagnosticsCenter.shared.log("error", "تعذر التحقق من تحديث المحتوى", ["error": "\(error)"])
            status = .failed(Self.friendly(error))
        }
        announce()
    }

    func install(service: ContentUpdateService, repository: CourseRepositoryProtocol) async {
        guard let pack else { return }
        status = .installing(0)
        AccessibilityNotification.Announcement(LE("بدأ التنزيل.", "The download started.")).post()
        do {
            try await service.install(pack) { share in
                Task { @MainActor [weak self] in
                    guard let self, case .installing = self.status else { return }
                    self.status = .installing(share)
                }
            }
            _ = try await repository.refresh()
            currentVersion = ContentFiles.shared.version
            status = .installed(version: currentVersion)
            NotificationCenter.default.post(name: .contentDidChange, object: nil)
        } catch {
            DiagnosticsCenter.shared.log("error", "تعذر تثبيت تحديث المحتوى", ["error": "\(error)"])
            status = .failed(Self.friendly(error))
        }
        announce()
    }

    private func announce() {
        let text: String
        switch status {
        case .upToDate: text = LE("محتواك هو الأحدث.", "Your content is up to date.")
        case .available: text = LE("يوجد محتوى جديد.", "New content is available.")
        case .installed: text = LE("تم تثبيت المحتوى الجديد.", "The new content was installed.")
        case .needsAppUpdate: text = LE("المحتوى الجديد يحتاج نسخة أحدث من التطبيق.", "The new content needs a newer version of the app.")
        case .failed(let message): text = message
        default: return
        }
        AccessibilityNotification.Announcement(text).post()
    }

    static func megabytes(_ bytes: Int) -> String {
        String(format: "%.1f", max(Double(bytes) / 1_048_576, 0.1))
    }

    private static func friendly(_ error: Error) -> String {
        if let content = error as? ContentUpdateError, let text = content.errorDescription { return text }
        if error is URLError {
            return LE("لا يوجد اتصال بالإنترنت. تأكد من الاتصال ثم حاول مرة أخرى.", "No internet connection. Check your connection and try again.")
        }
        return LE("تعذر الوصول إلى الخادم الآن. حاول مرة أخرى بعد قليل.", "The server could not be reached right now. Try again shortly.")
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static func isOlder(_ version: String, than other: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }
        let b = other.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x < y }
        }
        return false
    }
}

struct ContentUpdatesView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var model = ContentUpdatesViewModel()

    var body: some View {
        List {
            Section(L("حالة المحتوى")) {
                LabeledContent(LE("إصدار المحتوى الحالي", "Current content version"), value: "\(model.currentVersion)")
                switch model.status {
                case .idle:
                    Text(LE("تحقق لترى إن كان هناك محتوى أحدث.", "Check whether there is newer content."))
                case .upToDate:
                    Label(LE("محتواك هو الأحدث. لا يوجد تحديث الآن.", "Your content is up to date. No update right now."),
                          systemImage: "checkmark.circle.fill")
                case let .needsAppUpdate(minimum):
                    Label(LfE("المحتوى الجديد يحتاج إصدار التطبيق %@ أو أحدث. حدّث التطبيق أولًا.",
                              "The new content needs app version %@ or newer. Update the app first.", minimum),
                          systemImage: "arrow.up.circle")
                case .checking:
                    ProgressView(L("جارٍ التحقق من التحديثات"))
                case let .available(version, notes, size):
                    LabeledContent(L("الإصدار المتاح"), value: "\(version)")
                    if !notes.isEmpty { Text(notes) }
                    if size > 0 {
                        LabeledContent(LE("حجم التنزيل", "Download size"), value: LfE("%@ ميغابايت", "%@ MB", ContentUpdatesViewModel.megabytes(size)))
                    }
                    Button(L("تنزيل التحديث")) {
                        Task { await model.install(service: container.contentUpdateService, repository: container.courseRepository) }
                    }
                    .buttonStyle(.borderedProminent)
                case let .installing(share):
                    ProgressView(value: share) { Text(LE("جارٍ تنزيل المحتوى وتثبيته", "Downloading and installing the content")) }
                case let .installed(version):
                    Label(LfE("تم تثبيت الإصدار %@. تقدّمك كما هو. إن بقيت شاشة على المحتوى القديم، أغلق التطبيق وافتحه.",
                              "Version %@ was installed. Your progress is unchanged. If a screen still shows the older content, close the app and open it again.", "\(version)"),
                          systemImage: "checkmark.seal.fill")
                case let .failed(message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                }
            }

            Button(L("التحقق من وجود تحديث")) {
                Task { await model.check(service: container.contentUpdateService) }
            }
            .disabled(model.isBusy)

            Section(LE("ما الذي يتحدّث من هنا؟", "What is updated here?")) {
                Text(LE("كل المحتوى: دروس المسار، والقواعد والكتابة، والمقالات والمواقف ومهمات التكلم، والمكتبة والكلمات، وأسئلة تحديد المستوى و IELTS و STEP.",
                        "All the content: the path's lessons, grammar and writing, articles, situations and speaking missions, the library and words, and the placement, IELTS and STEP questions."))
                Text(LE("الشاشات والميزات الجديدة تصل مع نسخة جديدة من التطبيق.", "New screens and features come with a new version of the app."))
                Text(LE("ينزّل التطبيق ما تغيّر فقط، ويتأكد من سلامته قبل استخدامه. إن لم يكتمل التحديث بقي محتواك كما هو.",
                        "Only what changed is downloaded, and it is checked before it is used. If an update doesn't finish, your content stays as it was."))
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        .navigationTitle(LE("تحديث المحتوى", "Content update"))
    }
}
