import Foundation
import CryptoKit
import Security

enum AppConfig {
    static var apiBaseURL: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "MihrabAPIBaseURL") as? String,
              !raw.isEmpty, !raw.contains("example.com"), let url = URL(string: raw) else { return nil }
        return url
    }

    static var contentPublicKey: Curve25519.Signing.PublicKey? {
        guard let b64 = Bundle.main.object(forInfoDictionaryKey: "MihrabContentPublicKey") as? String,
              let data = Data(base64Encoded: b64) else { return nil }
        return try? Curve25519.Signing.PublicKey(rawRepresentation: data)
    }

    /// The commit the build came from (set by CI), to tell builds apart in reports.
    static var buildID: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "MihrabBuildID") as? String) ?? ""
        return raw.isEmpty ? (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-") : raw
    }

    static var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0"
    }

    static var iCloudContainer: String? {
        Bundle.main.object(forInfoDictionaryKey: "MihrabICloudContainer") as? String
    }
}

/// Minimal Keychain helper for small secrets (the assistant access token).
enum KeychainStore {
    private static let service = "mihrab"

    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: key,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func remove(_ key: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - API models (mirror backend/openapi.yaml)

struct RemoteConfig: Codable, Sendable, Equatable {
    struct Flag: Codable, Sendable, Equatable {
        let enabled: Bool
        let rolloutPercent: Int
        let minAppVersion: String?
    }
    let configVersion: Int
    let flags: [String: Flag]
    let values: [String: String]
    let minSupportedVersion: String?

    static let empty = RemoteConfig(configVersion: 0, flags: [:], values: [:], minSupportedVersion: nil)
}

struct Announcement: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let titleAr: String
    let titleEn: String
    let bodyAr: String
    let bodyEn: String
    let publishedAt: Date
    let expiresAt: Date?
    /// Urgent announcements also appear once as an alert on the device.
    let urgent: Bool?
    let country: String?

    var title: String { L10n.isArabic ? titleAr : titleEn }
    var body: String { L10n.isArabic ? bodyAr : bodyEn }
}

struct ContentManifest: Codable, Sendable {
    struct Item: Codable, Sendable, Hashable {
        let key: String          // e.g. "adhkar.json", "quran.sqlite", "adhan/makkah.caf"
        let version: Int
        let url: URL
        let sha256: String
        let bytes: Int
        let kind: String         // "json" | "database" | "sound"
        let title: String?
        let license: String?
    }
    let manifestVersion: Int
    let generatedAt: Date
    let items: [Item]
}

struct SignedEnvelope: Codable, Sendable {
    let payload: String      // base64 of the JSON document
    let signature: String    // base64 Ed25519 signature over the payload bytes
    let keyID: String?
}

enum APIError: Error { case notConfigured, badStatus(Int), badSignature, decoding }

/// Thin client for the Mihrab backend. Every call is optional: the app works fully
/// offline and only uses the backend for content updates, announcements, flags and the assistant.
struct APIClient: Sendable {
    let base: URL
    let session: URLSession

    init?(session: URLSession = APIClient.defaultSession) {
        guard let base = AppConfig.apiBaseURL else { return nil }
        self.base = base
        self.session = session
    }

    static let defaultSession: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .useProtocolCachePolicy
        c.urlCache = URLCache(memoryCapacity: 2_000_000, diskCapacity: 20_000_000)
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private func request(_ path: String, method: String = "GET", body: Data? = nil, token: String? = nil) -> URLRequest {
        var url = base.appendingPathComponent(path)
        if let q = path.firstIndex(of: "?"),
           var c = URLComponents(url: base.appendingPathComponent(String(path[..<q])), resolvingAgainstBaseURL: false) {
            c.percentEncodedQuery = String(path[path.index(after: q)...])
            url = c.url ?? url
        }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-App-Version")
        r.setValue(L10n.isArabic ? "ar" : "en", forHTTPHeaderField: "Accept-Language")
        if let body { r.httpBody = body; r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return r
    }

    func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request(path))
        guard let http = response as? HTTPURLResponse else { throw APIError.decoding }
        guard (200..<300).contains(http.statusCode) else { throw APIError.badStatus(http.statusCode) }
        do { return try Self.decoder.decode(T.self, from: data) } catch { throw APIError.decoding }
    }

    /// Raw JSON, for documents the caller validates itself.
    func data(_ path: String) async throws -> Data {
        let (data, response) = try await session.data(for: request(path))
        guard let http = response as? HTTPURLResponse else { throw APIError.decoding }
        guard (200..<300).contains(http.statusCode) else { throw APIError.badStatus(http.statusCode) }
        return data
    }

    func post<B: Encodable, T: Decodable>(_ path: String, body: B, token: String? = nil, as type: T.Type) async throws -> T {
        let data = try Self.encoder.encode(body)
        let (resp, response) = try await session.data(for: request(path, method: "POST", body: data, token: token))
        guard let http = response as? HTTPURLResponse else { throw APIError.decoding }
        guard (200..<300).contains(http.statusCode) else { throw APIError.badStatus(http.statusCode) }
        do { return try Self.decoder.decode(T.self, from: resp) } catch { throw APIError.decoding }
    }

    func download(_ url: URL) async throws -> URL {
        let (file, response) = try await session.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.badStatus((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return file
    }

    /// Fetches the content manifest and verifies its Ed25519 signature with the key built into the app.
    func signedManifest() async throws -> ContentManifest {
        let envelope = try await get("v1/content/manifest", as: SignedEnvelope.self)
        guard let key = AppConfig.contentPublicKey,
              let payload = Data(base64Encoded: envelope.payload),
              let signature = Data(base64Encoded: envelope.signature),
              key.isValidSignature(signature, for: payload) else { throw APIError.badSignature }
        do { return try Self.decoder.decode(ContentManifest.self, from: payload) } catch { throw APIError.decoding }
    }
}

enum FileHash {
    static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
