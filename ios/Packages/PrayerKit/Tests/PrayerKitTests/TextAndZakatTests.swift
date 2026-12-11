import XCTest
@testable import PrayerKit

final class ArabicNormalizerTests: XCTestCase {
    func testDaggerAlefReadsAsAlefExceptOverYaOrWaw() {
        XCTAssertEqual(ArabicNormalizer.normalize("ٱلْعَٰلَمِينَ"), "العالمين")
        XCTAssertEqual(ArabicNormalizer.normalize("مُوسَىٰ"), "موسي")
        XCTAssertEqual(ArabicNormalizer.normalize("ٱلصَّلَوٰةَ"), "الصلوه")
    }

    func testRemovesDiacriticsAndUnifiesLetters() {
        XCTAssertEqual(ArabicNormalizer.normalize("بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"), "بسم الله الرحمن الرحيم")
        XCTAssertEqual(ArabicNormalizer.normalize("إِنَّ"), "ان")
        XCTAssertEqual(ArabicNormalizer.normalize("مُوسَىٰ"), "موسي")
        XCTAssertEqual(ArabicNormalizer.normalize("رَحْمَةٌ"), "رحمه")
        XCTAssertEqual(ArabicNormalizer.normalize("الـــرحمن"), "الرحمن")
    }

    func testCollapsesWhitespace() {
        XCTAssertEqual(ArabicNormalizer.normalize("  الحمد   لله \n"), "الحمد لله")
    }

    func testDigits() {
        XCTAssertEqual(ArabicNormalizer.arabicIndicDigits("2:255"), "٢:٢٥٥")
    }
}

final class ZakatTests: XCTestCase {
    func testBelowNisab() {
        var input = ZakatInput()
        input.cash = 1000
        input.silverPricePerGram = 3
        let r = ZakatCalculator.calculate(input)
        XCTAssertEqual(r.nisabValue, 1785)
        XCTAssertFalse(r.reachesNisab)
        XCTAssertEqual(r.zakatDue, 0)
    }

    func testAboveNisabPaysTwoAndAHalfPercent() {
        var input = ZakatInput()
        input.cash = 10_000
        input.bankBalances = 30_000
        input.goldGrams = 10
        input.goldPricePerGram = 300
        input.debtsDueNow = 3_000
        input.nisabBasis = .gold
        let r = ZakatCalculator.calculate(input)
        XCTAssertEqual(r.totalZakatable, 40_000)
        XCTAssertEqual(r.nisabValue, 25_500)
        XCTAssertTrue(r.reachesNisab)
        XCTAssertEqual(r.zakatDue, 1_000)
    }

    func testNoZakatBeforeHawl() {
        var input = ZakatInput()
        input.cash = 100_000
        input.silverPricePerGram = 3
        input.hawlCompleted = false
        let r = ZakatCalculator.calculate(input)
        XCTAssertTrue(r.reachesNisab)
        XCTAssertEqual(r.zakatDue, 0)
    }

    func testMissingPricesNeverReachNisab() {
        var input = ZakatInput()
        input.cash = 100_000
        XCTAssertFalse(ZakatCalculator.calculate(input).reachesNisab)
    }

    func testDebtsCannotGoNegative() {
        var input = ZakatInput()
        input.cash = 100
        input.debtsDueNow = 1_000
        XCTAssertEqual(ZakatCalculator.calculate(input).totalZakatable, 0)
    }

    func testZakatAlFitr() {
        XCTAssertEqual(ZakatAlFitr.totalKilograms(people: 4), 12)
        XCTAssertEqual(ZakatAlFitr.totalKilograms(people: -1), 0)
    }
}
