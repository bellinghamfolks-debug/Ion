import XCTest
@testable import PrayerKit

final class KhatmaPlannerTests: XCTestCase {
    func testMissedPagesAreSpreadOverTheDaysLeft() {
        // 604 pages in 30 days: 21 on the first day.
        let first = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 30, dayIndex: 0, pageAtDayStart: 1, currentPage: 1)
        XCTAssertEqual(first.pagesToday, 21)
        XCTAssertEqual(first.leftToday, 21)
        XCTAssertEqual(first.behind, 0)
        // Ten days in with only 100 pages read: 504 over 20 days, not the missed 100 at once.
        let late = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 30, dayIndex: 10, pageAtDayStart: 101, currentPage: 101)
        XCTAssertEqual(late.daysLeft, 20)
        XCTAssertEqual(late.pagesToday, 26)
        XCTAssertEqual(late.behind, 102)
        XCTAssertFalse(late.isOverdue)
    }

    func testReadingDuringTheDayCountsDownTodayWithoutMovingTheTarget() {
        let p = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 30, dayIndex: 0, pageAtDayStart: 1, currentPage: 11)
        XCTAssertEqual(p.pagesToday, 21)
        XCTAssertEqual(p.lastPageToday, 21)
        XCTAssertEqual(p.leftToday, 11)
        let ahead = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 30, dayIndex: 0, pageAtDayStart: 1, currentPage: 101)
        XCTAssertEqual(ahead.leftToday, 0)
        XCTAssertEqual(ahead.pagesPerDayAfterToday, 18)
    }

    func testFollowingThePlanFinishesOnTheLastDay() {
        for days in [3, 7, 29, 30, 60] {
            var page = 1
            for d in 0..<days {
                page += KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: days, dayIndex: d, pageAtDayStart: page, currentPage: page).pagesToday
            }
            XCTAssertEqual(page, 605, "\(days) days")
        }
    }

    func testOverdueAndComplete() {
        let over = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 10, dayIndex: 12, pageAtDayStart: 500, currentPage: 500)
        XCTAssertTrue(over.isOverdue)
        XCTAssertEqual(over.daysLeft, 1)
        XCTAssertEqual(over.pagesToday, 105)
        let done = KhatmaPlanner.pace(startPage: 1, totalPages: 604, targetDays: 10, dayIndex: 12, pageAtDayStart: 600, currentPage: 605)
        XCTAssertTrue(done.isComplete)
        XCTAssertFalse(done.isOverdue)
        XCTAssertEqual(done.leftToday, 0)
    }

    func testSplit() {
        XCTAssertEqual(KhatmaPlanner.split(21, over: 5), [5, 4, 4, 4, 4])
        XCTAssertEqual(KhatmaPlanner.split(2, over: 5), [1, 1])
        XCTAssertEqual(KhatmaPlanner.split(0, over: 5), [])
    }
}

final class RecitationMatcherTests: XCTestCase {
    private let ikhlas = "قُلْ هُوَ اللَّهُ أَحَدٌ اللَّهُ الصَّمَدُ لَمْ يَلِدْ وَلَمْ يُولَدْ وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ"
    private func check(_ expected: String, _ heard: String) -> RecitationResult {
        RecitationMatcher.match(expected: expected.split(separator: " ").map(String.init), heard: heard.split(separator: " ").map(String.init))
    }

    func testPerfectRecitation() {
        let r = check(ikhlas, "قل هو الله احد الله الصمد لم يلد ولم يولد ولم يكن له كفوا احد")
        XCTAssertTrue(r.isFinished)
        XCTAssertEqual(r.accuracy, 1)
        XCTAssertEqual(r.extra, [])
    }

    func testMissingAndDifferentWords() {
        let r = check(ikhlas, "قل هو الله احد الله الصمد لم يولد ولم يكن له كفوا احد")
        XCTAssertEqual(r.reviewIndices.count, 2) // "يلد ولم" left out
        XCTAssertTrue(r.isFinished)
        let w = check("إِنَّا أَعْطَيْنَاكَ الْكَوْثَرَ فَصَلِّ لِرَبِّكَ وَانْحَرْ", "انا اعطيناك الكتاب فصل لربك وانحر")
        XCTAssertEqual(w.words[2], .different(heard: "الكتاب"))
        XCTAssertEqual(w.correct, 5)
    }

