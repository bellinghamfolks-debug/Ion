import Foundation

/// Where a lesson was left, with everything already answered, so it goes on from the same question.
struct LessonPlace: Codable, Equatable {
    /// The next step to do. Equal to `count` in the correction round.
    var index: Int
    /// Steps in the lesson when it was saved. A lesson that has changed since starts again.
    var count: Int
    var evidence: [LessonExerciseEvidence]
    var missed: [String]
    var correct: Int
    /// Study time not yet counted in the day's minutes.
    var seconds: Double
    var updatedAt = Date.now

    static func half(of count: Int) -> Int { max(1, count / 2) }
    var half: Int { Self.half(of: count) }
}

enum LessonPlaces {
    private static let key = "lesson.places"
    private static let kept = 20

    static func all(_ defaults: UserDefaults = .standard) -> [String: LessonPlace] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: LessonPlace].self, from: $0) } ?? [:]
    }

    static func place(_ lessonID: String, defaults: UserDefaults = .standard) -> LessonPlace? { all(defaults)[lessonID] }

    static func save(_ lessonID: String, _ place: LessonPlace, defaults: UserDefaults = .standard) {
        var places = all(defaults)
        places[lessonID] = place
        if places.count > kept, let oldest = places.min(by: { $0.value.updatedAt < $1.value.updatedAt })?.key { places[oldest] = nil }
        write(places, defaults)
    }

    static func clear(_ lessonID: String, defaults: UserDefaults = .standard) {
        var places = all(defaults)
        guard places.removeValue(forKey: lessonID) != nil else { return }
        write(places, defaults)
    }

    private static func write(_ places: [String: LessonPlace], _ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(places) { defaults.set(data, forKey: key) }
    }
}
