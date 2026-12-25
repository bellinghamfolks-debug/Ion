import XCTest
import SwiftData
import PrayerKit
import CoreLocation
@testable import Mihrab

final class ContentRepositoryTests: XCTestCase {
    func testBundledAdhkarLoadAndHaveSources() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        XCTAssertFalse(repo.adhkar.categories.isEmpty)
        XCTAssertFalse(repo.duas.categories.isEmpty)
        for category in repo.adhkar.categories + repo.duas.categories {
            XCTAssertFalse(category.items.isEmpty, category.id)
            for item in category.items {
                XCTAssertFalse(item.source.isEmpty, "\(item.id) has no source")
                XCTAssertGreaterThan(item.repeatCount, 0, item.id)
                switch item.type {
                case .quran:
                    let ref = try? XCTUnwrap(item.quran)
                    XCTAssertNotNil(ref, item.id)
                    if let ref { XCTAssertTrue((1...114).contains(ref.surah)); XCTAssertLessThanOrEqual(ref.from, ref.to) }
                case .hadith:
                    XCTAssertFalse((item.text ?? "").isEmpty, item.id)
                }
            }
        }
    }

    func testNotesAndPartsDecodeAndInstructionsStayOutOfTheText() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        XCTAssertEqual(repo.adhkar.version, 3)
        let travel = repo.category("travel")
        let safar = travel?.items.first { $0.id == "t-safar" }
        XCTAssertNotNil(safar?.parts)
        XCTAssertEqual(safar?.parts?.compactMap(\.quran).first?.surah, 43)
        XCTAssertFalse(safar?.localizedNote?.isEmpty ?? true)
        // Counts and instructions live in the note, never in the words that are said and counted.
        for category in repo.adhkar.categories + repo.duas.categories {
            for item in category.items {
                let text = item.text ?? ""
                XCTAssertFalse(text.contains("(ثلاث") || text.contains("(سبع"), item.id)
            }
        }
        XCTAssertNotNil(repo.category("adhan"))
    }

    func testMorningAndEveningPresent() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        XCTAssertNotNil(repo.category("morning"))
        XCTAssertNotNil(repo.category("evening"))
        XCTAssertNil(repo.category("does-not-exist"))
    }

    func testDailyAyahRefIsStableAndValid() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        let a = repo.dailyAyahRef(dayIndex: 20_000)
        XCTAssertEqual(a.surah, repo.dailyAyahRef(dayIndex: 20_000).surah)
        XCTAssertTrue((1...114).contains(a.surah))
        XCTAssertGreaterThan(a.ayah, 0)
    }

    func testReciterURLTemplate() {
        let r = Reciter(id: "x", nameAr: "س", nameEn: "X", style: "murattal",
                        urlTemplate: "https://example.org/audio/{surah3}{ayah3}.mp3", licenseStatus: "verify")
        XCTAssertEqual(r.url(surah: 2, ayah: 255)?.absoluteString, "https://example.org/audio/002255.mp3")
    }

    func testReciterFallbacksAreTriedInOrderAndOnlyOverHTTPS() {
        let r = Reciter(id: "x", nameAr: "س", nameEn: "X", style: "murattal",
                        urlTemplate: "https://a.example/{surah3}{ayah3}.mp3",
                        fallbackTemplates: ["http://insecure.example/{surah3}{ayah3}.mp3", "https://b.example/{surah3}{ayah3}.mp3"],
                        licenseStatus: "verify")
        XCTAssertEqual(r.urls(surah: 1, ayah: 1).map(\.absoluteString),
                       ["https://a.example/001001.mp3", "https://b.example/001001.mp3"])
    }

    func testBundledRecitersAreUsableAndUnique() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        XCTAssertGreaterThanOrEqual(repo.reciters.count, 20)
        XCTAssertEqual(Set(repo.reciters.map(\.id)).count, repo.reciters.count)
        XCTAssertTrue(repo.reciters.contains { $0.id == "alafasy" }, "the default reciter must exist")
        XCTAssertTrue(repo.reciters.allSatisfy(\.isUsable))
    }

    func testServerCatalogueMustBeNewerAndValid() {
        let repo = ContentRepository(bundle: Bundle(for: AppModel.self))
        let current = ContentRepository.installedRecitersVersion(bundle: Bundle(for: AppModel.self))
        let insecure = #"{"version": \#(current + 100), "reciters": [{"id": "x", "name_ar": "س", "name_en": "X", "style": "murattal", "urlTemplate": "http://x.example/{surah3}{ayah3}.mp3", "licenseStatus": "verify"}]}"#
        XCTAssertFalse(repo.applyRemoteReciters(Data(insecure.utf8)))
        let old = #"{"version": 0, "reciters": [{"id": "x", "name_ar": "س", "name_en": "X", "style": "murattal", "urlTemplate": "https://x.example/{surah3}{ayah3}.mp3", "licenseStatus": "verify"}]}"#
        XCTAssertFalse(repo.applyRemoteReciters(Data(old.utf8)))
        XCTAssertFalse(repo.applyRemoteReciters(Data("not json".utf8)))
    }
}

