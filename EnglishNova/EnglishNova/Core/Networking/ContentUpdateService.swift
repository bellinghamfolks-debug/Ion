import Foundation

/// The published content: every file the app reads its lessons, library, courses and exams from.
struct ContentPack: Codable, Equatable {
    struct File: Codable, Equatable {
        let name: String
        let sha256: String
        /// The compressed size, which is what is downloaded.
        let download: Int
        let url: URL
    }

    let version: Int
    let minimumAppVersion: String
    let notesAr: String
    let files: [File]
}

enum ContentUpdateError: LocalizedError {
    case insecureURL
    case checksumMismatch
    case packageTooLarge
    case invalidCatalog
    case unavailableStorage

    var errorDescription: String? {
        switch self {
        case .insecureURL: return LE("رابط المحتوى غير آمن، فلم يُنزَّل شيء.", "The content link is not secure, so nothing was downloaded.")
        case .checksumMismatch: return LE("وصل ملف ناقص أو متغيّر. حاول مرة أخرى.", "A file arrived incomplete or changed. Try again.")
        case .packageTooLarge: return L("حزمة المحتوى أكبر من الحد الآمن.")
        case .invalidCatalog: return LE("تعذرت قراءة المحتوى الجديد، فبقي محتواك كما هو.", "The new content could not be read, so yours stays as it was.")
        case .unavailableStorage: return L("تعذر الوصول إلى مساحة التخزين المحلية.")
        }
    }
}

extension Notification.Name {
    /// An update of the content was installed. Open screens can load again.
    static let contentDidChange = Notification.Name("content.didChange")
}

actor ContentUpdateService {
    private let apiClient: APIClient
    private let files: ContentFiles
    private let session: URLSession
    private static let largestFile = 15 * 1_024 * 1_024

    init(apiClient: APIClient, files: ContentFiles = .shared, session: URLSession = .shared) {
        self.apiClient = apiClient
        self.files = files
        self.session = session
    }

    func check() async throws -> ContentPack {
        try await apiClient.get(path: "v1/content/pack", response: ContentPack.self)
    }

    /// The files this app uses.
    private func known(_ pack: ContentPack) -> [ContentPack.File] { pack.files.filter { ContentFiles.names.contains($0.name) } }

    /// Only what differs from the content already on the phone.
    func downloads(for pack: ContentPack) -> [ContentPack.File] {
        known(pack).filter { files.source(of: $0.name, sha256: $0.sha256) == .download }
    }

    /// Downloads, checks and reads every new file, then puts them all in use together.
    func install(_ pack: ContentPack, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let needed = downloads(for: pack)
        guard needed.allSatisfy({ $0.url.scheme?.lowercased() == "https" }) else { throw ContentUpdateError.insecureURL }
        guard let folder = try? files.incoming(pack.version) else { throw ContentUpdateError.unavailableStorage }
        let total = Double(max(needed.map(\.download).reduce(0, +), 1))
        var done = 0
        for item in needed {
            let place = ContentFiles.file(item.name, in: folder)
            // Downloaded before the connection was lost last time.
            let earlier = try? Data(contentsOf: place)
            if earlier.map(ContentFiles.digest) != item.sha256 {
                let data = try await download(item)
                do { try LibraryStore.check(item.name, data) } catch {
                    DiagnosticsCenter.shared.log("library", "ملف في تحديث المحتوى لا يُقرأ", ["file": item.name, "error": String(describing: error).prefix(300).description])
                    throw ContentUpdateError.invalidCatalog
                }
                do { try data.write(to: place, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } catch {
                    throw ContentUpdateError.unavailableStorage
                }
            }
            done += item.download
            progress(Double(done) / total)
        }
        do {
            try files.activate(pack.version, files: Dictionary(known(pack).map { ($0.name, $0.sha256) }, uniquingKeysWith: { first, _ in first }))
        } catch { throw ContentUpdateError.unavailableStorage }
    }

    private func download(_ item: ContentPack.File) async throws -> Data {
        let request = URLRequest(url: item.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw APIError.invalidResponse }
        guard data.count <= Self.largestFile else { throw ContentUpdateError.packageTooLarge }
        guard ContentFiles.digest(data) == item.sha256 else { throw ContentUpdateError.checksumMismatch }
        return data
    }
}