    func testWordsNotReachedAreNotMistakes() {
        let r = check(ikhlas, "قل هو الله احد")
        XCTAssertEqual(r.reached, 4)
        XCTAssertEqual(r.accuracy, 1)
        XCTAssertFalse(r.isFinished)
        XCTAssertEqual(r.reviewIndices, [])
        XCTAssertEqual(check(ikhlas, "").reached, 0)
    }

    func testRepeatingAWordIsExtraNotAMistake() {
        let r = check(ikhlas, "قل هو قل هو الله احد الله الصمد")
        XCTAssertEqual(r.reviewIndices, [])
        XCTAssertEqual(r.extra.count, 2)
        XCTAssertEqual(r.reached, 6)
    }

    func testOpeningLettersAndJoinedWords() {
        let r = check("الم ذَٰلِكَ الْكِتَابُ لَا رَيْبَ فِيهِ هُدًى لِّلْمُتَّقِينَ", "الف لام ميم ذلك الكتاب لا ريب فيه هدى للمتقين")
        XCTAssertEqual(r.accuracy, 1)
        XCTAssertTrue(r.isFinished)
        XCTAssertEqual(check("يَا أَيُّهَا النَّاسُ", "يايها الناس").accuracy, 1)
        XCTAssertEqual(check("كهيعص ذِكْرُ رَحْمَتِ رَبِّكَ", "كاف ها يا عين صاد ذكر رحمت ربك").accuracy, 1)
    }

    func testShortWordsMustBeEqual() {
        XCTAssertFalse(RecitationMatcher.same("قل", "قال"))
        XCTAssertFalse(RecitationMatcher.same("من", "عن"))
        XCTAssertTrue(RecitationMatcher.same("العلمين", "العالمين"))
    }

    func testAPageIsFast() {
        let words = Array(repeating: ikhlas.split(separator: " ").map(String.init), count: 14).flatMap { $0 }
        let start = Date()
        _ = RecitationMatcher.match(expected: words, heard: words)
        // A debug build on a slow test machine; an iPhone's release build is far below this.
        XCTAssertLessThan(Date().timeIntervalSince(start), 12)
    }
}

final class HifzSchedulerTests: XCTestCase {
    func testGapsGrowThenCloseOnALapse() {
        var s = HifzSchedule()
        var gaps: [Int] = []
        for _ in 0..<6 { s = s.reviewed(.good); gaps.append(s.intervalDays) }
        XCTAssertEqual(Array(gaps.prefix(3)), [1, 3, 7])
        XCTAssertEqual(gaps, gaps.sorted())
        XCTAssertLessThanOrEqual(gaps.last!, HifzSchedule.maximumInterval)
        let lapsed = s.reviewed(.forgot)
        XCTAssertEqual(lapsed.intervalDays, 0)
        XCTAssertEqual(lapsed.lapses, 1)
        XCTAssertLessThan(lapsed.ease, s.ease)
        XCTAssertEqual(HifzSchedule().reviewed(.forgot).lapses, 0)
        XCTAssertEqual(lapsed.reviewed(.good).intervalDays, 1)
    }

    func testGradeFromAccuracy() {
        XCTAssertEqual(HifzGrade(accuracy: 1), .good)
        XCTAssertEqual(HifzGrade(accuracy: 0.95), .hard)
        XCTAssertEqual(HifzGrade(accuracy: 0.5), .forgot)
    }
}

final class AyahFinderTests: XCTestCase {
    private let texts = [
        "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ", "الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ", "الرَّحْمَٰنِ الرَّحِيمِ", "مَالِكِ يَوْمِ الدِّينِ",
        "إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ", "اهْدِنَا الصِّرَاطَ الْمُسْتَقِيمَ",
        "صِرَاطَ الَّذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ الْمَغْضُوبِ عَلَيْهِمْ وَلَا الضَّالِّينَ",
        "قُلْ هُوَ اللَّهُ أَحَدٌ", "اللَّهُ الصَّمَدُ", "لَمْ يَلِدْ وَلَمْ يُولَدْ", "وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ",
        "قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ", "مِن شَرِّ مَا خَلَقَ", "وَمِن شَرِّ غَاسِقٍ إِذَا وَقَبَ",
    ]

    func testAPageInTheMushafsSpellingWithMistakes() {
        let finder = AyahFinder(texts: texts)
        // Mushaf spelling (dagger alefs dropped) and two wrong letters.
        let m = finder.find("الحمد لله رب العلمين الرحمن الرحيم ملك يوم الدين اياك نعبد واياك نستعين اهدنا الصرط المستفيم")
        XCTAssertEqual(m?.range, 1...5)
        XCTAssertGreaterThan(m?.confidence ?? 0, 0.6)
    }

