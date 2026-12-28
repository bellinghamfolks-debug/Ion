import Foundation

/// What a traveller may shorten and combine. The distance and the length of stay follow the
/// view of the majority of scholars (about 80 km; a stay of less than four full days); the app
/// says so and leaves the choice to the user.
public enum TravelPrayer {
    public static let distanceKilometers = 80.0
    public static let stayDays = 4

    public static func isJourney(kilometers: Double) -> Bool { kilometers >= distanceKilometers }

    public static func distance(from a: (latitude: Double, longitude: Double),
                                to b: (latitude: Double, longitude: Double)) -> Double {
        let r = 6371.0, rad = Double.pi / 180
        let dLat = (b.latitude - a.latitude) * rad, dLon = (b.longitude - a.longitude) * rad
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(a.latitude * rad) * cos(b.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }

    /// Rak'ahs of the obligatory prayer; four become two, Fajr and Maghrib stay as they are.
    public static func rakahs(_ prayer: Prayer, travelling: Bool) -> Int {
        switch prayer {
        case .fajr: return 2
        case .sunrise: return 0
        case .maghrib: return 3
        case .dhuhr, .asr, .isha: return travelling ? 2 : 4
        }
    }

    public struct Pair: Sendable, Equatable {
        public let first: Prayer
        public let second: Prayer
        /// Both may be prayed from the first's time until the second's time ends.
        public let from: Date
        /// The second's own time begins: before it the two are joined early, after it late.
        public let secondBegins: Date
        public let until: Date
    }

    public static func pairs(today: PrayerTimes) -> [Pair] {
        [Pair(first: .dhuhr, second: .asr, from: today.dhuhr, secondBegins: today.asr, until: today.maghrib),
         Pair(first: .maghrib, second: .isha, from: today.maghrib, secondBegins: today.isha, until: today.midnight)]
    }
}
