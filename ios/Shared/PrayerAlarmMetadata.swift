#if os(iOS) && canImport(AlarmKit)
import Foundation
import AlarmKit

/// What a prayer alarm carries, read by the app (to tell its alarms apart) and by the widget
/// extension (the Lock Screen and Dynamic Island while it is snoozed).
@available(iOS 26.1, *)
struct PrayerAlarmMetadata: AlarmMetadata {
    /// `Prayer.rawValue`.
    var prayer: String
    /// "Time for Fajr", already in the app's language.
    var title: String
    /// The prayer time itself (the alarm may ring before it).
    var prayerTime: Date
}
#endif
