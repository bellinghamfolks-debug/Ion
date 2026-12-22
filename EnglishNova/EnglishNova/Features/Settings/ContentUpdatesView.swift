import SwiftUI

@MainActor
final class ContentUpdatesViewModel: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case needsAppUpdate(minimum: String)
        case available(version: Int, notes: String)
        case installing
        case installed(version: Int)
        case failed(String)
    }

    @Published var status: Status = .idle
    @Published var currentVersion: Int?
    private var manifest: RemoteContentManifest?

    func loadCurrent(repository: CourseRepositoryProtocol) async {
        currentVersion = try? await repository.catalog().version
    }

    func check(service: ContentUpdateService, repository: CourseRepositoryProtocol) async {
        status = .checking
        AccessibilityNotification.Announcement(L("جارٍ التحقق من التحديثات")).post()
        await loadCurrent(repository: repository)
        do {
            let value = try await service.check()
            manifest = value
            if let current = currentVersion, value.version <= current {
                status = .upToDate
            } else if Self.isOlder(Self.appVersion, than: value.minimumAppVersion) {
                status = .needsAppUpdate(minimum: value.minimumAppVersion)
            } else {
                status = .available(version: value.version, notes: value.notesAr)
            }
        } catch APIError.server(let code, _) where code == 404 {
            status = .upToDate
        } catch {
            DiagnosticsCenter.shared.log("error", "تعذر التحقق من تحديث المنهج", ["error": "\(error)"])
            status = .failed(Self.friendly(error))
        }
        announce()
    }

    func install(service: ContentUpdateService, repository: CourseRepositoryProtocol) async {
        guard let manifest else { return }
        status = .installing
        do {
            _ = try await service.install(manifest)
            _ = try await repository.refresh()
            currentVersion = manifest.version
            status = .installed(version: manifest.version)
        } catch {
            DiagnosticsCenter.shared.log("error", "تعذر تثبيت تحديث المنهج", ["error": "\(error)"])
            status = .failed(Self.friendly(error))
        }
        announce()
    }

    private func announce() {
        let text: String
        switch status {
        case .upToDate: text = LE("منهجك هو الأحدث.", "Your curriculum is up to date.")
        case .available: text = LE("يوجد تحديث جديد للمنهج.", "A curriculum update is available.")
        case .installed: text = LE("تم تثبيت التحديث.", "The update was installed.")
        case .needsAppUpdate: text = LE("هذا التحديث يحتاج نسخة أحدث من التطبيق.", "This update needs a newer version of the app.")
        case .failed(let message): text = message
        default: return
        }
        AccessibilityNotification.Announcement(text).post()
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
                if let version = model.currentVersion {
                    LabeledContent(LE("إصدار المنهج الحالي", "Current curriculum version"), value: "\(version)")
                }
                switch model.status {
                case .idle:
                    Text(L("يمكنك التحقق من وجود نسخة أحدث من محتوى المنهج."))
                case .upToDate:
                    Label(LE("منهجك هو الأحدث. لا يوجد تحديث الآن.", "Your curriculum is up to date. No update right now."),
                          systemImage: "checkmark.circle.fill")
                case let .needsAppUpdate(minimum):
                    Label(LfE("يوجد تحديث للمنهج لكنه يحتاج إصدار التطبيق %@ أو أحدث. حدّث التطبيق أولًا.",
                              "A curriculum update needs app version %@ or newer. Update the app first.", minimum),
                          systemImage: "arrow.up.circle")
                case .checking:
                    ProgressView(L("جارٍ التحقق من التحديثات"))
                case let .available(version, notes):
                    LabeledContent(L("الإصدار المتاح"), value: "\(version)")
                    if !notes.isEmpty { Text(L(notes)) }
                    Button(L("تنزيل التحديث")) {
                        Task {
                            await model.install(
                                service: container.contentUpdateService,
                                repository: container.courseRepository
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                case .installing:
                    ProgressView(L("جارٍ تثبيت المحتوى"))
                case let .installed(version):
                    Label(Lf("تم تثبيت الإصدار %@", "\(version)"), systemImage: "checkmark.seal.fill")
                case let .failed(message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                }
            }

            Section(L("التحقق من الملف")) {
                Text(L("قبل استخدام أي تحديث، يتحقق التطبيق من الاتصال الآمن وبصمة الملف ثم يحاول قراءة المنهج كاملًا."))
                    .font(.subheadline)
                Text(L("إذا لم يثبت التحديث بنجاح، يبقى المنهج المدمج مع التطبيق متاحًا."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button(L("التحقق من وجود تحديث")) {
                Task { await model.check(service: container.contentUpdateService, repository: container.courseRepository) }
            }
            .disabled(model.status == .checking || model.status == .installing)
        }
        .navigationTitle(L("تحديث المنهج"))
        .task { await model.loadCurrent(repository: container.courseRepository) }
    }
}
