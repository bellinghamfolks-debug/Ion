import Foundation
import PrayerKit
import SwiftData
import WatchConnectivity

/// Sends the shared settings to the Apple Watch app, which calculates times on the watch itself.
final class WatchSync: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = WatchSync()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ settings: SharedSettings) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled,
              let data = try? JSONEncoder().encode(settings) else { return }
        try? WCSession.default.updateApplicationContext(["settings": data])
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { send(SharedStore.shared.settings) }
    }
    /// Counts made on the watch join the phone's totals (one store, one history).
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        // A prayer logged on the wrist.
        if let raw = userInfo["prayed"] as? String, let prayer = Prayer(rawValue: raw), let at = userInfo["at"] as? TimeInterval {
            Task { @MainActor in
                guard let zone = SharedStore.shared.settings.location?.timeZone else { return }
                PrayerTracker(context: WorshipSchema.shared.mainContext, zone: zone).set(prayer, on: Date(timeIntervalSince1970: at), status: .onTime)
            }
            return
        }
        guard let id = userInfo["tasbeeh"] as? String, let delta = userInfo["delta"] as? Int else { return }
        TasbeehStore.shared.add(delta, to: id)
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