    func testPartOfOneAyah() {
        XCTAssertEqual(AyahFinder(texts: texts).find("انعمت عليهم غير المغضوب")?.range, 6...6)
    }

    func testUnrelatedTextFindsNothing() {
        XCTAssertNil(AyahFinder(texts: texts).find("هذه فاتورة الكهرباء لشهر ديسمبر"))
        XCTAssertNil(AyahFinder(texts: texts).find("قل"))
    }
}

final class RitualAndTravelTests: XCTestCase {
    func testSevenRoundsWithDoubleTapGuard() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var c = RitualCounter(kind: .sai, startedAt: t0)
        XCTAssertTrue(c.isTowardMarwa)
        XCTAssertTrue(c.countLap(at: t0.addingTimeInterval(60)))
        XCTAssertFalse(c.countLap(at: t0.addingTimeInterval(62)))
        XCTAssertFalse(c.isTowardMarwa)
        for i in 2...7 { XCTAssertTrue(c.countLap(at: t0.addingTimeInterval(Double(i) * 60))) }
        XCTAssertTrue(c.isFinished)
        XCTAssertFalse(c.countLap(at: t0.addingTimeInterval(900)))
        c.undo()
        XCTAssertEqual(c.completed, 6)
        XCTAssertTrue(c.isTowardMarwa) // the seventh pass ends at Marwa
    }

    func testTravel() {
        let riyadh = (latitude: 24.7136, longitude: 46.6753), makkah = (latitude: 21.4225, longitude: 39.8262)
        XCTAssertEqual(TravelPrayer.distance(from: riyadh, to: makkah), 790, accuracy: 10)
        XCTAssertTrue(TravelPrayer.isJourney(kilometers: 80))
        XCTAssertFalse(TravelPrayer.isJourney(kilometers: 79))
        XCTAssertEqual(Prayer.allCases.map { TravelPrayer.rakahs($0, travelling: true) }, [2, 0, 2, 2, 3, 2])
        XCTAssertEqual(Prayer.allCases.map { TravelPrayer.rakahs($0, travelling: false) }, [2, 0, 4, 4, 3, 4])
    }
}

final class VoiceTests: XCTestCase {
    private let parser = VoiceCommandParser(surahNames: [2: ["البقرة", "Al-Baqarah"], 18: ["الكهف", "Al-Kahf"], 50: ["ق", "Qaf"], 67: ["الملك", "Al-Mulk"],
                                                        36: ["يس", "Ya-Sin"], 103: ["العصر", "Al-'Asr"], 89: ["الفجر"]])

    func testArabicCommands() {
        XCTAssertEqual(parser.parse("متى العصر؟"), .timeOf(.asr))
        XCTAssertEqual(parser.parse("سجّل أني صليت الظهر"), .logPrayer(.dhuhr))
        XCTAssertEqual(parser.parse("صليت"), .logPrayer(nil))
        XCTAssertEqual(parser.parse("كم باقي على الصلاة"), .nextPrayer)
        XCTAssertEqual(parser.parse("كم باقي"), .nextPrayer)
        XCTAssertEqual(parser.parse("افتح سورة الكهف"), .openSurah(18))
        XCTAssertEqual(parser.parse("شغّل سورة الملك"), .playSurah(67))
        XCTAssertEqual(parser.parse("سورة العصر"), .openSurah(103))
        XCTAssertEqual(parser.parse("سورة ق"), .openSurah(50))
        XCTAssertEqual(parser.parse("افتح سورة ٣٦"), .openSurah(36))
        XCTAssertEqual(parser.parse("وين القبلة"), .openQibla)
        XCTAssertEqual(parser.parse("افتح المسبحة"), .openMisbaha)
        XCTAssertEqual(parser.parse("أذكار المساء"), .openAdhkar("evening"))
        XCTAssertEqual(parser.parse("أذكار النوم"), .openAdhkar("sleep"))
        XCTAssertEqual(parser.parse("ملخص يومي"), .daySummary)
        XCTAssertEqual(parser.parse("كم التاريخ الهجري"), .hijriDate)
        XCTAssertEqual(parser.parse("وين وقفت"), .continueReading)
        XCTAssertEqual(parser.parse("أوقف التلاوة"), .stopAudio)
        XCTAssertNil(parser.parse("كيف حالك"))
    }

