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
