import Foundation
import CoreLocation
import Observation
import PrayerKit

/// Finds the user's place on device. Coordinates never leave the phone.
@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    private(set) var isLocating = false
    private(set) var lastError: String?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorization = manager.authorizationStatus
    }

    var isAuthorized: Bool { authorization == .authorizedWhenInUse || authorization == .authorizedAlways }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    /// One-shot location fix turned into a saved place with name and time zone.
    func currentPlace() async -> SavedLocation? {
        guard isAuthorized else { return nil }
        isLocating = true
        defer { isLocating = false }
        let location: CLLocation? = await withCheckedContinuation { cont in
            self.continuation?.resume(returning: nil)
            self.continuation = cont
            self.manager.requestLocation()
        }
        guard let location else { return nil }
        return await place(for: location, automatic: true)
    }

    /// Set while the saved automatic place was named without a connection; the name and country
    /// are looked up again once online.
    static let offlineNameKey = "location.namedOffline" // l10n-ignore (UserDefaults key)

    func place(for location: CLLocation, automatic: Bool) async -> SavedLocation {
        let placemark = try? await geocoder.reverseGeocodeLocation(location).first
        // Offline the system cannot name the place: the nearest bundled city (within 150 km)
        // gives its name and, above all, the country, which picks the calculation method.
        let near = placemark == nil ? CityEntry.nearest(to: location) : nil
        let name = placemark?.locality ?? placemark?.administrativeArea ?? placemark?.name
            ?? near.map { L10n.isArabic ? $0.nameAr : $0.nameEn }
            ?? String(format: "%.3f, %.3f", location.coordinate.latitude, location.coordinate.longitude)
        let zone = placemark?.timeZone?.identifier ?? TimeZone.current.identifier
        if automatic { UserDefaults.standard.set(placemark == nil, forKey: Self.offlineNameKey) }
        return SavedLocation(name: name,
                             coordinates: Coordinates(latitude: location.coordinate.latitude,
                                                      longitude: location.coordinate.longitude,
                                                      elevation: max(0, location.altitude)),
                             timeZoneID: zone, countryCode: placemark?.isoCountryCode ?? near?.country, isAutomatic: automatic)
    }

    /// Online search for a city by name (used when the user picks a place manually).
    func search(_ text: String) async -> [SavedLocation] {
        guard text.count >= 2, let marks = try? await geocoder.geocodeAddressString(text) else { return [] }
        return marks.compactMap { m in
            guard let loc = m.location else { return nil }
            return SavedLocation(name: [m.locality, m.administrativeArea, m.country].compactMap { $0 }.joined(separator: "، "),
                                 coordinates: Coordinates(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude),
                                 timeZoneID: m.timeZone?.identifier ?? TimeZone.current.identifier,
                                 countryCode: m.isoCountryCode, isAutomatic: false)
        }
    }

    /// Travel mode: true when the user moved far enough that times or time zone differ.
    static func hasMovedSignificantly(from old: SavedLocation?, to new: SavedLocation) -> Bool {
        guard let old else { return true }
        let a = CLLocation(latitude: old.coordinates.latitude, longitude: old.coordinates.longitude)
        let b = CLLocation(latitude: new.coordinates.latitude, longitude: new.coordinates.longitude)
        return a.distance(from: b) > 15_000 || old.timeZoneID != new.timeZoneID
    }

    // MARK: Delegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorization = status }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let loc = locations.last
        Task { @MainActor in
            self.continuation?.resume(returning: loc)
            self.continuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastError = error.localizedDescription
            self.continuation?.resume(returning: nil)
            self.continuation = nil
        }
    }
}

/// Offline list of major cities for manual selection without a connection.
struct CityEntry: Codable, Identifiable, Hashable {
    var id: String { "\(nameEn)-\(lat)" }
    let nameAr: String
    let nameEn: String
    let country: String
    let lat: Double
    let lon: Double
    let tz: String

    enum CodingKeys: String, CodingKey { case nameAr = "ar", nameEn = "en", country, lat, lon, tz }

    var savedLocation: SavedLocation {
        SavedLocation(name: L10n.isArabic ? nameAr : nameEn,
                      coordinates: Coordinates(latitude: lat, longitude: lon),
                      timeZoneID: tz, countryCode: country, isAutomatic: false)
    }

    /// The closest bundled city within `km`, or nil.
    static func nearest(to location: CLLocation, within km: Double = 150) -> CityEntry? {
        all.map { ($0, location.distance(from: CLLocation(latitude: $0.lat, longitude: $0.lon))) }
            .filter { $0.1 <= km * 1000 }
            .min { $0.1 < $1.1 }?.0
    }

    static let all: [CityEntry] = {
        guard let url = Bundle.main.url(forResource: "cities", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([CityEntry].self, from: data)) ?? []
    }()
}
