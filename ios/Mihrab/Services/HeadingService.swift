import Foundation
import CoreLocation
import CoreMotion
import Observation
import PrayerKit

/// Compass heading for the Qibla screen, with interference detection.
@MainActor
@Observable
final class HeadingService: NSObject, CLLocationManagerDelegate {
    enum NorthReference: String, CaseIterable, Identifiable { case trueNorth, magnetic; var id: String { rawValue } }

    private let manager = CLLocationManager()
    private let motion = CMMotionManager()

    private(set) var heading: Double?
    /// Estimated error in degrees (negative when invalid).
    private(set) var accuracy: Double = -1
    private(set) var fieldStrength: Double?
    private(set) var isDisturbed = false
    private(set) var isAvailable = CLLocationManager.headingAvailable()
    var reference: NorthReference = .trueNorth

    var needsCalibration: Bool { accuracy < 0 || accuracy > 15 }

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1
    }

    func start() {
        #if DEBUG
        // Screenshot tests show the compass on the simulator, which has no magnetometer.
        if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-uitest.heading"),
           i + 1 < ProcessInfo.processInfo.arguments.count, let value = Double(ProcessInfo.processInfo.arguments[i + 1]) {
            isAvailable = true
            heading = value
            return
        }
        #endif
        guard isAvailable else { return }
        manager.startUpdatingHeading()
        manager.startUpdatingLocation() // needed for true north
        if motion.isMagnetometerAvailable {
            motion.magnetometerUpdateInterval = 0.5
            motion.startMagnetometerUpdates(to: .main) { [weak self] data, _ in
                guard let self, let f = data?.magneticField else { return }
                let strength = (f.x * f.x + f.y * f.y + f.z * f.z).squareRoot()
                self.fieldStrength = strength
                self.isDisturbed = Qibla.isMagneticFieldDisturbed(microTesla: strength)
            }
        }
    }

    func stop() {
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        motion.stopMagnetometerUpdates()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let trueH = newHeading.trueHeading
        let magH = newHeading.magneticHeading
        let acc = newHeading.headingAccuracy
        Task { @MainActor in
            self.accuracy = acc
            self.heading = (self.reference == .trueNorth && trueH >= 0) ? trueH : magH
        }
    }

    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}
