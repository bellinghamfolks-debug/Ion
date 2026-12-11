#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

/// Live Activity showing the countdown to the next prayer (Lock Screen and Dynamic Island).
public struct PrayerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var prayerKey: String
        public var prayerName: String
        public var targetDate: Date
        public var periodStart: Date
        public var placeName: String

        public init(prayerKey: String, prayerName: String, targetDate: Date, periodStart: Date, placeName: String) {
            self.prayerKey = prayerKey
            self.prayerName = prayerName
            self.targetDate = targetDate
            self.periodStart = periodStart
            self.placeName = placeName
        }
    }

    public var kind: String

    public init(kind: String = "prayer") { self.kind = kind }
}
#endif
