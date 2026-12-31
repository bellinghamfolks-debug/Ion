import Foundation

/// How often each question is missed. Sent without a name, an account or an answer, and only if the learner agrees:
/// a question nearly everyone misses is usually a question with something wrong in it.
enum ItemStats {
    static let agreedKey = "quality.agreed", askedKey = "quality.asked"
    private static let key = "quality.items"
    private static let most = 150

    struct Count: Codable, Equatable {
        var right = 0
        var wrong = 0
        /// The learner pressed "something wrong with the question".
        var reported = 0
    }

    static func all(_ defaults: UserDefaults = .standard) -> [String: Count] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Count].self, from: $0) } ?? [:]
    }

    static func add(_ id: String, right: Bool, defaults: UserDefaults = .standard) {
        guard defaults.bool(forKey: agreedKey) else { return }
        change(id, defaults) { if right { $0.right += 1 } else { $0.wrong += 1 } }
    }

    /// Pressing the button is itself the permission, for this one question.
    static func report(_ id: String, defaults: UserDefaults = .standard) { change(id, defaults) { $0.reported += 1 } }

    static func clear(_ sent: [String: Count], defaults: UserDefaults = .standard) {
        var items = all(defaults)
        for (id, count) in sent where items[id] == count { items[id] = nil }
        write(items, defaults)
    }

    static func forget(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    /// A short, stable name for a sentence.
    static func key(_ text: String) -> String { String(ExerciseSynthesizer.stableSeed(text), radix: 36) }

    private static func change(_ id: String, _ defaults: UserDefaults, _ edit: (inout Count) -> Void) {
        var items = all(defaults)
        guard items[id] != nil || items.count < most else { return }
        edit(&items[id, default: Count()])
        write(items, defaults)
    }

    private static func write(_ items: [String: Count], _ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: key) }
    }
}

/// What costs money can be stopped for a while. Lessons, review and the plan never are.
enum PaidFeatures {
    static let key = "paid.off"
    static var areOff: Bool { UserDefaults.standard.bool(forKey: key) }
    static var message: String {
        LE("توقف المدرّس والميزات الذكية حتى أول الشهر القادم. الدروس والمراجعة والاستماع وخطتك تعمل كالمعتاد.",
           "The tutor and the smart features are paused until the start of next month. Lessons, review, listening and your plan work as usual.")
    }
}
