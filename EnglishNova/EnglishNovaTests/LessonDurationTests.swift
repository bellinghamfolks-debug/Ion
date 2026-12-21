import XCTest
@testable import EnglishNova

final class LessonDurationTests: XCTestCase {
    private let key = "lessonDuration.paceRatios"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: key)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: key)
        super.tearDown()
    }

    func testCurriculumLessonsGetRealisticMinutes() throws {
        let lesson = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first?.units.first?.lessons.first)
        let minutes = LessonDuration.minutes(for: lesson)
        XCTAssertGreaterThanOrEqual(minutes, 5)
        XCTAssertLessThanOrEqual(minutes, 14)
    }

    func testEstimateAdaptsToTheLearnersPace() throws {
        let lesson = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first?.units.first?.lessons.first)
        let base = LessonDuration.baseSeconds(for: lesson)
        XCTAssertFalse(LessonDuration.isPersonal)
        // A fast learner finishes in about half the typical time, twice.
        LessonDuration.record(lesson: lesson, seconds: base * 0.5)
        LessonDuration.record(lesson: lesson, seconds: base * 0.5)
        XCTAssertTrue(LessonDuration.isPersonal)
        XCTAssertEqual(LessonDuration.paceFactor, 0.5, accuracy: 0.01)
        XCTAssertEqual(LessonDuration.minutes(for: lesson), max(2, Int((base * 0.5 / 60).rounded())))
    }

    func testAbandonedOrForgottenLessonsAreIgnored() throws {
        let lesson = try XCTUnwrap(BundledContentLoader().loadCatalog().levels.first?.units.first?.lessons.first)
        LessonDuration.record(lesson: lesson, seconds: 10)
        LessonDuration.record(lesson: lesson, seconds: 5 * 3600)
        XCTAssertFalse(LessonDuration.isPersonal)
    }
}
