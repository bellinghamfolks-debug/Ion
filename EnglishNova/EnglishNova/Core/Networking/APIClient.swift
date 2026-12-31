import Foundation

struct APIConfiguration {
    let baseURL: URL?
    var timeout: TimeInterval = 30
}

enum APIError: LocalizedError {
    case missingBaseURL
    case insecureBaseURL
    case responseTooLarge
    case invalidResponse
    case server(status: Int, message: String)
    case decoding(Error)

    var errorDescription: String? {
        switch self {
        case .missingBaseURL: return L("لم يتم تعيين عنوان الخادم.")
        case .insecureBaseURL: return L("عنوان الخادم يجب أن يكون HTTPS صالحًا.")
        case .responseTooLarge: return L("استجابة الخادم أكبر من الحد الآمن.")
        case .invalidResponse: return L("استجابة غير صالحة من الخادم.")
        case let .server(status, message): return "خطأ خادم رقم \(status): \(message)"
        case let .decoding(error): return "تعذر قراءة الاستجابة: \(error.localizedDescription)"
        }
    }
}

struct EmptyBody: Encodable {}

/// Automatic simulator tests must never spend the owner's money: unless the
/// test run asks for it, every request that costs something is refused inside
/// the app before it leaves. Debug builds only; release builds always return false.
enum PaidRequestGuard {
    static let paidPaths = ["ai/", "coach/", "fun/", "ielts/", "speech/", "library/", "placement/writing",
                            "placement/report", "voice/speak", "live", "guide"]

    static func isPaid(_ path: String) -> Bool {
        path != "ai/quota" && paidPaths.contains { path.hasPrefix($0) }
    }

    static func blocks(_ path: String) -> Bool {
        #if DEBUG
        // The guide's pictures are taken with an example learner that exists only on that simulator.
        if GuideShots.isOn { return true }
        return ProcessInfo.processInfo.environment["ENGLISHNOVA_UITEST_FREE"] == "1" && isPaid(path)
        #else
        return false
        #endif
    }
}

final class APIClient {
    private let configuration: APIConfiguration
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder: JSONDecoder = {
        let value = JSONDecoder()
        value.dateDecodingStrategy = .iso8601
        return value
    }()

    init(configuration: APIConfiguration) {
        self.configuration = configuration
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = configuration.timeout
        config.waitsForConnectivity = true
        self.session = URLSession(configuration: config)
    }

    func get<Response: Decodable>(path: String, response: Response.Type,
                                  bearerToken: String? = nil) async throws -> Response {
        try await send(path: path, method: "GET", body: Optional<EmptyBody>.none,
                       response: response, bearerToken: bearerToken)
    }

    func get<Response: Decodable>(path: String, query: [String: String], response: Response.Type,
                                  bearerToken: String? = nil) async throws -> Response {
        try await send(path: path, method: "GET", body: Optional<EmptyBody>.none,
                       response: response, bearerToken: bearerToken, query: query)
    }

    func send<Response: Decodable, Body: Encodable>(
        path: String,
        method: String = "GET",
        body: Body? = nil,
        response: Response.Type,
        bearerToken: String? = nil,
        query: [String: String] = [:]
    ) async throws -> Response {
        if PaidRequestGuard.blocks(path) { throw APIError.server(status: 503, message: "blocked in free test run") }
        guard let baseURL = ServerEndpoint.currentURL ?? configuration.baseURL else { throw APIError.missingBaseURL }
        guard baseURL.scheme?.lowercased() == "https", baseURL.host != nil else { throw APIError.insecureBaseURL }
        var url = baseURL.appendingPathComponent(path)
        if !query.isEmpty, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            url = components.url ?? url
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearerToken { request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try encoder.encode(body) }

        let requestStarted = Date()
        let data: Data
        let urlResponse: URLResponse
        do {
            (data, urlResponse) = try await session.data(for: request)
        } catch {
            DiagnosticsCenter.shared.measure("network", "تعذر الوصول للخادم", started: requestStarted,
                                             ["path": path, "error": (error as NSError).localizedDescription])
            throw error
        }
        let status = (urlResponse as? HTTPURLResponse)?.statusCode ?? 0
        DiagnosticsCenter.shared.measure("network", "\(method) \(path)", started: requestStarted,
                                         ["status": String(status), "bytes": String(data.count)])
        guard data.count <= 10 * 1_024 * 1_024 else { throw APIError.responseTooLarge }
        guard let http = urlResponse as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let rawMessage = String(data: data.prefix(1_000), encoding: .utf8) ?? "Unknown"
            if rawMessage.contains("monthly_budget") { UserDefaults.standard.set(true, forKey: PaidFeatures.key) }
            throw APIError.server(status: http.statusCode, message: rawMessage)
        }
        do { return try decoder.decode(Response.self, from: data) }
        catch { throw APIError.decoding(error) }
    }
}
