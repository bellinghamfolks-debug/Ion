import XCTest
@testable import BasirConvert

final class ReadyResultRetryTests: XCTestCase {
    func testChunkedResultUsesArtifactSizeInsteadOfPretendingEachChunkIsComplete() throws {
        let response = try XCTUnwrap(HTTPURLResponse(url: URL(string: "https://server.test/result")!, statusCode: 200,
            httpVersion: nil, headerFields: ["X-Basir-Result-Bytes": "1000000"]))
        XCTAssertEqual(BackgroundTransferCoordinator.expectedResultBytes(response: response, fallback: -1), 1000000)
        let progress = ConversionProgress(current: 0, total: 0, stage: .downloading, detail: nil,
            transferredBytes: 262144, totalBytes: BackgroundTransferCoordinator.expectedResultBytes(response: response, fallback: -1))
        XCTAssertLessThan(JobStep.overallPercent(for: progress), 99)
        XCTAssertEqual(BackgroundTransferCoordinator.expectedResultBytes(response: nil, fallback: -1), 0)
        XCTAssertNil(JobStep.stepFraction(for: .init(current: 0, total: 0, stage: .downloading, detail: nil,
            transferredBytes: 262144, totalBytes: 0)))
    }

    func testReadyReceiptLookupDoesNotWaitOrStartNetworkForAnUnarmedResult() {
        var request = URLRequest(url: URL(string: "https://unarmed.test/api/jobs/\(UUID())/result")!)
        request.httpMethod = "GET"
        XCTAssertNil(BackgroundResultInbox.shared.readyResult(for: request))
    }

    func testBackgroundResultIdentityIgnoresWaitButPreservesServerAndJob() throws {
        let first = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result?wait=3300"))
        let direct = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result"))
        let other = try XCTUnwrap(URL(string: "https://other.test/api/jobs/abc/result"))
        XCTAssertEqual(BackgroundResultInbox.transferKey(first), BackgroundResultInbox.transferKey(direct))
        XCTAssertNotEqual(BackgroundResultInbox.transferKey(first), BackgroundResultInbox.transferKey(other))
    }

