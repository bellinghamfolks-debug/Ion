import Foundation

/// Great-circle Qibla direction and distance to the Kaaba.
public enum Qibla {
    /// Coordinates of the Kaaba.
    public static let kaaba = Coordinates(latitude: 21.422487, longitude: 39.826206)

    /// Mean Earth radius in kilometres (IUGG).
    static let earthRadiusKm = 6371.0088

    /// Initial bearing from `from` to the Kaaba, in degrees clockwise from true north (0..<360).
    public static func bearing(from: Coordinates) -> Double {
        let phi1 = from.latitude * .pi / 180
        let phi2 = kaaba.latitude * .pi / 180
        let dLambda = (kaaba.longitude - from.longitude) * .pi / 180
        let y = sin(dLambda)
        let x = cos(phi1) * tan(phi2) - sin(phi1) * cos(dLambda)
        let deg = atan2(y, x) * 180 / .pi
        return (deg + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Distance along the Earth's surface to the Kaaba in kilometres (haversine).
    public static func distanceKm(from: Coordinates) -> Double {
        let phi1 = from.latitude * .pi / 180
        let phi2 = kaaba.latitude * .pi / 180
        let dPhi = phi2 - phi1
        let dLambda = (kaaba.longitude - from.longitude) * .pi / 180
        let a = sin(dPhi / 2) * sin(dPhi / 2) + cos(phi1) * cos(phi2) * sin(dLambda / 2) * sin(dLambda / 2)
        return 2 * earthRadiusKm * atan2(sqrt(a), sqrt(1 - a))
    }

    /// Signed smallest rotation from `heading` to `target`, in degrees (-180...180).
    /// Positive means turn clockwise (to the right).
    public static func turnAngle(heading: Double, target: Double) -> Double {
        var d = (target - heading).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    /// Plain-language guidance used for spoken and haptic Qibla guidance.
    public enum Guidance: Equatable, Sendable {
        case aligned
        case turnRight(degrees: Int)
        case turnLeft(degrees: Int)
    }

    /// Guidance with a tolerance (degrees) within which the user counts as facing the Qibla.
    public static func guidance(heading: Double, target: Double, tolerance: Double = 3) -> Guidance {
        let d = turnAngle(heading: heading, target: target)
        if abs(d) <= tolerance { return .aligned }
        return d > 0 ? .turnRight(degrees: Int(d.rounded())) : .turnLeft(degrees: Int((-d).rounded()))
    }

    /// Converts a magnetic heading to a true heading given the magnetic declination
    /// (east positive). Core Location already provides `trueHeading` when location is
    /// available; this is the fallback used when only a magnetic heading is known.
    public static func trueHeading(magnetic: Double, declination: Double) -> Double {
        ((magnetic + declination).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Whether a measured magnetic field strength (micro-tesla) looks disturbed.
    /// The Earth's field is about 25–65 µT at the surface; values far outside suggest
    /// interference from nearby metal, magnets or electronics.
    public static func isMagneticFieldDisturbed(microTesla: Double) -> Bool {
        microTesla < 20 || microTesla > 75
    }
}
