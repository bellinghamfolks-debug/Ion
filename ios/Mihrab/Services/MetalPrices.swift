import Foundation
import Observation

/// Today's gold and silver prices per gram for the zakat calculator, from the app's server.
/// The last prices for each currency are kept on the device, so the calculator still has
/// them offline (with their date shown).
@MainActor
@Observable
final class MetalPrices {
    static let shared = MetalPrices()

    enum Metal: Hashable { case gold, silver }

    struct Quote: Codable, Equatable {
        let currency: String
        let goldPerGram: Decimal
        let silverPerGram: Decimal
        let updatedAt: String
        var fetchedAt: Date?

        var updatedText: String {
            let date = fetchedAt ?? ISO8601DateFormatter().date(from: updatedAt) ?? Date()
            return date.formatted(.relative(presentation: .named).locale(TimeText.locale(for: SharedStore.shared.settings)))
        }
    }

    private(set) var isLoading = false
    private var quotes: [String: Quote] = [:]
    /// What the calculator last filled in, so a refresh replaces prices the app set but not ones the user typed.
    var lastApplied: [Metal: Decimal] = [:]

    private let defaults = UserDefaults.standard
    private let storeKey = "zakat.metalQuotes"

    init() {
        if let data = defaults.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode([String: Quote].self, from: data) {
            quotes = saved
        }
    }

    func quote(for currency: String) -> Quote? { quotes[currency.uppercased()] }

    func load(currency: String, force: Bool = false) async {
        let code = currency.uppercased()
        if !force, let q = quotes[code], let at = q.fetchedAt, Date().timeIntervalSince(at) < 3600 { return }
        guard let api = APIClient() else { return }
        isLoading = true
        defer { isLoading = false }
        struct Reply: Decodable {
            let currency: String
            let goldPerGram: Double
            let silverPerGram: Double
            let updatedAt: String
        }
        do {
            let r = try await api.get("v1/metals?currency=\(code)", as: Reply.self)
            guard r.goldPerGram > 0, r.silverPerGram > 0 else { return }
            quotes[code] = Quote(currency: code, goldPerGram: Self.money(r.goldPerGram), silverPerGram: Self.money(r.silverPerGram),
                                 updatedAt: r.updatedAt, fetchedAt: Date())
            if let data = try? JSONEncoder().encode(quotes) { defaults.set(data, forKey: storeKey) }
        } catch {
            DiagnosticLog.shared.record("zakat", "metal prices unavailable: \(String(describing: error))")
        }
    }

    private static func money(_ d: Double) -> Decimal {
        Decimal(string: String(format: "%.2f", d), locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(d)
    }
}
