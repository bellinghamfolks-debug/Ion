import Foundation

/// The adhkar of the misbaha, with their recommended counts and sources.
/// The Arabic is fixed text; the counts and references follow the cited hadith.
public struct DhikrPreset: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let arabic: String
    public let target: Int
    /// Localisation key of the meaning (English) / short title.
    public let titleKey: String
    public let source: String?

    public init(id: String, arabic: String, target: Int, titleKey: String, source: String?) {
        self.id = id; self.arabic = arabic; self.target = target; self.titleKey = titleKey; self.source = source
    }

    /// Stable id used for daily logs (kept compatible with earlier versions, which logged by phrase).
    public var logID: String { "tasbeeh:\(arabic)" }

    public static let all: [DhikrPreset] = [
        .init(id: "subhan", arabic: "سُبْحَانَ ٱللَّهِ", target: 33, titleKey: "dhikr.subhan", source: nil),
        .init(id: "hamd", arabic: "ٱلْحَمْدُ لِلَّهِ", target: 33, titleKey: "dhikr.hamd", source: nil),
        .init(id: "takbir", arabic: "ٱللَّهُ أَكْبَرُ", target: 33, titleKey: "dhikr.takbir", source: nil),
        .init(id: "tahlil", arabic: "لَا إِلَٰهَ إِلَّا ٱللَّهُ", target: 100, titleKey: "dhikr.tahlil", source: nil),
        .init(id: "istighfar", arabic: "أَسْتَغْفِرُ ٱللَّهَ", target: 100, titleKey: "dhikr.istighfar", source: nil),
        .init(id: "istighfarTawbah", arabic: "أَسْتَغْفِرُ ٱللَّهَ وَأَتُوبُ إِلَيْهِ", target: 100, titleKey: "dhikr.istighfarTawbah",
              source: "البخاري ٦٣٠٧ · مسلم ٢٧٠٢"),
        .init(id: "subhanBihamdihi", arabic: "سُبْحَانَ ٱللَّهِ وَبِحَمْدِهِ", target: 100, titleKey: "dhikr.subhanBihamdihi",
              source: "البخاري ٦٤٠٥ · مسلم ٢٦٩١"),
        .init(id: "subhanAzim", arabic: "سُبْحَانَ ٱللَّهِ وَبِحَمْدِهِ، سُبْحَانَ ٱللَّهِ ٱلْعَظِيمِ", target: 100, titleKey: "dhikr.subhanAzim",
              source: "البخاري ٦٤٠٦ · مسلم ٢٦٩٤"),
        .init(id: "tahlilFull", arabic: "لَا إِلَٰهَ إِلَّا ٱللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ ٱلْمُلْكُ وَلَهُ ٱلْحَمْدُ، وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ",
              target: 100, titleKey: "dhikr.tahlilFull", source: "البخاري ٣٢٩٣ · مسلم ٢٦٩١"),
        .init(id: "hawqala", arabic: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِٱللَّهِ", target: 100, titleKey: "dhikr.hawqala",
              source: "البخاري ٦٣٨٤ · مسلم ٢٧٠٤"),
        .init(id: "salawat", arabic: "ٱللَّهُمَّ صَلِّ وَسَلِّمْ عَلَىٰ نَبِيِّنَا مُحَمَّدٍ", target: 100, titleKey: "dhikr.salawat",
              source: "الأحزاب ٥٦"),
    ]

    public static func preset(_ id: String) -> DhikrPreset? { all.first { $0.id == id } }
}

/// A fixed order of adhkar, each with its count, that the misbaha walks through.
public struct DhikrSequence: Identifiable, Hashable, Sendable {
    public struct Step: Hashable, Sendable { public let presetID: String; public let count: Int }
    public let id: String
    public let titleKey: String
    public let source: String
    public let steps: [Step]

    public static let all: [DhikrSequence] = [
        // Sahih Muslim 597: 33 each, completed to a hundred with the full tahlil.
        DhikrSequence(id: "afterPrayer", titleKey: "dhikr.seq.afterPrayer", source: "مسلم ٥٩٧", steps: [
            Step(presetID: "subhan", count: 33), Step(presetID: "hamd", count: 33),
            Step(presetID: "takbir", count: 33), Step(presetID: "tahlilFull", count: 1),
        ]),
        // Sahih al-Bukhari 6318 and Muslim 2727: before sleep, with 34 takbirs.
        DhikrSequence(id: "beforeSleep", titleKey: "dhikr.seq.beforeSleep", source: "البخاري ٦٣١٨ · مسلم ٢٧٢٧", steps: [
            Step(presetID: "subhan", count: 33), Step(presetID: "hamd", count: 33), Step(presetID: "takbir", count: 34),
        ]),
    ]
}

