import XCTest
@testable import PrayerKit

final class QiblaTests: XCTestCase {
    func testBearings() {
        XCTAssertEqual(Qibla.bearing(from: Coordinates(latitude: 24.7136, longitude: 46.6753)), 243.8, accuracy: 0.2)
        XCTAssertEqual(Qibla.bearing(from: Coordinates(latitude: 40.7128, longitude: -74.0060)), 58.48, accuracy: 0.2)
        XCTAssertEqual(Qibla.bearing(from: Coordinates(latitude: 51.5072, longitude: -0.1276)), 118.99, accuracy: 0.2)
        XCTAssertEqual(Qibla.bearing(from: Coordinates(latitude: -6.2088, longitude: 106.8456)), 295.15, accuracy: 0.2)
    }

    func testDistances() {
        XCTAssertEqual(Qibla.distanceKm(from: Coordinates(latitude: 24.7136, longitude: 46.6753)), 790.3, accuracy: 2)
        XCTAssertEqual(Qibla.distanceKm(from: Coordinates(latitude: 40.7128, longitude: -74.0060)), 10306.3, accuracy: 10)
        XCTAssertEqual(Qibla.distanceKm(from: Qibla.kaaba), 0, accuracy: 0.001)
    }

    func testTurnAngleWrapsAround() {
        XCTAssertEqual(Qibla.turnAngle(heading: 350, target: 10), 20, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turnAngle(heading: 10, target: 350), -20, accuracy: 1e-9)
        XCTAssertEqual(Qibla.turnAngle(heading: 0, target: 180), 180, accuracy: 1e-9)
    }

    func testGuidance() {
        XCTAssertEqual(Qibla.guidance(heading: 242, target: 243.8), .aligned)
        XCTAssertEqual(Qibla.guidance(heading: 200, target: 243.8), .turnRight(degrees: 44))
        XCTAssertEqual(Qibla.guidance(heading: 280, target: 243.8), .turnLeft(degrees: 36))
    }

    func testTrueHeadingAndInterference() {
        XCTAssertEqual(Qibla.trueHeading(magnetic: 355, declination: 10), 5, accuracy: 1e-9)
        XCTAssertEqual(Qibla.trueHeading(magnetic: 5, declination: -10), 355, accuracy: 1e-9)
        XCTAssertFalse(Qibla.isMagneticFieldDisturbed(microTesla: 45))
        XCTAssertTrue(Qibla.isMagneticFieldDisturbed(microTesla: 120))
        XCTAssertTrue(Qibla.isMagneticFieldDisturbed(microTesla: 5))
    }
}
