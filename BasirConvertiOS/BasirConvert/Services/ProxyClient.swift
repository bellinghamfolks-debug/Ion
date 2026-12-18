import Foundation

struct BasirServerStatus: Sendable {
    let apiVersion: String
    let apiContract: String
    let capabilities: Set<String>
    let latencyMilliseconds: Int
    let authenticated: Bool
}

actor ProxyClient {
    private struct JobCreationRequest: Encodable {
        let filename: String
        let contentType: String
        let contentLength: Int64
        let sourceSHA256: String
        let operation: String
        let mode: String
        let targetLanguage: String
        let interfaceLanguage: String
        let pageSelection: String
        let outputName: String?
        let preferredModel: String
        /// Only for translations; omitted otherwise.
        let translation: TranslationPreferences.Payload?
        /// Only for video jobs: the length the iPhone measured.
        var mediaSeconds: Int? = nil
        /// Only for video summaries: how long, in what form, about what.
        var summaryOptions: VideoSummaryOptions? = nil

        enum CodingKeys: String, CodingKey {
            case filename
            case contentType = "content_type"
            case contentLength = "content_length"
            case sourceSHA256 = "source_sha256"
            case operation, mode
            case targetLanguage = "target_language"
            case interfaceLanguage = "interface_language"
            case pageSelection = "page_selection"
            case outputName = "output_name"
            case preferredModel = "preferred_model"
            case translation
            case mediaSeconds = "media_seconds"
            case summaryOptions = "summary_options"
        }
    }

    private struct JobCreationResponse: Decodable {
        let jobID: String
        let uploadURL: URL?
        let uploadMethod: String?
        let uploadHeaders: [String: String]?
        let resume: Bool

        enum CodingKeys: String, CodingKey {
            case jobID = "job_id"
            case uploadURL = "upload_url"
            case uploadMethod = "upload_method"
            case uploadHeaders = "upload_headers"
            case resume
        }

        init(readyJobID: String) {
            jobID = readyJobID
            uploadURL = nil; uploadMethod = nil; uploadHeaders = nil; resume = true
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            jobID = try values.decode(String.self, forKey: .jobID)
            uploadURL = try values.decodeIfPresent(URL.self, forKey: .uploadURL)
            uploadMethod = try values.decodeIfPresent(String.self, forKey: .uploadMethod)
            uploadHeaders = try values.decodeIfPresent([String: String].self, forKey: .uploadHeaders)
            resume = try values.decodeIfPresent(Bool.self, forKey: .resume) ?? false
        }
    }

    private struct CommitRequest: Encodable {
        let sourceSHA256: String
        let contentLength: Int64

        enum CodingKeys: String, CodingKey {
            case sourceSHA256 = "source_sha256"
            case contentLength = "content_length"
        }
    }

    private struct QualityMetrics: Decodable {
        var retainedPageNumbers: [Int]? = nil
        var skippedBlankPageNumbers: [Int]? = nil
        var fallbackPageNumbers: [Int]? = nil
        var relaxedLayoutPageNumbers: [Int]? = nil
        var sourcePageAccountingExact: Bool? = nil
        var sourcePageNumberingExact: Bool? = nil
        var sourcePages: Int? = nil
        var expectedRenderedPages: Int? = nil
        var expectedNativeTables: Int? = nil
        var sourceUniqueImages: Int? = nil
        var artifactBytes: Int? = nil
        var artifactMembers: Int? = nil
        var artifactTextCharacters: Int? = nil
        var artifactTables: Int? = nil
        var artifactDrawings: Int? = nil
        var artifactMissingAltText: Int? = nil
        var conversionEngine: String? = nil
        var naturalMarkdownEngine: Bool? = nil
        var parallelWorkers: Int? = nil
        var detailReviewedPages: Int? = nil
        var handwritingReviewedPages: Int? = nil
        var visualReviewedPages: Int? = nil
        var visualsWithoutModelDescription: Int? = nil
        var autoDeepPages: Int? = nil
        var autoEscalatedPages: Int? = nil
        var summaryIncluded: Bool? = nil
        var hybridTextPages: Int? = nil
        var hybridStatus: String? = nil
        var reviewPages: [ReviewPage]? = nil

        enum CodingKeys: String, CodingKey {
            case reviewPages = "review_pages"
            case retainedPageNumbers = "retained_page_numbers"
            case skippedBlankPageNumbers = "skipped_blank_page_numbers"
            case fallbackPageNumbers = "fallback_page_numbers"
            case relaxedLayoutPageNumbers = "relaxed_layout_page_numbers"
            case sourcePageAccountingExact = "source_page_accounting_exact"
            case sourcePageNumberingExact = "source_page_numbering_exact"
            case sourcePages = "source_pages"
            case expectedRenderedPages = "expected_rendered_pages"
            case expectedNativeTables = "expected_native_tables"
            case sourceUniqueImages = "source_unique_images"
            case artifactBytes = "artifact_bytes"
            case artifactMembers = "artifact_members"
            case artifactTextCharacters = "artifact_text_characters"
            case artifactTables = "artifact_tables"
            case artifactDrawings = "artifact_drawings"
            case artifactMissingAltText = "artifact_missing_alt_text"
            case conversionEngine = "conversion_engine"
            case naturalMarkdownEngine = "natural_markdown_engine"
            case parallelWorkers = "parallel_workers"
            case detailReviewedPages = "detail_reviewed_pages"
            case handwritingReviewedPages = "handwriting_reviewed_pages"
            case visualReviewedPages = "visual_reviewed_pages"
            case visualsWithoutModelDescription = "visuals_without_model_description"
            case autoDeepPages = "auto_deep_pages"
            case autoEscalatedPages = "auto_escalated_pages"
            case summaryIncluded = "summary_included"
            case hybridTextPages = "hybrid_text_pages"
            case hybridStatus = "hybrid_status"
        }

        var isNaturalMarkdownEngine: Bool {
            naturalMarkdownEngine == true
                || conversionEngine?.lowercased().hasPrefix("natural_markdown") == true
        }
    }

    private struct JobStatusResponse: Decodable {
        let status: String
        let current: Int
        let total: Int
        let succeeded: Int
        let detail: String?
        let error: String?
        let failedItems: [Int]
        let skippedBlankItems: [Int]
        let qualityStatus: String?
        let qualityScore: Double?
        let qualityWarnings: [String]
        let qualityMetrics: QualityMetrics?
        let requestedModel: String?
        let executedModel: String?
        let resultURL: String?

        enum CodingKeys: String, CodingKey {
            case status, current, total, succeeded, detail, error
            case failedItems = "failed_items"
            case skippedBlankItems = "skipped_blank_items"
            case qualityStatus = "quality_status"
            case qualityScore = "quality_score"
            case qualityWarnings = "quality_warnings"
            case qualityMetrics = "quality_metrics"
            case requestedModel = "requested_model"
            case executedModel = "executed_model"
            case resultURL = "result_url"
        }
    }

    private static let maximumResponseBytes = 250 * 1024 * 1024
    /// The app's own version, as the person sees it in About.
    static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    private static let retryableCodes = Set([408, 425, 429, 500, 502, 503, 504])
    private let configuration: ServerConfiguration
    private let session: URLSession

    init(configuration: ServerConfiguration) {
        self.configuration = configuration
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 900
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpMaximumConnectionsPerHost = 2
        session = URLSession(configuration: config)
    }

    func testConnection() async throws -> BasirServerStatus {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/health"))
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let start = ContinuousClock.now
        let (data, response) = try await session.data(for: request)
        let elapsed = start.duration(to: .now)
        guard let http = response as? HTTPURLResponse else {
            throw BasirError.invalidResponse("Missing health response.")
        }
        try Self.validateHTTP(http, data: data)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let version = (json?["api_version"] as? String)
            ?? http.value(forHTTPHeaderField: "X-Basir-API-Version")
            ?? "unknown"
        let contract = (json?["api_contract"] as? String)
            ?? http.value(forHTTPHeaderField: "X-Basir-API-Contract")
            ?? ""
        let list = (json?["capabilities"] as? [String])
            ?? http.value(forHTTPHeaderField: "X-Basir-Capabilities")?
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            ?? []
        let components = elapsed.components
        let milliseconds = max(0, Int(components.seconds * 1_000)
            + Int(components.attoseconds / 1_000_000_000_000_000))
        return BasirServerStatus(
            apiVersion: version,
            apiContract: contract,
            capabilities: Set(list.map { $0.lowercased() }),
            latencyMilliseconds: milliseconds,
            authenticated: true
        )
    }

    func convert(
        sourceURL: URL,
        outputURL: URL,
        options: ConversionOptions,
        requestID: String,
        progress: @escaping @Sendable (ConversionProgress) -> Void,
        logger: DiagnosticLogger,
        serverJobCreated: (@Sendable (String) -> Void)? = nil,
        readyJobID: String? = nil
    ) async throws -> ConversionOutcome {
        let serverStatus = try await testConnection()
        guard BasirAPIContract.accepts(
            apiContract: serverStatus.apiContract,
            capabilities: serverStatus.capabilities
        ) else {
            throw BasirError.invalidResponse("The server needs an update before it can accept this file.")
        }

        let base = try secureBaseURL()
        let stableRequestID = requestID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard stableRequestID.count >= 8 else {
            throw BasirError.invalidResponse("The local task identifier is invalid.")
        }
        let created: JobCreationResponse
        var expectedSourcePages = 0
        if let readyJobID {
            guard readyJobID.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil else {
                throw BasirError.invalidResponse("Invalid ready result identifier.")
            }
            // Read-only recovery: never create, upload or commit another task.
            created = JobCreationResponse(readyJobID: readyJobID)
            serverJobCreated?(readyJobID)
        } else {
        let checksum = try DocumentInspector.sha256(sourceURL)
        let sourceSize = Int64((try? sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let sourceDocumentPages: Int = {
            guard sourceURL.pathExtension.lowercased() == "pdf",
                  let metadata = try? DocumentInspector.inspect(sourceURL, includeChecksum: false),
                  let total = metadata.itemCount, total > 0 else { return 0 }
            return total
        }()
        let normalizedPageSelection = PageSelectionNormalizer.normalize(options.pageSelection)
        expectedSourcePages = {
            guard sourceDocumentPages > 0 else { return 0 }
            return (try? PageSelectionParser.pages(from: normalizedPageSelection, total: sourceDocumentPages).count)
                ?? sourceDocumentPages
        }()
        logger.record("QUALITY sourcePages=\(sourceDocumentPages) selectedPages=\(expectedSourcePages) selection=\(options.pageSelection.isEmpty ? "all" : options.pageSelection) normalizedSelection=\(normalizedPageSelection)")
        let creation = JobCreationRequest(
            filename: sourceURL.lastPathComponent,
            contentType: FileAccess.mimeType(for: sourceURL),
            contentLength: sourceSize,
            sourceSHA256: checksum,
            operation: options.operation.rawValue,
            mode: options.encodedMode,
            targetLanguage: options.targetLanguage?.code ?? "",
            interfaceLanguage: options.interfaceLanguage.rawValue,
            pageSelection: normalizedPageSelection,
            outputName: options.outputName,
            preferredModel: options.effectivePreferredModel,
            translation: options.operation == .translate ? (options.translation ?? .standard).payload : nil
        )

        var createRequest = URLRequest(url: base.appendingPathComponent("/api/jobs"))
        createRequest.httpMethod = "POST"
        createRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        createRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        createRequest.httpBody = try JSONEncoder().encode(creation)
        applyServerHeaders(to: &createRequest, requestID: stableRequestID)
        progress(.init(current: 0, total: 0, stage: .preparing, detail: sourceURL.lastPathComponent))

        try Task.checkCancellation()
        let (creationData, creationResponse) = try await retryingData(request: createRequest)
        try Self.validateHTTP(creationResponse, data: creationData)
        do {
            created = try JSONDecoder().decode(JobCreationResponse.self, from: creationData)
        } catch {
            throw BasirError.invalidResponse("The server did not return valid upload details.")
        }
        guard !created.jobID.isEmpty else {
            throw BasirError.invalidResponse("The server returned an invalid task identifier.")
        }
        serverJobCreated?(created.jobID)
        try Task.checkCancellation()
        if !created.resume {
            guard let uploadURL = created.uploadURL, uploadURL.scheme?.lowercased() == "https" else {
                throw BasirError.invalidResponse("The server returned unsafe upload details.")
            }
            logger.record("job ready requestID=\(stableRequestID) apiJob=\(created.jobID) resumed=false requestedModel=\(options.effectivePreferredModel)")
            progress(.init(current: 0, total: 0, stage: .uploading, detail: sourceURL.lastPathComponent,
                           transferredBytes: 0, totalBytes: sourceSize))
            try await uploadInChunks(
                sourceURL: sourceURL,
                created: created,
                uploadURL: uploadURL,
                totalBytes: sourceSize
            ) { sent in
                progress(.init(current: 0, total: 0, stage: .uploading, detail: sourceURL.lastPathComponent,
                               transferredBytes: sent, totalBytes: sourceSize))
            }

            try Task.checkCancellation()
            var commit = URLRequest(url: base.appendingPathComponent("/api/jobs/\(created.jobID)/commit"))
            commit.httpMethod = "POST"
            commit.setValue("application/json", forHTTPHeaderField: "Content-Type")
            commit.setValue("application/json", forHTTPHeaderField: "Accept")
            commit.httpBody = try JSONEncoder().encode(
                CommitRequest(sourceSHA256: checksum, contentLength: sourceSize)
            )
            applyServerHeaders(to: &commit, requestID: stableRequestID)
            let (commitData, commitResponse) = try await retryingData(request: commit)
            try Self.validateHTTP(commitResponse, data: commitData)
        } else {
            logger.record("job ready requestID=\(stableRequestID) apiJob=\(created.jobID) resumed=true requestedModel=\(options.effectivePreferredModel)")
            progress(.init(current: 0, total: 0, stage: .processing, detail: "Resuming server task"))
        }

        }

        // Pre-arm while the app is active, after upload/commit. iOS receives
        // the actual result on this one request even when Basir is suspended.
        try Task.checkCancellation()
        var readyTransfer = URLRequest(url: Self.resultURL(base: base, jobID: created.jobID))
        applyServerHeaders(to: &readyTransfer, requestID: stableRequestID)
        readyTransfer.allowsCellularAccess = !UserDefaults.standard.bool(forKey: "network_wifi_only")
        readyTransfer.allowsConstrainedNetworkAccess = UserDefaults.standard.bool(forKey: "network_allow_low_data")
        BackgroundResultInbox.shared.arm(readyTransfer)
        var resultPath: String?
        var outcome = ConversionOutcome.complete
        var completed = false
        var naturalEngineResult = false
        var validatedExpectedTables = 0
        var validatedExpectedImages = 0
        var lastServerProgress: ConversionProgress?
        for _ in 0..<10_800 {
            try Task.checkCancellation()
            var statusRequest = URLRequest(url: base.appendingPathComponent("/api/jobs/\(created.jobID)"))
            statusRequest.httpMethod = "GET"
            applyServerHeaders(to: &statusRequest, requestID: stableRequestID)
            let (statusData, statusResponse) = try await retryingData(request: statusRequest)
            try Self.validateHTTP(statusResponse, data: statusData)
            let status: JobStatusResponse
            do {
                status = try JSONDecoder().decode(JobStatusResponse.self, from: statusData)
            } catch {
                throw BasirError.invalidResponse("The server returned an invalid task status.")
            }
            let qualityStatus = status.qualityStatus?.lowercased()
            let qualityScore = status.qualityScore
            let qualityWarnings = status.qualityWarnings
            let qualityMetrics = status.qualityMetrics ?? QualityMetrics()
            let state = status.status.lowercased()
            let current = status.current
            let total = status.total
            let succeeded = status.succeeded
            let failedItems = status.failedItems
            let skippedItems = status.skippedBlankItems
            let serverProgress = ConversionProgress(
                current: current, total: total, stage: .processing,
                detail: status.detail,
                succeeded: succeeded, failed: failedItems.count, skipped: skippedItems.count
            )
            if serverProgress != lastServerProgress {
                lastServerProgress = serverProgress
                progress(serverProgress)
            }
            if ["completed", "complete", "done", "succeeded", "partial"].contains(state) {
                let terminalQuality = qualityStatus ?? "unavailable"
                var advisoryWarnings = qualityWarnings
                if qualityStatus == nil { advisoryWarnings.append("quality_report_unavailable") }
                // Findings for review are listed in the report itself (one
                // line per page); a general "needs review" line only repeated them.
                let retainedNumbers = qualityMetrics.retainedPageNumbers ?? []
                let skippedNumbers = qualityMetrics.skippedBlankPageNumbers ?? skippedItems
                let fallbackNumbers = qualityMetrics.fallbackPageNumbers ?? failedItems
                let relaxedNumbers = qualityMetrics.relaxedLayoutPageNumbers ?? []
                let accountingExact = qualityMetrics.sourcePageAccountingExact
                let numberingExact = qualityMetrics.sourcePageNumberingExact
                let isNaturalEngine = qualityMetrics.isNaturalMarkdownEngine
                logger.record("QUALITY terminal status=\(terminalQuality) score=\(qualityScore ?? -1) warnings=\(qualityWarnings.joined(separator: ",")) engine=\(qualityMetrics.conversionEngine ?? "legacy") natural=\(isNaturalEngine)")
                logger.record("QUALITY pages retained=\(retainedNumbers) skippedBlank=\(skippedNumbers) fallback=\(fallbackNumbers) relaxedLayout=\(relaxedNumbers) accountingExact=\(accountingExact.map(String.init) ?? "nil") numberingExact=\(numberingExact.map(String.init) ?? "nil")")
                validatedExpectedTables = 0
                validatedExpectedImages = 0
                let artifactText = qualityMetrics.artifactTextCharacters ?? 0
                let artifactTables = qualityMetrics.artifactTables ?? 0
                let artifactDrawings = qualityMetrics.artifactDrawings ?? 0
                let artifactMissingAlt = qualityMetrics.artifactMissingAltText ?? -1
                resultPath = status.resultURL
                let requestedModel = status.requestedModel ?? options.effectivePreferredModel
                let executedModel = status.executedModel
                logger.record("job model requestID=\(stableRequestID) requested=\(requestedModel) executed=\(executedModel ?? "unknown") workers=\(qualityMetrics.parallelWorkers ?? 0) detailReviews=\(qualityMetrics.detailReviewedPages ?? 0) handwritingReviews=\(qualityMetrics.handwritingReviewedPages ?? 0) visualReviews=\(qualityMetrics.visualReviewedPages ?? 0)")
                let quality = QualityReport(
                    score: qualityScore,
                    warnings: advisoryWarnings,
                    sourcePages: qualityMetrics.sourcePages ?? (expectedSourcePages > 0 ? expectedSourcePages : nil),
                    retainedPages: retainedNumbers.isEmpty ? succeeded : retainedNumbers.count,
                    skippedBlankPages: skippedNumbers.count,
                    fallbackPages: fallbackNumbers.count,
                    tables: artifactTables,
                    images: artifactDrawings,
                    imagesMissingDescription: max(0, artifactMissingAlt),
                    textCharacters: artifactText,
                    // Set only after the downloaded package passes verifyAndMove below.
                    wordPackageVerified: false,
                    deepReadPages: qualityMetrics.autoDeepPages,
                    escalatedPages: qualityMetrics.autoEscalatedPages,
                    summaryIncluded: qualityMetrics.summaryIncluded,
                    hybridTextPages: qualityMetrics.hybridTextPages,
                    hybridStatus: qualityMetrics.hybridStatus,
                    retainedPageNumbers: retainedNumbers,
                    skippedPageNumbers: skippedNumbers,
                    fallbackPageNumbers: fallbackNumbers,
                    simplifiedPageNumbers: relaxedNumbers,
                    pageAccountingVerified: accountingExact,
                    pageNumberingVerified: numberingExact,
                    artifactBytes: qualityMetrics.artifactBytes,
                    reviewPages: qualityMetrics.reviewPages
                )
                outcome = ConversionOutcome(
                    succeededItems: succeeded,
                    failedItems: failedItems,
                    skippedBlankItems: skippedItems,
                    requestedModel: requestedModel,
                    executedModel: executedModel,
                    quality: quality
                )
                naturalEngineResult = isNaturalEngine
                completed = true
                break
            }
            if ["failed", "cancelled", "canceled"].contains(state) {
                throw BasirError.conversionFailed(
                    status.error ?? "The server could not complete this task."
                )
            }
            try await Task.sleep(nanoseconds: 2_000_000_000)
        }
        guard completed else {
            throw BasirError.conversionFailed("The server did not finish the task within the allowed time.")
        }

        let resultURL: URL
        if let resultPath, let absolute = URL(string: resultPath), absolute.scheme == "https" {
            resultURL = absolute
        } else {
            resultURL = Self.resultURL(base: base, jobID: created.jobID)
        }
        var download = URLRequest(url: resultURL)
        download.httpMethod = "GET"
        download.setValue("application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                          forHTTPHeaderField: "Accept")
        if resultURL.host == base.host {
            applyServerHeaders(to: &download, requestID: stableRequestID)
        }
        progress(.init(current: 0, total: 0, stage: .downloading, detail: nil))
        let expectedResultPages = naturalEngineResult
            ? 0 : max(0, expectedSourcePages - outcome.skippedBlankItems.count)
        let packageVerified: Bool
        do {
            packageVerified = try await downloadReadyResult(
                request: download, jobID: created.jobID, outputURL: outputURL,
                expectedPages: expectedResultPages, expectedTables: validatedExpectedTables,
                expectedImages: validatedExpectedImages, progress: progress, logger: logger)
        } catch is CancellationError { throw CancellationError() }
        catch {
            if let url = error as? URLError, url.code == .cancelled { throw CancellationError() }
            throw ReadyResultDownloadError(jobID: created.jobID, cause: error)
        }
        logger.record("job completed requestID=\(stableRequestID) naturalEngine=\(naturalEngineResult)")
        progress(.init(current: 1, total: 1, stage: .done, detail: nil))
        var verifiedQuality = outcome.quality
        verifiedQuality?.wordPackageVerified = packageVerified
        if !packageVerified { verifiedQuality?.warnings.append("artifact_integrity_needs_review") }
        return ConversionOutcome(
            succeededItems: outcome.succeededItems,
            failedItems: outcome.failedItems,
            skippedBlankItems: outcome.skippedBlankItems,
            requestedModel: outcome.requestedModel,
            executedModel: outcome.executedModel,
            quality: verifiedQuality
        )
    }

    private func uploadInChunks(
        sourceURL: URL,
        created: JobCreationResponse,
        uploadURL: URL,
        totalBytes: Int64,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        guard totalBytes > 0 else { throw BasirError.emptyDocument }
        guard (created.uploadMethod?.uppercased() ?? "PUT") == "PUT" else {
            throw BasirError.invalidResponse("The server returned an unsupported upload method.")
        }
        let chunkSize = 8 * 1024 * 1024
        let input = try FileHandle(forReadingFrom: sourceURL)
        defer { try? input.close() }
        var offset: Int64 = 0

        while offset < totalBytes {
            try Task.checkCancellation()
            try input.seek(toOffset: UInt64(offset))
            guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else {
                throw BasirError.invalidResponse("The source file ended before upload completed.")
            }
            let chunkOffset = offset
            let end = chunkOffset + Int64(chunk.count) - 1
            let chunkURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("BasirUploadChunk-\(UUID().uuidString)")
            try chunk.write(to: chunkURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            defer { try? FileManager.default.removeItem(at: chunkURL) }

            var request = URLRequest(url: uploadURL)
            request.httpMethod = "PUT"
            request.timeoutInterval = 24 * 60 * 60
            request.setValue(FileAccess.mimeType(for: sourceURL), forHTTPHeaderField: "Content-Type")
            request.setValue(String(chunk.count), forHTTPHeaderField: "Content-Length")
            request.setValue("bytes \(chunkOffset)-\(end)/\(totalBytes)", forHTTPHeaderField: "Content-Range")
            created.uploadHeaders?.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }

            let (data, response) = try await retryingBackgroundUpload(
                request: request,
                fileURL: chunkURL
            ) { sent, _ in
                progress(min(totalBytes, chunkOffset + sent))
            }
            let isFinalChunk = end + 1 == totalBytes
            if isFinalChunk {
                try Self.validateHTTP(response, data: data)
            } else if response.statusCode != 308 {
                throw Self.httpError(response, data: data)
            }
            offset = end + 1
            progress(offset)
        }
    }

    private func retryingBackgroundUpload(
        request: URLRequest,
        fileURL: URL,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (Data, HTTPURLResponse) {
        var lastError: Error?
        for attempt in 0..<4 {
            try Task.checkCancellation()
            do {
                let result = try await BackgroundTransferCoordinator.shared.upload(
                    request: request,
                    fromFile: fileURL,
                    progress: progress
                )
                if Self.retryableCodes.contains(result.1.statusCode), attempt < 3 {
                    lastError = Self.httpError(result.1, data: result.0)
                    try await Self.wait(attempt: attempt, response: result.1)
                    continue
                }
                return result
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                guard attempt < 3, Self.isRetryable(error) else { throw error }
                try await Self.wait(attempt: attempt, response: nil)
            }
        }
        throw lastError ?? BasirError.conversionFailed("Upload failed after retries.")
    }

    struct PushRegistrationBody: Encodable, Sendable {
        let clientJobID: String
        let deviceToken: String?
        let liveActivityToken: String?
        let environment: String
        let language: String

        enum CodingKeys: String, CodingKey {
            case clientJobID = "client_job_id"
            case deviceToken = "device_token"
            case liveActivityToken = "live_activity_token"
            case environment, language
        }
    }

    private struct PushRegistrationResponse: Decodable {
        let pushEnabled: Bool
        enum CodingKeys: String, CodingKey { case pushEnabled = "push_enabled" }
    }

    /// Sends push tokens for a server job. Returns whether the server has
    /// push delivery enabled.
    func registerPush(serverJobID: String, body: PushRegistrationBody) async throws -> Bool {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(serverJobID)/push"))
        request.httpMethod = "PUT"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return (try? JSONDecoder().decode(PushRegistrationResponse.self, from: data).pushEnabled) ?? false
    }

    /// Asks the server to stop the task created with this request ID. The
    /// server identifies the task from the same key the app used to create
    /// it, so this works even if the app never learned the server job id.
    /// A quick status read for JobWatcher (GET /api/jobs/{id}).
    nonisolated func statusRequest(serverJobID: String) throws -> URLRequest {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(serverJobID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        return request
    }

    /// The long request iOS holds open for JobWatcher: the server answers
    /// when the task ends, or (until=step) at its next quarter.
    nonisolated func waitRequest(serverJobID: String, after: Int, until: String, maxSeconds: Int) throws -> URLRequest {
        let base = try secureBaseURL()
        guard var components = URLComponents(url: base.appendingPathComponent("/api/jobs/\(serverJobID)/wait"),
                                             resolvingAgainstBaseURL: false) else {
            throw BasirError.invalidServerURL
        }
        components.queryItems = [
            URLQueryItem(name: "after", value: String(max(0, min(100, after)))),
            URLQueryItem(name: "until", value: until),
            URLQueryItem(name: "max", value: String(maxSeconds)),
        ]
        guard let url = components.url else { throw BasirError.invalidServerURL }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        return request
    }

    func cancelServerTask(requestID: String) async throws -> ServerCancellation {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/cancel"))
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        if response.statusCode == 404 { return .neverReachedServer }
        try Self.validateHTTP(response, data: data)
        struct Body: Decodable {
            let status: String
            let alreadyFinished: Bool?
            enum CodingKeys: String, CodingKey {
                case status
                case alreadyFinished = "already_finished"
            }
        }
        let body = try JSONDecoder().decode(Body.self, from: data)
        if body.alreadyFinished == true { return .alreadyFinished }
        guard ["cancelled", "canceled"].contains(body.status.lowercased()) else {
            throw BasirError.invalidResponse("The server did not confirm the cancellation.")
        }
        return .cancelled
    }

    /// Removes the server's copy of a finished task (its source and result).
    func deleteServerTask(requestID: String) async throws {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs"))
        request.httpMethod = "DELETE"
        request.timeoutInterval = 20
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        if response.statusCode == 404 { return }
        try Self.validateHTTP(response, data: data)
    }

    /// Asks about a document (POST /api/assist). The body is already JSON;
    /// the answer comes back as JSON for DocumentAssistant to decode.
    func assist(body: Data) async throws -> Data {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/assist"))
        request.httpMethod = "POST"
        // A long document can take the model a while before the first byte.
        request.timeoutInterval = 150
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return data
    }

    private func retryingData(request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var lastError: Error?
        for attempt in 0..<4 {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw BasirError.invalidResponse("Missing HTTP response.")
                }
                if Self.retryableCodes.contains(http.statusCode), attempt < 3 {
                    lastError = Self.httpError(http, data: data)
                    try await Self.wait(attempt: attempt, response: http)
                    continue
                }
                return (data, http)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                guard attempt < 3, Self.isRetryable(error) else { throw error }
                try await Self.wait(attempt: attempt, response: nil)
            }
        }
        throw lastError ?? BasirError.conversionFailed("Request failed after retries.")
    }

    func sendActivity(_ events: [[String: String]]) async throws -> Int {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("api/activity"))
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        request.httpBody = try JSONSerialization.data(withJSONObject: ["events": events])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BasirError.invalidResponse("Invalid activity response") }
        try Self.validateHTTP(http, data: data)
        let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return max(0, min(events.count, body?["accepted"] as? Int ?? 0))
    }

    private nonisolated func secureBaseURL() throws -> URL {
        guard let secure = configuration.secureBaseURL else { throw BasirError.invalidServerURL }
        var value = secure.absoluteString
        while value.hasSuffix("/") { value.removeLast() }
        guard let result = URL(string: value), result.scheme?.lowercased() == "https" else {
            throw BasirError.invalidServerURL
        }
        return result
    }

    private nonisolated func applyServerHeaders(to request: inout URLRequest, requestID: String) {
        for (key, value) in AppActivity.headers() { request.setValue(value, forHTTPHeaderField: key) }
        request.setValue("Basir-iOS/\(Self.appVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue(requestID, forHTTPHeaderField: "X-Request-ID")
        request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
        request.setValue(Self.appVersion, forHTTPHeaderField: "X-Basir-Client-Version")
        request.setValue(configuration.clientToken, forHTTPHeaderField: "X-Basir-Client-Token")
    }

    /// Settings › "Download a smaller copy": on unless turned off.
    static var prefersCompactResult: Bool {
        UserDefaults.standard.object(forKey: "prefer_compact_result") as? Bool ?? true
    }

    /// The result's address; asks for the smaller copy when preferred (the
    /// server answers with the original when there is none).
    static func resultURL(base: URL, jobID: String, compact: Bool = prefersCompactResult) -> URL {
        let url = base.appendingPathComponent("/api/jobs/\(jobID)/result")
        guard compact, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.queryItems = [URLQueryItem(name: "variant", value: "compact")]
        return parts.url ?? url
    }

    private func downloadReadyResult(
        request: URLRequest, jobID: String, outputURL: URL,
        expectedPages: Int, expectedTables: Int, expectedImages: Int,
        progress: @escaping @Sendable (ConversionProgress) -> Void, logger: DiagnosticLogger
    ) async throws -> Bool {
        // The conversion is finished: never compete with a second copy of the
        // same large result. A completed receipt is still used below.
        if BackgroundResultInbox.shared.readyResult(for: request) == nil, let url = request.url {
            BackgroundResultInbox.shared.cancel(resultURL: url)
        }
        let attempts = ReadyResultRetry.maximumAttempts
        var attempt = 0
        var compactWaits = 0
        while attempt < attempts {
            defer { attempt += 1 }
            try Task.checkCancellation()
            var response: HTTPURLResponse?
            do {
                let reportBytes: @Sendable (Int64, Int64) -> Void = { bytes, total in
                    progress(.init(current: 0, total: 0, stage: .downloading, detail: nil,
                                   transferredBytes: bytes, totalBytes: total))
                }
                let cached = BackgroundResultInbox.shared.readyResult(for: request)
                try Task.checkCancellation()
                let (temporary, received): (URL, HTTPURLResponse)
                logger.record("RESULT_DOWNLOAD_START apiJob=\(jobID) attempt=\(attempt + 1) source=\(cached == nil ? "network" : "background_receipt")")
                if let cached { (temporary, received) = cached }
                else {
                    (temporary, received) = try await BackgroundTransferCoordinator.shared.download(
                        request: request, progress: reportBytes,
                        note: { [logger] in logger.record("RESULT_TRANSFER apiJob=\(jobID) \($0)") })
                }
                defer { if !Task.isCancelled { try? FileManager.default.removeItem(at: temporary) } }
                response = received
                try Task.checkCancellation()
                if received.statusCode == 202 {
                    // The smaller copy is still being made (a few minutes at
                    // most); waiting does not use up a download attempt.
                    compactWaits += 1
                    let delay = Self.retryAfter(received) ?? 15
                    logger.record("RESULT_COMPACT_PENDING apiJob=\(jobID) wait=\(compactWaits) delay=\(delay)")
                    if compactWaits <= ReadyResultRetry.maximumCompactWaits {
                        progress(.init(current: 0, total: 0, stage: .downloading, detail: "compact_preparing"))
                        try await Task.sleep(nanoseconds: UInt64(min(60, max(5, delay)) * 1_000_000_000))
                        attempt -= 1
                        continue
                    }
                    throw BasirError.checksumMismatch
                }
                try validateDownloadedHTTP(received, temporary: temporary)
                try validateResultResponse(received)
                let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                logger.record("RESULT_DOWNLOAD_RECEIVED apiJob=\(jobID) http=\(received.statusCode) bytes=\(size) expected=\(ReadyResultRetry.expectedFileBytes(received).map { String($0) } ?? "unknown") contentRange=\(received.value(forHTTPHeaderField: "Content-Range") ?? "none")")
                guard size > 0 else { throw BasirError.checksumMismatch }
                // A resumed (206) or chunked answer carries no whole-file
                // Content-Length; the server's artifact size is authoritative.
                if let expected = ReadyResultRetry.expectedFileBytes(received), expected != Int64(size) {
                    throw BasirError.checksumMismatch
                }
                progress(.init(current: 0, total: 0, stage: .downloading, detail: "result_verifying",
                               transferredBytes: Int64(size), totalBytes: Int64(size)))
                let verified = try verifyAndMove(temporary: temporary, response: received, outputURL: outputURL,
                                         expectedPages: expectedPages, expectedTables: expectedTables,
                                         expectedImages: expectedImages)
                if let url = request.url { BackgroundResultInbox.shared.cancel(resultURL: url) }
                logger.record("RESULT_DOWNLOAD_VERIFIED apiJob=\(jobID) bytes=\(size) packageVerified=\(verified)")
                return verified
            } catch {
                try Task.checkCancellation()
                if let url = request.url { BackgroundResultInbox.shared.cancel(resultURL: url) }
                let retrying = attempt < attempts - 1 && ReadyResultRetry.shouldRetry(error, status: response?.statusCode)
                logger.record("RESULT_DOWNLOAD_ERROR apiJob=\(jobID) attempt=\(attempt + 1)/\(attempts) http=\(response.map { String($0.statusCode) } ?? "none") willRetry=\(retrying) \(DiagnosticLogger.describe(error))")
                guard retrying else { throw error }
                let delay = ReadyResultRetry.delay(attempt: attempt, retryAfter: response.flatMap(Self.retryAfter))
                logger.record("RESULT_DOWNLOAD_RETRY apiJob=\(jobID) attempt=\(attempt + 2) delay=\(delay)")
                progress(.init(current: 0, total: 0, stage: .downloading,
                    detail: "download_retry:\(attempt + 2)"))
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        throw BasirError.checksumMismatch
    }

    private func validateDownloadedHTTP(_ response: HTTPURLResponse, temporary: URL) throws {
        guard (200..<300).contains(response.statusCode) else {
            let data = (try? Data(contentsOf: temporary, options: [.mappedIfSafe])) ?? Data()
            throw Self.httpError(response, data: Data(data.prefix(64 * 1024)))
        }
    }

    private func validateResultResponse(_ response: HTTPURLResponse) throws {
        if let value = response.value(forHTTPHeaderField: "Content-Length"),
           let length = Int64(value), length > Int64(Self.maximumResponseBytes) {
            throw BasirError.conversionFailed("The server response exceeded the safe size limit.")
        }
    }

    private func verifyAndMove(
        temporary: URL, response: HTTPURLResponse, outputURL: URL,
        expectedPages: Int, expectedTables: Int, expectedImages: Int
    ) throws -> Bool {
        var packageVerified = true
        do {
            try DocxValidator.validate(url: temporary, expectedPages: 0, expectedTables: 0, expectedImages: 0)
        } catch {
            let type = response.value(forHTTPHeaderField: "Content-Type")?
                .split(separator: ";").first.map(String.init)?.lowercased() ?? "missing"
            if type.contains("json") || type.hasPrefix("text/") || type == "missing" {
                throw BasirError.invalidServerContentType(type)
            }
            packageVerified = false
        }
        let actualChecksum = try DocumentInspector.sha256(temporary).lowercased()
        if let expected = response.value(forHTTPHeaderField: "X-Content-SHA256")?.lowercased(),
           !expected.isEmpty,
           actualChecksum != expected {
            throw BasirError.checksumMismatch
        }
        try FileAccess.protect(temporary, excludedFromBackup: false)
        if FileManager.default.fileExists(atPath: outputURL.path) {
            _ = try FileManager.default.replaceItemAt(outputURL, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: outputURL)
        }
        return packageVerified
    }

    private static func validateHTTP(_ response: HTTPURLResponse, data: Data) throws {
        guard (200..<300).contains(response.statusCode) else {
            throw httpError(response, data: data)
        }
    }

    private static func httpError(_ response: HTTPURLResponse, data: Data) -> Error {
        if response.statusCode == 401 || response.statusCode == 403 {
            return BasirError.authenticationFailed
        }
        if response.statusCode == 429 {
            return BasirError.rateLimited(retryAfter(response))
        }
        var message = String(data: data.prefix(600), encoding: .utf8) ?? ""
        message = message.replacingOccurrences(of: #"[\r\n]+"#, with: " ", options: .regularExpression)
        return BasirError.conversionFailed("Server HTTP \(response.statusCode): \(message)")
    }

    private static func isRetryable(_ error: Error) -> Bool {
        if let url = error as? URLError {
            return [.cancelled, .timedOut, .networkConnectionLost, .notConnectedToInternet,
                    .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(url.code)
        }
        if let basirError = error as? BasirError, case .rateLimited = basirError {
            return true
        }
        return false
    }

    private static func retryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        if let seconds = TimeInterval(raw) { return max(0, seconds) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss z"
        return formatter.date(from: raw).map { max(0, $0.timeIntervalSinceNow) }
    }

    private static func wait(attempt: Int, response: HTTPURLResponse?) async throws {
        let base = response.flatMap(retryAfter) ?? pow(2, Double(attempt + 1))
        let jitter = Double.random(in: 0.78...1.22)
        let seconds = min(60, max(0.25, base * jitter))
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

}

// MARK: - Summaries (ت1–ت4)

/// Progress of a background summary job.
struct SummaryJobProgress: Equatable, Sendable {
    let status: String
    let current: Int
    let total: Int
    let error: String?

    var isFinished: Bool { ["completed", "partial"].contains(status) }
    var isFailed: Bool { ["failed", "cancelled", "canceled"].contains(status) }
}

extension ProxyClient {
    /// The server answers this when a document is too long to summarize in
    /// one request; the summary then runs as a background job.
    static let summaryUseJob = "summary_use_job"

    /// Summarizes at once (POST /api/summaries). Throws
    /// `BasirError.invalidResponse(summaryUseJob)` for a document that needs
    /// the background path.
    func summarize(body: Data) async throws -> Data {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/summaries"))
        request.httpMethod = "POST"
        // Several parts are read in parallel, then merged: allow the time.
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        if response.statusCode == 413 {
            throw BasirError.invalidResponse(Self.summaryUseJob)
        }
        try Self.validateHTTP(response, data: data)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let summary = object["summary"] else {
            throw BasirError.invalidResponse("The summary could not be read.")
        }
        return try JSONSerialization.data(withJSONObject: summary)
    }

    /// Starts (or resumes, for the same request) a background summary job and
    /// returns its server identifier (ت4). The same request ID always maps to
    /// the same job, so asking again after a restart picks the job back up.
    func startSummaryJob(body: Data, requestID: String, title: String, language: String,
                         choice: String) async throws -> String {
        try await startJSONJob(body: body, requestID: requestID, title: title, language: language, choice: choice,
                               operation: "summarize", mode: "summary", filename: "summary.json")
    }

    func readingPreview(jobID: String, requestID: String) async throws -> ReadingPreview {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(jobID)/reading-preview"))
        request.timeoutInterval = 20
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return try JSONDecoder().decode(ReadingPreview.self, from: data)
    }

    /// The Word file a finished job produced.
    func jobResult(jobID: String, requestID: String) async throws -> Data {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(jobID)/result"))
        request.httpMethod = "GET"
        request.timeoutInterval = 120
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return data
    }

    /// A job whose source is a JSON request built by the app.
    private func startJSONJob(body: Data, requestID: String, title: String, language: String, choice: String,
                              operation: String, mode: String, filename: String) async throws -> String {
        let base = try secureBaseURL()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("basir-\(mode)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent(filename)
        try body.write(to: source, options: .atomic)
        let checksum = try DocumentInspector.sha256(source)
        let creation = JobCreationRequest(
            filename: filename,
            contentType: "application/json",
            contentLength: Int64(body.count),
            sourceSHA256: checksum,
            operation: operation,
            mode: mode,
            targetLanguage: "",
            interfaceLanguage: language == "en" ? "en" : "ar",
            pageSelection: "",
            outputName: String(title.prefix(110)).isEmpty ? nil : String(title.prefix(110)),
            preferredModel: choice,
            translation: nil
        )
        var create = URLRequest(url: base.appendingPathComponent("/api/jobs"))
        create.httpMethod = "POST"
        create.setValue("application/json", forHTTPHeaderField: "Content-Type")
        create.setValue("application/json", forHTTPHeaderField: "Accept")
        create.httpBody = try JSONEncoder().encode(creation)
        applyServerHeaders(to: &create, requestID: requestID)
        let (creationData, creationResponse) = try await retryingData(request: create)
        try Self.validateHTTP(creationResponse, data: creationData)
        guard let created = try? JSONDecoder().decode(JobCreationResponse.self, from: creationData),
              !created.jobID.isEmpty else {
            throw BasirError.invalidResponse("The server did not return valid upload details.")
        }
        if created.resume { return created.jobID }
        guard let uploadURL = created.uploadURL, uploadURL.scheme?.lowercased() == "https" else {
            throw BasirError.invalidResponse("The server returned unsafe upload details.")
        }
        try await uploadInChunks(sourceURL: source, created: created, uploadURL: uploadURL,
                                 totalBytes: Int64(body.count)) { _ in }
        var commit = URLRequest(url: base.appendingPathComponent("/api/jobs/\(created.jobID)/commit"))
        commit.httpMethod = "POST"
        commit.setValue("application/json", forHTTPHeaderField: "Content-Type")
        commit.setValue("application/json", forHTTPHeaderField: "Accept")
        commit.httpBody = try JSONEncoder().encode(CommitRequest(sourceSHA256: checksum,
                                                                 contentLength: Int64(body.count)))
        applyServerHeaders(to: &commit, requestID: requestID)
        let (commitData, commitResponse) = try await retryingData(request: commit)
        try Self.validateHTTP(commitResponse, data: commitData)
        return created.jobID
    }

    func summaryJobProgress(jobID: String, requestID: String) async throws -> SummaryJobProgress {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(jobID)"))
        request.httpMethod = "GET"
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        guard let status = try? JSONDecoder().decode(JobStatusResponse.self, from: data) else {
            throw BasirError.invalidResponse("The server returned an invalid task status.")
        }
        return SummaryJobProgress(status: status.status.lowercased(), current: status.current,
                                  total: status.total, error: status.error)
    }

    /// The structured summary of a finished summary job, or of a conversion
    /// that asked for one.
    func jobSummary(jobID: String, requestID: String) async throws -> Data {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/jobs/\(jobID)/summary"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyServerHeaders(to: &request, requestID: requestID)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return data
    }

    /// The summary as an accessible Word file, written by the server from the
    /// summary itself (no model call, nothing stored) (ت16).
    func summaryDocument(summary: Data, title: String) async throws -> Data {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/summaries/document"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                         forHTTPHeaderField: "Accept")
        guard var object = try JSONSerialization.jsonObject(with: summary) as? [String: Any] else {
            throw BasirError.invalidResponse("The summary could not be read.")
        }
        object = ["summary": object, "title": title]
        request.httpBody = try JSONSerialization.data(withJSONObject: object)
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        return data
    }
}

/// What the server did with a cancellation request.
enum ServerCancellation: Equatable, Sendable {
    /// The server stopped the task; no result will be produced.
    case cancelled
    /// The task finished before the request arrived; its result exists.
    case alreadyFinished
    /// The task never reached the server, so nothing runs there.
    case neverReachedServer
}


extension ProxyClient {
    /// Starts (or resumes, for the same request ID) a video description job:
    /// `source` is the video made small on the iPhone, or the small JSON
    /// request naming a YouTube video. Returns the server job identifier.
    func startVideoJob(source: URL, contentType: String, seconds: Int?, requestID: String, title: String,
                       language: String, mode: String = "video", summaryOptions: VideoSummaryOptions? = nil,
                       uploadProgress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let base = try secureBaseURL()
        let size = Int64((try FileManager.default.attributesOfItem(atPath: source.path)[.size] as? NSNumber)?.int64Value ?? 0)
        guard size > 0 else { throw BasirError.emptyDocument }
        let checksum = try DocumentInspector.sha256(source)
        let name = String(title.prefix(110))
        let creation = JobCreationRequest(
            filename: "video." + source.pathExtension.lowercased(),
            contentType: contentType,
            contentLength: size,
            sourceSHA256: checksum,
            operation: "describe_video",
            // Description, translation or both: the server makes (and is paid for) only what was asked.
            mode: mode,
            targetLanguage: "",
            interfaceLanguage: language == "en" ? "en" : "ar",
            pageSelection: "",
            outputName: name.isEmpty ? nil : name,
            preferredModel: "auto",
            translation: nil,
            mediaSeconds: seconds,
            summaryOptions: summaryOptions
        )
        var create = URLRequest(url: base.appendingPathComponent("/api/jobs"))
        create.httpMethod = "POST"
        create.setValue("application/json", forHTTPHeaderField: "Content-Type")
        create.setValue("application/json", forHTTPHeaderField: "Accept")
        create.httpBody = try JSONEncoder().encode(creation)
        applyServerHeaders(to: &create, requestID: requestID)
        let (creationData, creationResponse) = try await retryingData(request: create)
        try Self.validateHTTP(creationResponse, data: creationData)
        guard let created = try? JSONDecoder().decode(JobCreationResponse.self, from: creationData),
              !created.jobID.isEmpty else {
            throw BasirError.invalidResponse("The server did not return valid upload details.")
        }
        if created.resume { return created.jobID }
        guard let uploadURL = created.uploadURL, uploadURL.scheme?.lowercased() == "https" else {
            throw BasirError.invalidResponse("The server returned unsafe upload details.")
        }
        try await uploadInChunks(sourceURL: source, created: created, uploadURL: uploadURL, totalBytes: size) { sent in
            uploadProgress(Double(sent) / Double(max(1, size)))
        }
        var commit = URLRequest(url: base.appendingPathComponent("/api/jobs/\(created.jobID)/commit"))
        commit.httpMethod = "POST"
        commit.setValue("application/json", forHTTPHeaderField: "Content-Type")
        commit.setValue("application/json", forHTTPHeaderField: "Accept")
        commit.httpBody = try JSONEncoder().encode(CommitRequest(sourceSHA256: checksum, contentLength: size))
        applyServerHeaders(to: &commit, requestID: requestID)
        let (commitData, commitResponse) = try await retryingData(request: commit)
        try Self.validateHTTP(commitResponse, data: commitData)
        return created.jobID
    }

    /// Writes a video's summary again in another form, from the notes kept
    /// on the phone: nothing is watched again, so it takes seconds.
    func summarizeVideo(description: VideoDescription, options: VideoSummaryOptions) async throws -> VideoSummary {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/videos/summarize"))
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let body: [String: Any] = [
            "description": try JSONSerialization.jsonObject(with: description.encoded()),
            "options": try JSONSerialization.jsonObject(with: JSONEncoder().encode(options)),
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        struct Reply: Decodable { let digest: VideoSummary }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let reply = try? decoder.decode(Reply.self, from: data) else {
            throw BasirError.invalidResponse("The summary could not be read.")
        }
        return reply.digest
    }

    struct VideoAnswer: Decodable, Sendable {
        let answer: String
        let times: [Int]
        let watched: Bool
    }

    /// Asks a described video a question. The description goes with the
    /// question, so this works after the server copy of the job is deleted.
    func askVideo(question: String, language: String, description: VideoDescription, youtubeURL: String?,
                  jobID: String?) async throws -> VideoAnswer {
        let base = try secureBaseURL()
        var request = URLRequest(url: base.appendingPathComponent("/api/videos/ask"))
        request.httpMethod = "POST"
        // Watching part of the video again can take a minute.
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var body: [String: Any] = [
            "question": question,
            "language": language == "en" ? "en" : "ar",
            "description": try JSONSerialization.jsonObject(with: description.encoded()),
        ]
        if let youtubeURL { body["youtube_url"] = youtubeURL }
        if let jobID { body["job_id"] = jobID }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        applyServerHeaders(to: &request, requestID: UUID().uuidString)
        let (data, response) = try await retryingData(request: request)
        try Self.validateHTTP(response, data: data)
        guard let answer = try? JSONDecoder().decode(VideoAnswer.self, from: data) else {
            throw BasirError.invalidResponse("The answer could not be read.")
        }
        return answer
    }
}
