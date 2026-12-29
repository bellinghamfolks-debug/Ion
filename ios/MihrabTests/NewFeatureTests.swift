import XCTest
import SwiftUI
import SwiftData
import PrayerKit
@testable import Mihrab

/// The app-side pieces of the 2027 features: what the screens rely on beyond PrayerKit's engines.
@MainActor
final class NewFeatureTests: XCTestCase {
    private func store() throws -> QuranStore {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "quran", withExtension: "sqlite") ?? Bundle.main.url(forResource: "quran", withExtension: "sqlite", subdirectory: "Content"))
        return try QuranStore(url: url)
    }

    func testTheOpeningBasmalaIsNotPartOfTheFirstAyah() throws {
        let q = try store()
        for style in QuranTextStyle.allCases {
            for s in [2, 3, 19, 95, 97, 112, 114] {
                let a = try XCTUnwrap(q.ayah(surah: s, number: 1, style: style))
                XCTAssertFalse(ArabicNormalizer.normalize(a.text).hasPrefix("بسم الله"), "\(s) \(style)")
                XCTAssertFalse(ArabicNormalizer.normalize(a.spoken).hasPrefix("بسم الله"), "\(s)")
                XCTAssertFalse(a.text.isEmpty)
            }
        }
        // In al-Fatihah it is an ayah of its own, and in an-Naml it is part of one.
        XCTAssertTrue(ArabicNormalizer.normalize(try XCTUnwrap(q.ayah(surah: 1, number: 1)).text).hasPrefix("بسم"))
        XCTAssertTrue(ArabicNormalizer.normalize(try XCTUnwrap(q.ayah(surah: 27, number: 30)).text).contains("بسم"))
    }

    func testWordsAreReadableOnTheSkyAtEveryMinuteOfTheDay() throws {
        for (lat, lon) in [(24.7, 46.7), (59.9, 10.7), (-33.9, 151.2)] {
            var settings = SharedSettings()
            settings.location = SavedLocation(name: "x", coordinates: Coordinates(latitude: lat, longitude: lon), timeZoneID: "UTC", countryCode: nil, isAutomatic: false)
            let day = CivilDate(year: 2026, month: 12, day: 29)
            let times = try XCTUnwrap(ScheduleEngine.times(for: day, settings: settings))
            for minute in stride(from: 0, to: 1440, by: 5) {
                let sky = SkyModel.state(at: times.fajr.addingTimeInterval(Double(minute - 120) * 60), times: times)
                let light = sky.prefersLightContent
                for y in stride(from: 0.0, through: 1.0, by: 0.1) {
                    let veil = sky.veil(at: y, light: light)
                    XCTAssertGreaterThanOrEqual(SkyState.contrast(sky.colour(at: y).mix(veil.colour, veil.opacity), light: light), 4.5, "\(lat) \(minute) \(y)")
                }
            }
        }
    }

    func testEveryGuideOpensAndItsDuasAndAyahsExist() throws {
        let guides = ContentRepository.guides.guides
        XCTAssertGreaterThanOrEqual(guides.count, 10)
        let q = try store()
        for g in guides {
            XCTAssertFalse(g.title.text.isEmpty, g.id)
            for i in g.sections.flatMap(\.items) {
                for d in i.duas ?? [] { XCTAssertNotNil(ContentRepository.shared.dhikr(d), "\(g.id).\(i.id): \(d)") }
                if let r = i.quran { XCTAssertNotNil(q.ayah(surah: r.surah, number: r.to), "\(g.id).\(i.id)") }
            }
        }
        for id in ["umrah", "hajj", "lastTen", "tenDays", "udhiyah", "eidFitr", "eidAdha", "travel", "kidsWudu", "kidsPrayer"] {
            XCTAssertNotNil(ContentRepository.guide(id), id)
        }
    }

    func testAReciterWhoLeavesOutAWordIsToldWhichOne() throws {
        let q = try store()
        let ayahs = (1...4).compactMap { q.ayah(surah: 112, number: $0, style: .simple) }
        let passage = RecitationPassage(ayahs: ayahs)
        XCTAssertEqual(passage.words.count, 15)
        // Nothing of the text is lost by splitting it into words.
        XCTAssertEqual(passage.words.map(\.text).joined(separator: " "), ayahs.map(\.text).joined(separator: " "))
        var said = passage.words.map { ArabicNormalizer.normalize($0.text) }
        said.remove(at: 5) // الصمد
        let r = RecitationMatcher.match(expected: passage.words.map(\.text), heard: said)
        XCTAssertEqual(r.reviewIndices, [5])
        XCTAssertEqual(passage.words[5].ayah, 2)
    }

    func testPauseMarksStayWithTheirWord() throws {
        let q = try store()
        let kursi = try XCTUnwrap(q.ayah(surah: 2, number: 255, style: .simple))
        let passage = RecitationPassage(ayahs: [kursi])
        XCTAssertTrue(passage.words.allSatisfy { !RecitationMatcher.words($0.text).isEmpty })
        XCTAssertEqual(passage.words.map(\.text).joined(separator: " "), kursi.text)
    }

    func testKhatmaKeepsTodaysShareWhilePagesAreRead() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
        let plan = KhatmaPlan(title: "", targetDays: 30)
        let now = Date()
        XCTAssertEqual(plan.pace(on: now, zone: zone).leftToday, 21)
        plan.move(to: 11, on: now, zone: zone)
        XCTAssertEqual(plan.pace(on: now, zone: zone).leftToday, 11)
        let tomorrow = now.addingTimeInterval(86_400)
        XCTAssertEqual(plan.pace(on: tomorrow, zone: zone).pagesToday, 21) // 594 pages over 29 days
        plan.move(to: 605, on: tomorrow, zone: zone)
        XCTAssertNotNil(plan.completedAt)
        plan.move(to: 600, on: tomorrow, zone: zone)
        XCTAssertNil(plan.completedAt)
        plan.extend(days: 7, on: tomorrow, zone: zone)
        XCTAssertEqual(plan.pace(on: tomorrow, zone: zone).daysLeft, 7)
    }

    func testTicksAndHifzAreSavedAndErased() throws {
        let container = try ModelContainer(for: Schema(WorshipSchema.models), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        let log = RoutineLog(dayKey: "2027-02-28", guide: "lastTen")
        log.items = ["qiyam", "dua"]
        context.insert(log)
        let hifz = HifzItem(surah: 78, from: 1, to: 5)
        context.insert(hifz)
        hifz.review(.good, weak: ["3:2"])
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<RoutineLog>()).first?.items, ["dua", "qiyam"])
        XCTAssertEqual(hifz.intervalDays, 1)
        XCTAssertFalse(hifz.isDue(at: Date()))
        XCTAssertTrue(hifz.isDue(at: Date().addingTimeInterval(2 * 86_400)))
        ModelContextProvider(context: context).deleteAll()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineLog>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HifzItem>()), 0)
    }

    func testTheDaySummarySpeaksInWholeSentences() throws {
        var settings = SharedSettings()
        settings.location = SavedLocation(name: "Riyadh", coordinates: Coordinates(latitude: 24.7136, longitude: 46.6753), timeZoneID: "Asia/Riyadh", countryCode: "SA", isAutomatic: false)
        let text = DaySummary.text(settings: settings, now: Date(), context: nil, tracking: false)
        XCTAssertTrue(text.hasSuffix("."))
        XCTAssertFalse(text.contains("day."), "a missing string: \(text)")
        XCTAssertFalse(text.contains("%"))
    }

    func testAPrintedPageIsFoundInTheWholeMushaf() throws {
        let q = try store()
        let rows = q.allSimpleTexts()
        XCTAssertEqual(rows.count, QuranStore.expectedAyahCount)
        let finder = AyahFinder(texts: rows.map(\.text))
        for page in [3, 50, 255, 440, 604] {
            let ayahs = q.ayahs(page: page, style: .uthmani)
            let m = try XCTUnwrap(finder.find(ayahs.map(\.text).joined(separator: " ")), "page \(page)")
            let found = Set(m.range.map { rows[$0].id }), onPage = Set(ayahs.map(\.id))
            XCTAssertTrue(found.isSubset(of: onPage), "page \(page)")
            XCTAssertGreaterThanOrEqual(Double(found.count), Double(onPage.count) * 0.8, "page \(page)")
        }
    }

    func testTilesMeetWithoutGaps() {
        let r = CGRect(x: 0, y: 0, width: 120, height: 120)
        let tile = TileShape(notch: 30).path(in: r)
        XCTAssertEqual(tile.boundingRect.width, 120, accuracy: 0.5)
        XCTAssertTrue(tile.contains(CGPoint(x: 60, y: 60)))
        XCTAssertTrue(tile.contains(CGPoint(x: 1, y: 60)))
        XCTAssertFalse(tile.contains(CGPoint(x: 4, y: 4))) // the star's quarter
    }

    func testAReferenceStandsOnlyOnItsOwnWords() throws {
        let q = try store()
        XCTAssertTrue(AssistantService.openingMatches("ولنبلونكم بشيء من الخوف", ref: (2, 155, 157), quran: q))
        XCTAssertTrue(AssistantService.openingMatches("ومن يتق الله يجعل له مخرجا", ref: (65, 2, 3), quran: q)) // from inside the ayah
        XCTAssertFalse(AssistantService.openingMatches("ومن يتق الله يجعل له مخرجا", ref: (65, 6, 6), quran: q))
        XCTAssertFalse(AssistantService.openingMatches("ولنبلونكم بشيء من الخوف", ref: (2, 156, 156), quran: q))
    }

    func testLegalDocumentsMatchInBothLanguages() throws {
        XCTAssertFalse(LegalDocument.effective.isEmpty)
        for document in [LegalDocument.privacy, .terms] {
            let ar = try XCTUnwrap(document.text(arabic: true)), en = try XCTUnwrap(document.text(arabic: false))
            XCTAssertGreaterThan(ar.articles.count, 15)
            XCTAssertEqual(ar.articles.map { $0.clauses.map(\.items.count) }, en.articles.map { $0.clauses.map(\.items.count) })
        }
    }

    /// Every question has an answer, and the names it takes from the app are filled in.
    func testHelpAnswersNameTheAppsOwnButtons() {
        let topics = HelpView.groups.flatMap(\.topics)
        XCTAssertEqual(Set(topics.map(\.id)).count, topics.count)
        for t in topics {
            XCTAssertFalse(t.question.hasPrefix("help."), t.id)
            XCTAssertFalse(t.answer.hasPrefix("help."), t.id)
            XCTAssertFalse(t.answer.contains("{") || t.answer.contains("}"), t.answer)
            XCTAssertNil(t.answer.range(of: #"[a-z]+\.[a-z]+[A-Z][A-Za-z]*"#, options: .regularExpression), t.answer)
            if t.route != nil { XCTAssertNotEqual(L10n.t(t.page), t.page) }
        }
        XCTAssertEqual(HelpView.fill("a {settings.title} b {x"), "a \(L10n.t("settings.title")) b {x")
    }

    func testTheKufiFaceIsBundled() { XCTAssertTrue(FontRegistry.hasKufi || L10n.languageCode == "bn") }
}
