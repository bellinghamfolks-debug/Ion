import XCTest
@testable import EnglishNova

/// Updating the whole content without a new app.
final class ContentUpdateTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("content-\(UUID().uuidString)", isDirectory: true)
        StubServer.answers = [:]
        StubServer.asked = []
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func bundled(_ name: String) throws -> Data { try Data(contentsOf: XCTUnwrap(ContentFiles.bundledURL(name))) }

    /// The app's own grammar with one new title.
    private func newGrammar(_ title: String) throws -> Data {
        var file = try XCTUnwrap(JSONSerialization.jsonObject(with: bundled("grammar")) as? [String: Any])
        var items = try XCTUnwrap(file["items"] as? [[String: Any]])
        items[0]["title"] = title
        file["items"] = items
        return try JSONSerialization.data(withJSONObject: file)
    }

    private func offer(_ name: String, _ data: Data, sent: Data? = nil) -> ContentPack.File {
        let sha = ContentFiles.digest(data)
        let url = URL(string: "https://content.test/\(sha)")!
        StubServer.answers[url] = sent ?? data
        return ContentPack.File(name: name, sha256: sha, download: data.count, url: url)
    }

    private func makeService(_ files: ContentFiles) -> ContentUpdateService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return ContentUpdateService(apiClient: APIClient(configuration: .init(baseURL: nil)), files: files, session: URLSession(configuration: configuration))
    }

    private func firstTitle(_ files: ContentFiles) throws -> String {
        struct File: Decodable { let items: [GrammarLesson] }
        return try files.read("grammar") { try JSONDecoder().decode(File.self, from: $0) }.items[0].title
    }

    func testEveryNamedFileShipsWithTheAppAndPassesItsOwnCheck() throws {
        XCTAssertGreaterThanOrEqual(ContentFiles.shared.bundledVersion, 3)
        for name in ContentFiles.names { XCTAssertNoThrow(try LibraryStore.check(name, bundled(name)), name) }
        XCTAssertThrowsError(try LibraryStore.check("grammar", bundled("articles")))
        XCTAssertThrowsError(try LibraryStore.check("grammar", Data(#"{"items": []}"#.utf8)))
    }

    func testOnlyWhatChangedIsDownloadedAndProgressStaysReadable() async throws {
        let files = ContentFiles(root: root, bundledVersion: 1)
        let old = try firstTitle(files)
        let grammar = offer("grammar", try newGrammar("A new rule"))
        // A file for a newer app is ignored.
        let pack = ContentPack(version: 2, minimumAppVersion: "3.2.0", notesAr: "", files: [offer("writing", try bundled("writing")), grammar, offer("holograms", Data("{}".utf8))])
        let service = makeService(files)
        let needed = await service.downloads(for: pack)
        XCTAssertEqual(needed, [grammar])
        try await service.install(pack)
        XCTAssertEqual(StubServer.asked, [grammar.url])
        XCTAssertEqual(files.version, 2)
        XCTAssertEqual(files.revision, 1)
        XCTAssertEqual(try firstTitle(files), "A new rule")
        XCTAssertEqual(files.candidates("writing"), [ContentFiles.bundledURL("writing")])

        // After the app is closed and opened.
        XCTAssertEqual(try firstTitle(ContentFiles(root: root, bundledVersion: 1)), "A new rule")

        // The next update keeps a file that is still the same, without downloading it again.
        let writing = offer("articles", try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: bundled("articles"))))
        let next = ContentPack(version: 3, minimumAppVersion: "3.2.0", notesAr: "", files: [grammar, writing])
        StubServer.asked = []
        try await service.install(next)
        XCTAssertEqual(StubServer.asked, [writing.url])
        XCTAssertEqual(files.version, 3)
        XCTAssertEqual(try firstTitle(files), "A new rule")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted(), ["active.json", "update-3"])

        // A damaged file never hides the lessons.
        try Data("broken".utf8).write(to: XCTUnwrap(files.candidates("grammar").first))
        XCTAssertEqual(try firstTitle(files), old)

        // An app that ships newer content uses its own.
        let newer = ContentFiles(root: root, bundledVersion: 3)
        XCTAssertEqual(newer.version, 3)
        XCTAssertEqual(newer.candidates("grammar"), [ContentFiles.bundledURL("grammar")])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testAnUpdateThatFailsChangesNothingAndGoesOnFromWhereItStopped() async throws {
        let files = ContentFiles(root: root, bundledVersion: 1)
        let old = try firstTitle(files)
        let service = makeService(files)
        func fails(_ pack: ContentPack, _ line: UInt = #line, _ expected: (Error) -> Bool) async {
            do { try await service.install(pack); XCTFail("installed", line: line) } catch { XCTAssertTrue(expected(error), "\(error)", line: line) }
            XCTAssertEqual(files.version, 1, line: line)
            XCTAssertEqual(try? firstTitle(files), old, line: line)
        }
        func pack(_ items: [ContentPack.File]) -> ContentPack { ContentPack(version: 2, minimumAppVersion: "3.2.0", notesAr: "", files: items) }

        let good = offer("grammar", try newGrammar("A new rule"))
        let cut = offer("articles", Data(#"{"items": [1, 2]}"#.utf8), sent: Data(#"{"items": ["#.utf8))
        await fails(pack([good, cut])) { if case ContentUpdateError.checksumMismatch = $0 { return true }; return false }
        let unreadable = offer("articles", Data(#"{"items": [{"id": "x"}]}"#.utf8))
        await fails(pack([good, unreadable])) { if case ContentUpdateError.invalidCatalog = $0 { return true }; return false }
        let open = ContentPack.File(name: "articles", sha256: String(repeating: "0", count: 64), download: 1, url: URL(string: "http://content.test/x")!)
        await fails(pack([good, open])) { if case ContentUpdateError.insecureURL = $0 { return true }; return false }
        XCTAssertEqual(StubServer.asked.filter { $0 == good.url }.count, 1, "the finished file is not downloaded twice")

        // The app was closed in the middle.
        let again = ContentFiles(root: root, bundledVersion: 1)
        StubServer.asked = []
        try await makeService(again).install(pack([good]))
        XCTAssertEqual(StubServer.asked, [])
        XCTAssertEqual(try firstTitle(again), "A new rule")
    }

    @MainActor
    func testTheScreenSaysTheSizeAndComparesVersions() {
        XCTAssertEqual(ContentUpdatesViewModel.megabytes(3_355_443), "3.2")
        XCTAssertEqual(ContentUpdatesViewModel.megabytes(900), "0.1")
        XCTAssertTrue(ContentUpdatesViewModel.isOlder("3.1.1", than: "3.2.0"))
        XCTAssertFalse(ContentUpdatesViewModel.isOlder("3.2", than: "3.2.0"))
    }
}

private final class StubServer: URLProtocol {
    static var answers: [URL: Data] = [:]
    static var asked: [URL] = []

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "content.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        Self.asked.append(url)
        let data = Self.answers[url]
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: data == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