final class QuranStoreTests: XCTestCase {
    private var url: URL!

    override func setUpWithError() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("fixture-\(UUID().uuidString).sqlite")
        let db = try SQLiteDatabase(url: url, readOnly: false)
        try db.execute("""
            CREATE TABLE surah(id INTEGER PRIMARY KEY, name_ar TEXT, name_en TEXT, name_translation TEXT, ayah_count INTEGER, revelation TEXT, first_page INTEGER);
            CREATE TABLE ayah(id INTEGER PRIMARY KEY, surah INTEGER, number INTEGER, text_uthmani TEXT, text_simple TEXT, text_normalized TEXT, juz INTEGER, page INTEGER, hizb_quarter INTEGER, sajda INTEGER);
            CREATE VIRTUAL TABLE ayah_fts USING fts5(text_normalized, content='ayah', content_rowid='id');
            CREATE TABLE juz(id INTEGER PRIMARY KEY, surah INTEGER, ayah INTEGER);
            CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
            INSERT INTO surah VALUES(1, 'الفاتحة', 'Al-Fatihah', 'The Opening', 7, 'Meccan', 1);
            INSERT INTO juz VALUES(1, 1, 1);
            INSERT INTO meta VALUES('content_version', 'test');
            """)
        // Uthmani text for display; the search column comes from the standard (imla'i) spelling,
        // exactly as content/build_content.py builds it from Tanzil's simple text.
        let verses = [("بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ", "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ"),
                      ("ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ", "الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ")]
        for (i, v) in verses.enumerated() {
            try db.run("INSERT INTO ayah VALUES(?, 1, ?, ?, ?, ?, 1, 1, 1, 0)",
                       [.i(i + 1), .i(i + 1), .s(v.0), .s(v.1), .s(ArabicNormalizer.normalize(v.1))])
        }
        try db.execute("INSERT INTO ayah_fts(ayah_fts) VALUES('rebuild')")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: url) }

    func testIncompleteDatabaseFailsVerification() throws {
        let store = try QuranStore(url: url)
        XCTAssertFalse(try store.verify(), "A database without 6236 ayahs must never be trusted")
    }

    func testReadsSurahAndAyah() throws {
        let store = try QuranStore(url: url)
        XCTAssertEqual(store.surahs.first?.nameArabic, "الفاتحة")
        XCTAssertTrue(store.surahs.first?.isMeccan == true)
        XCTAssertEqual(store.ayahs(surah: 1).count, 2)
        XCTAssertEqual(store.ayah(surah: 1, number: 2)?.reference, "1:2")
        XCTAssertEqual(store.metadata("content_version"), "test")
        XCTAssertEqual(store.juzStarts().count, 1)
    }

    func testSearchIgnoresDiacriticsAndIsPrefix() throws {
        let store = try QuranStore(url: url)
        XCTAssertEqual(store.search("الحمد").first?.ayah.number, 2)
        XCTAssertEqual(store.search("العالم").first?.ayah.number, 2, "prefix match")
        XCTAssertTrue(store.search("\"").isEmpty, "FTS syntax characters are inert")
        XCTAssertTrue(store.search("").isEmpty)
    }
}