    func testPersistedBackgroundReceiptNeedsNoClientToken() throws {
        let entry = BackgroundResultInbox.Entry(url: "https://server.test/api/jobs/abc/result", createdAt: Date(), generation: "test-generation",
                                               file: "saved.docx", headers: ["X-Content-SHA256": "abc"])
        let data = try JSONEncoder().encode(entry)
        let restored = try JSONDecoder().decode(BackgroundResultInbox.Entry.self, from: data)
        XCTAssertEqual(restored.file, "saved.docx")
        XCTAssertEqual(restored.headers?["X-Content-SHA256"], "abc")
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("Token"))
    }
    func testTransientDeliveryErrorsRetryAndAuthenticationCancellationDoNot() {
        XCTAssertTrue(ReadyResultRetry.shouldRetry(URLError(.networkConnectionLost), status: nil))
        XCTAssertTrue(ReadyResultRetry.shouldRetry(BasirError.checksumMismatch, status: 200))
        XCTAssertTrue(ReadyResultRetry.shouldRetry(URLError(.badServerResponse), status: 503))
        XCTAssertFalse(ReadyResultRetry.shouldRetry(URLError(.userAuthenticationRequired), status: 401))
        XCTAssertFalse(ReadyResultRetry.shouldRetry(CancellationError(), status: 503))
        XCTAssertFalse(ReadyResultRetry.shouldRetry(URLError(.cancelled), status: nil))
    }

    func testInterruptedResultResumesFromReceivedBytesOnly() throws {
        let meta = BackgroundTransferCoordinator.PartialMeta(etag: "\"abc\"", total: 53_043_395)
        let resume = try XCTUnwrap(BackgroundTransferCoordinator.resumeRange(meta: meta, partialBytes: 42_467_328))
        XCTAssertEqual(resume.range, "bytes=42467328-")
        XCTAssertEqual(resume.ifRange, "\"abc\"")
        XCTAssertNil(BackgroundTransferCoordinator.resumeRange(meta: meta, partialBytes: 0))
        XCTAssertNil(BackgroundTransferCoordinator.resumeRange(meta: meta, partialBytes: 53_043_395))
        XCTAssertNil(BackgroundTransferCoordinator.resumeRange(meta: nil, partialBytes: 10))
        XCTAssertNil(BackgroundTransferCoordinator.resumeRange(
            meta: .init(etag: "", total: 100), partialBytes: 10))
    }

    func testOnlyAnExactContinuationIsAppendedToThePartial() throws {
        let url = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result"))
        let meta = BackgroundTransferCoordinator.PartialMeta(etag: "\"e1\"", total: 1000)
        func response(_ status: Int, _ headers: [String: String]) throws -> HTTPURLResponse {
            try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers))
        }
        let exact = try response(206, ["ETag": "\"e1\"", "Content-Range": "bytes 400-999/1000"])
        XCTAssertTrue(BackgroundTransferCoordinator.continuesPartial(exact, from: 400, meta: meta))
        XCTAssertFalse(BackgroundTransferCoordinator.continuesPartial(exact, from: 300, meta: meta))
        let changed = try response(206, ["ETag": "\"e2\"", "Content-Range": "bytes 400-999/1000"])
        XCTAssertFalse(BackgroundTransferCoordinator.continuesPartial(changed, from: 400, meta: meta))
        let whole = try response(200, ["ETag": "\"e1\""])
        XCTAssertFalse(BackgroundTransferCoordinator.continuesPartial(whole, from: 400, meta: meta))
    }

    func testResumedAnswerIsCheckedAgainstTheWholeResultSize() throws {
        let url = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result"))
        let resumed = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 206, httpVersion: nil,
            headerFields: ["Content-Length": "600", "X-Basir-Result-Bytes": "1000"]))
        XCTAssertEqual(ReadyResultRetry.expectedFileBytes(resumed), 1000)
        let ranged = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 206, httpVersion: nil,
            headerFields: ["Content-Length": "600"]))
        XCTAssertNil(ReadyResultRetry.expectedFileBytes(ranged))
        let plain = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": "1000"]))
        XCTAssertEqual(ReadyResultRetry.expectedFileBytes(plain), 1000)
        XCTAssertGreaterThanOrEqual(ReadyResultRetry.maximumAttempts, 8)
        XCTAssertTrue(ReadyResultRetry.shouldRetry(URLError(.backgroundSessionWasDisconnected), status: nil))
    }

    func testPartialIdentityIgnoresWaitQuery() throws {
        let waiting = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result?wait=3300"))
        let direct = try XCTUnwrap(URL(string: "https://server.test/api/jobs/abc/result"))
        let other = try XCTUnwrap(URL(string: "https://server.test/api/jobs/xyz/result"))
        XCTAssertEqual(BackgroundTransferCoordinator.partialKey(for: waiting), BackgroundTransferCoordinator.partialKey(for: direct))
        XCTAssertNotEqual(BackgroundTransferCoordinator.partialKey(for: direct), BackgroundTransferCoordinator.partialKey(for: other))
    }

    func testTrimmedReportKeepsWholeLinesFromStartAndEnd() throws {
        var text = "SESSION START first line\n"
        let filler = String(repeating: "x", count: 200)
        var index = 0
        while text.utf8.count <= DiagnosticLogger.maximumFileBytes + 1024 {
            text += "line \(index) مرحبا \(filler)\n"
            index += 1
        }
        text += "LAST LINE\n"
        let trimmed = DiagnosticLogger.trimmed(Data(text.utf8))
        XCTAssertLessThanOrEqual(trimmed.count, DiagnosticLogger.maximumFileBytes)
        let output = try XCTUnwrap(String(data: trimmed, encoding: .utf8))
        XCTAssertTrue(output.hasPrefix("SESSION START first line\n"))
        XCTAssertTrue(output.hasSuffix("LAST LINE\n"))
        XCTAssertTrue(output.contains("bytes of older lines omitted"))
        for line in output.split(separator: "\n") where line.hasPrefix("line ") {
            XCTAssertTrue(line.hasSuffix(filler), "a line was cut in the middle")
        }
    }

    func testGiantLineIsCappedAndErrorsAreDescribed() {
        let long = String(repeating: "٤", count: DiagnosticLogger.maximumLineCharacters + 500)
        let capped = DiagnosticLogger.capped(long)
        XCTAssertTrue(capped.contains("500 characters omitted"))
        let described = DiagnosticLogger.describe(URLError(.networkConnectionLost))
        XCTAssertTrue(described.contains("urlCode=-1005"))
        let wrapped = DiagnosticLogger.describe(ReadyResultDownloadError(jobID: "abc", cause: BasirError.checksumMismatch))
        XCTAssertTrue(wrapped.contains("cause={"))
    }

    func testAttachingALogNeverErasesEarlierLines() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("basir-log-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("2026-01-01T00:00:00Z EARLIER SESSION\n".utf8).write(to: url)
        let options = ConversionOptions(operation: .convert, outputMode: .full, targetLanguage: nil, embedVisuals: true,
                                        includeMath: false, interfaceLanguage: .arabic)
        let logger = DiagnosticLogger(sourceName: "book.pdf", options: options)
        logger.record("NEW EVENT")
        try logger.write(to: url)
        try logger.write(to: url)
        logger.record("AFTER ATTACH")
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("2026-01-01T00:00:00Z EARLIER SESSION\n"))
        XCTAssertEqual(text.components(separatedBy: "NEW EVENT").count, 2)
        XCTAssertTrue(text.contains("AFTER ATTACH"))
    }

    func testWeeklySummaryCountsOnlyTheLastSevenDays() {
        let now = Date()
        let f = ISO8601DateFormatter()
        let recent = f.string(from: now.addingTimeInterval(-3600))
        let old = f.string(from: now.addingTimeInterval(-10 * 24 * 3600))
        let log = """
        \(old) RESULT_DOWNLOAD_ERROR apiJob=a attempt=1/10
        \(recent) APP launched
        \(recent) RESULT_DOWNLOAD_RETRY apiJob=a attempt=2 delay=2.0
        \(recent) RESULT_DOWNLOAD_ERROR apiJob=a attempt=2/10 http=none willRetry=true
        \(recent) APP state=memory_warning
        \(recent) WATCH refresh failed id=x reason=opened
        not a log line
        """
        let summary = WeeklyDiagnostics.summarize(log, now: now)
        XCTAssertEqual(summary.appLaunches, 1)
        XCTAssertEqual(summary.downloadRetries, 1)
        XCTAssertEqual(summary.downloadErrors, 1)
        XCTAssertEqual(summary.memoryWarnings, 1)
        XCTAssertEqual(summary.refreshFailures, 1)
        XCTAssertEqual(summary.errors, 2)
    }

    func testALogCutInsideACharacterIsStillReadAndRepaired() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("basir-cut-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        let stamp = ISO8601DateFormatter().string(from: Date())
        var data = Data("ى".utf8).suffix(1)   // the second byte of a two-byte Arabic letter
        data.append(Data(" في الصفحات\n\(stamp) APP launched\n".utf8))
        try data.write(to: url)
        XCTAssertNil(String(data: try Data(contentsOf: url), encoding: .utf8))
        let read = try XCTUnwrap(DiagnosticLogger.readText(url))
        XCTAssertTrue(read.repaired)
        XCTAssertEqual(WeeklyDiagnostics.summarize(read.text).appLaunches, 1)
        XCTAssertNotNil(String(data: try Data(contentsOf: url), encoding: .utf8))
    }

    func testServerFaultsAreRecognisedForAutomaticRetry() {
        XCTAssertTrue(ErrorLocalizer.isServerUnavailable(BasirError.conversionFailed("Server HTTP 503: busy")))
        XCTAssertTrue(ErrorLocalizer.isServerUnavailable(BasirError.rateLimited(nil)))
        XCTAssertFalse(ErrorLocalizer.isServerUnavailable(BasirError.conversionFailed("Server HTTP 401: no")))
        XCTAssertFalse(ErrorLocalizer.isServerUnavailable(URLError(.notConnectedToInternet)))
    }

    func testReviewPageIsSpokenOncePerPage() {
        let page = ReviewPage(page: 8, reasons: ["الصفحة 8، حقل 2: اختلفت القراءة.", "سبب آخر"], more: 1)
        let spoken = page.spoken(arabic: true)
        XCTAssertTrue(spoken.hasPrefix("الصفحة 8: حقل 2"))
        XCTAssertEqual(spoken.components(separatedBy: "الصفحة 8").count, 2)
        XCTAssertTrue(spoken.contains("1 ملاحظات أخرى"))
    }

    func testBackoffRespectsRetryAfterAndRemainsBounded() {
        XCTAssertEqual(ReadyResultRetry.delay(attempt: 0, retryAfter: nil), 2)
        XCTAssertEqual(ReadyResultRetry.delay(attempt: 2, retryAfter: nil), 8)
        XCTAssertEqual(ReadyResultRetry.delay(attempt: 0, retryAfter: 9), 9)
        XCTAssertEqual(ReadyResultRetry.delay(attempt: 100, retryAfter: 1000), 30)
    }

    func testOptimizationIsOptInAndOldSavedOptionsStillDecode() throws {
        let options = ConversionOptions(operation: .convert, outputMode: .full,
                                        targetLanguage: nil, embedVisuals: true,
                                        includeMath: false, interfaceLanguage: .arabic)
        XCTAssertFalse(options.encodedMode.contains("pdf_optimize"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(options)) as? [String: Any])
        object.removeValue(forKey: "optimizePDF")
        let older = try JSONDecoder().decode(ConversionOptions.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(older.optimizePDF)
        object["optimizePDF"] = true
        let selected = try JSONDecoder().decode(ConversionOptions.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(selected.encodedMode.contains("|pdf_optimize"))
    }

    @MainActor
    func testOptimizationDefaultsOffAndPersistsExplicitChoice() throws {
        let name = "ReadyResultRetryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertFalse(settings.optimizePDF)
        settings.optimizePDF = true
        settings.save(defaults: defaults)
        XCTAssertTrue(SettingsStore(defaults: defaults).optimizePDF)
    }
}