    func testOtherLanguages() {
        XCTAssertEqual(parser.parse("When is Maghrib?"), .timeOf(.maghrib))
        XCTAssertEqual(parser.parse("I prayed Fajr"), .logPrayer(.fajr))
        XCTAssertEqual(parser.parse("Play Surah Al-Kahf"), .playSurah(18))
        XCTAssertEqual(parser.parse("next prayer"), .nextPrayer)
        XCTAssertEqual(parser.parse("İkindi ne zaman"), .timeOf(.asr))
        XCTAssertEqual(parser.parse("öğle namazını kıldım"), .logPrayer(.dhuhr))
        XCTAssertEqual(parser.parse("kapan ashar"), .timeOf(.asr))
        XCTAssertEqual(parser.parse("arah kiblat"), .openQibla)
        XCTAssertEqual(parser.parse("عصر کب ہے"), .timeOf(.asr))
        XCTAssertEqual(parser.parse("نماز بعدی"), .nextPrayer)
        XCTAssertEqual(parser.parse("আসর কখন"), .timeOf(.asr))
        XCTAssertEqual(parser.parse("Akşam zikri aç"), .openAdhkar("evening"))
        XCTAssertEqual(parser.parse("সন্ধ্যার জিকির খোলো"), .openAdhkar("evening"))
        XCTAssertEqual(parser.parse("সূরা ১৮ শোনাও"), .playSurah(18))
        XCTAssertEqual(parser.parse("ظہر پڑھ لی"), .logPrayer(.dhuhr))
        XCTAssertEqual(parser.parse("قبلہ کہاں ہے؟"), .openQibla)
        XCTAssertEqual(parser.parse("Günün özeti"), .daySummary)
        XCTAssertEqual(parser.parse("كم باقي على العشاء"), .timeOf(.isha))
    }

    func testDhikrIsCountedOnceEachAndNeverBackwards() {
        var c = DhikrVoiceCounter(phrase: "سُبْحَانَ اللَّهِ")
        XCTAssertEqual(c.update(transcript: "سبحان"), 0)
        XCTAssertEqual(c.update(transcript: "سبحان الله"), 1)
        XCTAssertEqual(c.update(transcript: "سبحان الله سبحان الله سبحان"), 1)
        XCTAssertEqual(c.update(transcript: "سبحان الله"), 0) // the recogniser corrected itself
        c.closeSegment()
        XCTAssertEqual(c.update(transcript: "سبحان الله سبحان الله"), 2)
        XCTAssertEqual(c.count, 4)
        var a = DhikrVoiceCounter(phrase: "أستغفر الله وأتوب إليه")
        XCTAssertEqual(a.update(transcript: "استغفر الله واتوب اليه استغفر الله و اتوب اليه"), 2)
    }
}

final class RamadanAlarmPlannerTests: XCTestCase {
    func testOnlyRamadanDaysAndChosenKinds() throws {
        let hijri = HijriCalendar()
        let first = try XCTUnwrap(hijri.civilDate(for: HijriDate(year: 1448, month: 9, day: 1)))
        let days = try (-1..<3).map { i -> (times: PrayerTimes, hijri: HijriDate) in
            let d = first.adding(days: i), h = hijri.hijriDate(for: d)
            return (try PrayerCalculator.calculate(date: d, coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753),
                                                   settings: CalculationSettings(), isRamadan: h.isRamadan), h)
        }
        let start = first.adding(days: -1).startDate(in: .gmt)
        XCTAssertEqual(RamadanAlarmPlanner.build(days: days, preferences: RamadanAlarmPreferences(), now: start), [])
        let all = RamadanAlarmPlanner.build(days: days, preferences: RamadanAlarmPreferences(suhoorMinutesBeforeFajr: 45, imsak: true, iftar: true), now: start)
        XCTAssertEqual(all.count, 9) // three days of Ramadan, none for the last day of Shaban
        XCTAssertEqual(all.first?.kind, .suhoor)
        XCTAssertEqual(all.first?.fire, days[1].times.fajr.addingTimeInterval(-45 * 60))
        XCTAssertEqual(all, all.sorted { $0.fire < $1.fire })
        let later = RamadanAlarmPlanner.build(days: days, preferences: RamadanAlarmPreferences(iftar: true), now: days[1].times.maghrib)
        XCTAssertEqual(later.map(\.fire), [days[2].times.maghrib, days[3].times.maghrib])
    }
}