@MainActor
final class PrayerTrackerTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Schema(WorshipSchema.models), configurations: config)
        return ModelContext(container)
    }

    func testSetAndReplaceStatus() throws {
        let ctx = try makeContext()
        let zone = TimeZone(identifier: "Asia/Riyadh")!
        let tracker = PrayerTracker(context: ctx, zone: zone)
        let day = Date()
        tracker.set(.fajr, on: day, status: .late)
        tracker.set(.fajr, on: day, status: .onTime)
        let key = DayKey.key(day, zone: zone)
        XCTAssertEqual(tracker.logs(dayKey: key).count, 1)
        XCTAssertEqual(tracker.status(.fajr, dayKey: key), .onTime)
        tracker.set(.fajr, on: day, status: nil)
        XCTAssertNil(tracker.status(.fajr, dayKey: key))
    }

    func testMissedDoesNotCount() throws {
        let ctx = try makeContext()
        let tracker = PrayerTracker(context: ctx, zone: .gmt)
        tracker.set(.dhuhr, on: Date(), status: .missed)
        tracker.set(.asr, on: Date(), status: .madeUp)
        XCTAssertEqual(tracker.completedCount(dayKey: DayKey.key(Date(), zone: .gmt)), 1)
    }

    func testStreak() throws {
        let ctx = try makeContext()
        let tracker = PrayerTracker(context: ctx, zone: .gmt)
        let today = Date()
        for back in 1...3 {
            let d = today.addingTimeInterval(Double(-back) * 86_400)
            for p in Prayer.obligatory { tracker.set(p, on: d, status: .onTime) }
        }
        XCTAssertEqual(tracker.streak(endingAt: today), 3, "today not finished yet, so counting starts yesterday")
        for p in Prayer.obligatory { tracker.set(p, on: today, status: .onTime) }
        XCTAssertEqual(tracker.streak(endingAt: today), 4)
    }

    func testDhikrAccumulates() throws {
        let ctx = try makeContext()
        let tracker = PrayerTracker(context: ctx, zone: .gmt)
        tracker.addDhikr(id: "m-kursi", count: 1)
        tracker.addDhikr(id: "m-kursi", count: 2)
        XCTAssertEqual(tracker.dhikrCount(dayKey: DayKey.key(Date(), zone: .gmt), id: "m-kursi"), 3)
    }
}

final class RouterTests: XCTestCase {
    @MainActor
    func testDeepLinks() {
        let r = AppRouter()
        r.open(url: URL(string: "mihrab://quran/18/10")!)
        XCTAssertEqual(r.tab, .quran)
        XCTAssertEqual(r.quranPath, [.surah(18, ayah: 10)])
        r.open(url: URL(string: "mihrab://adhkar/evening")!)
        XCTAssertEqual(r.tab, .worship)
        XCTAssertEqual(r.worshipPath, [.adhkar("evening")])
        r.open(url: URL(string: "mihrab://qibla")!)
        XCTAssertEqual(r.prayerPath, [.qibla])
    }

    // MARK: Server features

