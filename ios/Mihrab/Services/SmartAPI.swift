import Foundation
import UIKit
import PrayerKit

/// The server's optional helpers. Each call carries the app's anonymous token, which only limits
/// use; nothing identifies the person.
enum SmartAPI {
    static var isAvailable: Bool { APIClient() != nil }

    static func post<B: Encodable & Sendable, T: Decodable & Sendable>(_ path: String, _ body: B, as type: T.Type) async throws -> T {
        guard let api = APIClient() else { throw APIError.notConfigured }
        let token = await AssistantService.deviceToken(api: api)
        do {
            return try await api.post(path, body: body, token: token, as: type)
        } catch APIError.badStatus(401) {
            // The token was made for another server key: get a fresh one once.
            KeychainStore.remove("assistant.token")
            let fresh = await AssistantService.deviceToken(api: api)
            return try await api.post(path, body: body, token: fresh, as: type)
        }
    }

    /// The words for a failure, also spoken with VoiceOver so it is not left waiting in silence.
    @MainActor static func message(for error: Error, otherwise key: String) -> String {
        let text: String
        if case .badStatus(429)? = error as? APIError { text = L10n.t("smart.limit") }
        else { text = Connectivity.message(for: error, otherwise: key) }
        if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(text) }
        return text
    }
}

// MARK: - Search by meaning

struct MeaningHit: Identifiable, Hashable, Sendable {
    var id: String { "\(surah):\(from)" }
    let surah: Int
    let from: Int
    let to: Int
    let topic: String
    let text: String
    let spoken: String
    let surahName: String
}

enum MeaningSearch {
    private struct Body: Encodable, Sendable { let query: String; let language: String }
    private struct Response: Decodable, Sendable {
        struct Item: Decodable, Sendable { let reference: String; let opening: String; let topic: String }
        let results: [Item]
    }

    /// The server returns references only. Each is shown with the mushaf's own words, and only when
    /// the ayah really opens with the words that came with it.
    @MainActor
    static func run(_ query: String, store: QuranStore, style: QuranTextStyle) async throws -> [MeaningHit] {
        let response = try await SmartAPI.post("v1/quran/meaning", Body(query: query, language: L10n.languageCode), as: Response.self)
        AnalyticsService.shared.count("meaning_search")
        return response.results.compactMap { item in
            guard let ref = AssistantService.parse(item.reference),
                  AssistantService.openingMatches(item.opening, ref: ref, quran: store) else { return nil }
            let ayahs = (ref.from...max(ref.from, ref.to)).compactMap { store.ayah(surah: ref.surah, number: $0, style: style) }
            guard !ayahs.isEmpty else { return nil }
            return MeaningHit(surah: ref.surah, from: ref.from, to: ref.to, topic: item.topic,
                              text: ayahs.map { "\($0.text) \(AyahRow.marker($0.number))" }.joined(separator: " "),
                              spoken: ayahs.map(\.spoken).joined(separator: " "),
                              surahName: store.surahs.first { $0.id == ref.surah }?.localizedName ?? "")
        }
    }
}

// MARK: - A question on an ayah

struct AyahAnswer: Decodable, Sendable {
    struct Quote: Decodable, Hashable, Sendable { let source: String; let title: String; let aya: Int; let text: String }
    struct Tafsir: Decodable, Hashable, Identifiable, Sendable { var id: String { key }; let key: String; let title: String; let text: String }
    let answered: Bool
    let answer: String
    let quotes: [Quote]
    let tafsirs: [Tafsir]
}

// MARK: - The hadith checker

struct HadithCheck: Decodable, Sendable {
    struct Match: Decodable, Identifiable, Hashable, Sendable {
        let id: Int
        let text: String
        let grade: String
        let attribution: String
        /// "same" or "similar"
        let match: String
        let url: String
    }
    let matches: [Match]
    let collection: String
    let size: Int
}