/// The misbaha's counts, kept in the App Group so the interactive widget counts into the same place.
public final class TasbeehStore: @unchecked Sendable {
    public static let shared = TasbeehStore()

    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard
    }

    private enum K {
        static let counts = "tasbeeh.v2.counts" // l10n-ignore        // [id: count in the current round]
        static let daily = "tasbeeh.v2.daily" // l10n-ignore          // [dayKey: [id: count]]
        static let lifetime = "tasbeeh.v2.lifetime" // l10n-ignore    // Int
        static let selected = "tasbeeh.v2.selected" // l10n-ignore    // String
        static let custom = "tasbeeh.v2.custom" // l10n-ignore        // [DhikrPreset] (JSON)
    }

    public static func dayKey(_ date: Date = Date(), zone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public var selectedID: String {
        get { defaults.string(forKey: K.selected) ?? "subhan" }
        set { defaults.set(newValue, forKey: K.selected) }
    }

    public func count(_ id: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return (defaults.dictionary(forKey: K.counts) as? [String: Int])?[id] ?? 0
    }

    public func setCount(_ value: Int, for id: String) {
        lock.lock(); defer { lock.unlock() }
        var all = (defaults.dictionary(forKey: K.counts) as? [String: Int]) ?? [:]
        all[id] = max(0, value)
        defaults.set(all, forKey: K.counts)
    }

    /// Adds `delta` (±1) to the round and to today's and the lifetime totals.
    /// `dailyID` is the dhikr the day's total belongs to when the round has its own key (sequences).
    @discardableResult
    public func add(_ delta: Int, to id: String, dailyID: String? = nil, now: Date = Date()) -> Int {
        lock.lock(); defer { lock.unlock() }
        var all = (defaults.dictionary(forKey: K.counts) as? [String: Int]) ?? [:]
        let current = max(0, (all[id] ?? 0) + delta)
        let applied = current - (all[id] ?? 0)
        all[id] = current
        defaults.set(all, forKey: K.counts)

        let day = Self.dayKey(now)
        var daily = (defaults.dictionary(forKey: K.daily) as? [String: [String: Int]]) ?? [:]
        var today = daily[day] ?? [:]
        let dayID = dailyID ?? id
        today[dayID] = max(0, (today[dayID] ?? 0) + applied)
        daily[day] = today
        // Keep the last 120 days.
        if daily.count > 120 {
            for key in daily.keys.sorted().dropLast(120) { daily.removeValue(forKey: key) }
        }
        defaults.set(daily, forKey: K.daily)
        defaults.set(max(0, defaults.integer(forKey: K.lifetime) + applied), forKey: K.lifetime)
        return current
    }

    public func today(_ id: String? = nil, now: Date = Date()) -> Int {
        let daily = (defaults.dictionary(forKey: K.daily) as? [String: [String: Int]]) ?? [:]
        let day = daily[Self.dayKey(now)] ?? [:]
        if let id { return day[id] ?? 0 }
        return day.values.reduce(0, +)
    }

    public var lifetime: Int { defaults.integer(forKey: K.lifetime) }

    public struct Day: Identifiable, Sendable { public let day: Date; public let count: Int; public var id: Date { day } }

    /// Totals for the last `days` days, oldest first.
    public func history(days: Int, now: Date = Date()) -> [Day] {
        let daily = (defaults.dictionary(forKey: K.daily) as? [String: [String: Int]]) ?? [:]
        return (0..<days).reversed().map { back in
            let d = Calendar.current.date(byAdding: .day, value: -back, to: now) ?? now
            return Day(day: d, count: daily[Self.dayKey(d)]?.values.reduce(0, +) ?? 0)
        }
    }

    /// Consecutive days with at least one count, ending today (or yesterday if today is still empty).
    public func streak(now: Date = Date()) -> Int {
        let daily = (defaults.dictionary(forKey: K.daily) as? [String: [String: Int]]) ?? [:]
        var n = 0
        var d = now
        if (daily[Self.dayKey(d)]?.values.reduce(0, +) ?? 0) == 0 { d = Calendar.current.date(byAdding: .day, value: -1, to: d) ?? d }
        while (daily[Self.dayKey(d)]?.values.reduce(0, +) ?? 0) > 0 {
            n += 1
            d = Calendar.current.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }

    public var customPresets: [DhikrPreset] {
        get {
            guard let data = defaults.data(forKey: K.custom) else { return [] }
            return (try? JSONDecoder().decode([DhikrPreset].self, from: data)) ?? []
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: K.custom) }
    }

    public var allPresets: [DhikrPreset] { DhikrPreset.all + customPresets }

    public func preset(_ id: String) -> DhikrPreset? { allPresets.first { $0.id == id } }
}