    func testOfficialHijriOffsetFollowsCountry() {
        let suite = "test.hijri.\(UUID().uuidString)"
        let store = SharedStore(defaults: UserDefaults(suiteName: suite))
        XCTAssertEqual(store.officialHijriOffset(country: "SA"), 0)
        XCTAssertTrue(store.setOfficialHijri(default: 0, countries: ["SA": 1, "EG": 9]))
        XCTAssertFalse(store.setOfficialHijri(default: 0, countries: ["SA": 1, "EG": 9]), "unchanged table is not rewritten")
        XCTAssertEqual(store.officialHijriOffset(country: "sa"), 1)
        XCTAssertEqual(store.officialHijriOffset(country: "EG"), 2, "offsets are clamped to two days")
        XCTAssertEqual(store.officialHijriOffset(country: "TR"), 0)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testContentPublicKeyIsConfigured() {
        XCTAssertNotNil(AppConfig.contentPublicKey, "signed content updates need the public key in the build")
    }

    func testAnnouncementDecodesWithAndWithoutUrgency() throws {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let json = """
        [{"id":"a","titleAr":"ع","titleEn":"t","bodyAr":"ن","bodyEn":"b","publishedAt":"2026-12-01T00:00:00Z","expiresAt":null},
         {"id":"d-1","titleAr":"ع","titleEn":"t","bodyAr":"ن","bodyEn":"b","publishedAt":"2026-12-01T00:00:00Z","expiresAt":null,"urgent":true,"country":"SA"}]
        """
        let list = try decoder.decode([Announcement].self, from: Data(json.utf8))
        XCTAssertNil(list[0].urgent)
        XCTAssertEqual(list[1].urgent, true)
    }

}

@MainActor
final class ConnectivityTests: XCTestCase {
    func testNoConnectionAndWeakConnectionAreToldApart() {
        XCTAssertTrue(Connectivity.isOffline(URLError(.notConnectedToInternet)))
        XCTAssertTrue(Connectivity.isOffline(URLError(.networkConnectionLost)))
        XCTAssertFalse(Connectivity.isOffline(URLError(.timedOut)))
        XCTAssertTrue(Connectivity.isWeak(URLError(.timedOut)))
        XCTAssertFalse(Connectivity.isOffline(URLError(.badServerResponse)))
        XCTAssertFalse(Connectivity.isWeak(URLError(.badServerResponse)))
    }

    func testNearestBundledCityGivesTheCountryOffline() {
        let riyadhOutskirts = CLLocation(latitude: 24.58, longitude: 46.77)
        XCTAssertEqual(CityEntry.nearest(to: riyadhOutskirts)?.country, "SA")
        XCTAssertNil(CityEntry.nearest(to: CLLocation(latitude: -60, longitude: -140)))
    }
}

@MainActor
final class AssistantTests: XCTestCase {
    func testReferencesAreCheckedAndCitationsAreNotRepeated() {
        XCTAssertNil(AssistantService.parse("115:1"))
        XCTAssertNil(AssistantService.parse("2"))
        XCTAssertEqual(AssistantService.parse("2:255-257")?.to, 257)
        let c = AssistantCitation(kind: "quran", reference: "2:255", source: "Tanzil", text: nil, grade: nil, verified: false)
        let prepared = AssistantService.prepare([c, c], quran: nil)
        XCTAssertEqual(prepared.count, 1)
        XCTAssertFalse(prepared[0].verified, "Without the local mushaf nothing is shown as verified")
    }

    func testSavedConversationsDecode() throws {
        let m = AssistantMessage(role: .assistant, text: "t", followUps: ["q"])
        let back = try JSONDecoder().decode([AssistantMessage].self, from: JSONEncoder().encode([m]))
        XCTAssertEqual(back.first?.followUps, ["q"])
    }
}

final class PrayerAlarmPreferencesTests: XCTestCase {
    func testAlarmsStartOffForTheFivePrayersAndRoundTrip() throws {
        let prefs = PrayerAlarmPreferences()
        XCTAssertFalse(prefs.enabled, "Alarms are only on once switched on in Settings")
        XCTAssertTrue(prefs.includes(.fajr) && prefs.includes(.isha))
        XCTAssertFalse(prefs.includes(.sunrise))
        var changed = prefs
        changed.minutesBefore = 10
        changed.snoozeMinutes = nil
        XCTAssertNotEqual(prefs.signature, changed.signature, "Other choices replace the scheduled alarms")
        let back = try JSONDecoder().decode(PrayerAlarmPreferences.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(back, changed)
    }
}
