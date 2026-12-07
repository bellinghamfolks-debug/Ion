import CryptoKit
import Foundation
import UIKit

final class BackgroundTransferCoordinator: NSObject, @unchecked Sendable {
    static let shared = BackgroundTransferCoordinator()
    static let sessionIdentifier = "com.basir.convert.ios.transfers"

    private struct DownloadStagingError: Error {
        let underlying: Error
    }

    private struct State {
        var data = Data()
        var downloadedURL: URL?
        var stagingError: Error?
        var resumeKey: String?
        let continuation: CheckedContinuation<(URL?, Data, HTTPURLResponse), Error>
        let progress: @Sendable (Int64, Int64) -> Void
    }

    private let lock = NSLock()
    private var states: [Int: State] = [:]
    private var backgroundCompletionHandler: (() -> Void)?
    /// iOS resume data for interrupted background result downloads, keyed by
    /// result URL. The next attempt continues from the bytes already received.
    private var resumeData: [String: Data] = [:]

    /// A partially received result survives an interrupted direct download.
    /// The next attempt asks only for the missing bytes (Range + If-Range), so
    /// a large result is never restarted from zero after a lock or a lost
    /// connection. The server answers 200 with the whole file whenever the
    /// stored ETag no longer matches, and the partial file is then replaced.
    struct PartialMeta: Codable, Equatable {
        let etag: String
        let total: Int64
    }

    static func partialKey(for url: URL) -> String {
        let identity = BackgroundResultInbox.transferKey(url)
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Range header for a stored partial, or nil when it cannot be resumed.
    static func resumeRange(meta: PartialMeta?, partialBytes: Int64) -> (range: String, ifRange: String)? {
        guard let meta, !meta.etag.isEmpty, meta.total > 0,
              partialBytes > 0, partialBytes < meta.total else { return nil }
        return ("bytes=\(partialBytes)-", meta.etag)
    }

    /// True only for a 206 that continues exactly where the partial ends.
    static func continuesPartial(_ response: HTTPURLResponse, from offset: Int64, meta: PartialMeta?) -> Bool {
        guard offset > 0, response.statusCode == 206, let meta,
              response.value(forHTTPHeaderField: "ETag") == meta.etag,
              let range = response.value(forHTTPHeaderField: "Content-Range") else { return false }
        return range.hasPrefix("bytes \(offset)-") && range.hasSuffix("/\(meta.total)")
    }

    private func partialFiles(for request: URLRequest) -> (data: URL, meta: URL)? {
        guard let url = request.url,
              let base = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true) else { return nil }
        let directory = base.appendingPathComponent("Basir Transfers/Partial", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch { return nil }
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: directory.path)
        let name = Self.partialKey(for: url)
        return (directory.appendingPathComponent(name + ".part"), directory.appendingPathComponent(name + ".json"))
    }

    /// Forget a stored partial, e.g. when the task is cancelled or deleted.
    func discardPartial(resultURL: URL) {
        guard let files = partialFiles(for: URLRequest(url: resultURL)) else { return }
        try? FileManager.default.removeItem(at: files.data)
        try? FileManager.default.removeItem(at: files.meta)
        lock.lock(); resumeData.removeValue(forKey: BackgroundResultInbox.transferKey(resultURL)); lock.unlock()
    }

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(
            withIdentifier: Self.sessionIdentifier
        )
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 24 * 60 * 60
        configuration.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    /// Result downloads normally use the background session so iOS can continue
    /// them while the app is suspended. If iOS itself cannot create the background
    /// session's temporary download file, retry once through an independent
    /// foreground session. The server result is already complete at this point, so
    /// this recovery never re-runs the conversion job.
    private lazy var foregroundSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 15 * 60
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    static func expectedResultBytes(response: HTTPURLResponse?, fallback: Int64) -> Int64 {
        if let raw = response?.value(forHTTPHeaderField: "X-Basir-Result-Bytes"),
           let size = Int64(raw), size > 0 { return size }
        return max(0, fallback)
    }

    static func isLocalFileFailure(_ error: URLError) -> Bool {
        switch error.code {
        case .cannotCreateFile, .cannotOpenFile, .fileDoesNotExist, .noPermissionsToReadFile:
            return true
        default:
            return false
        }
    }

    func upload(
        request: URLRequest,
        fromFile fileURL: URL,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (Data, HTTPURLResponse) {
        let result: (URL?, Data, HTTPURLResponse) = try await withCheckedThrowingContinuation { continuation in
            let task = session.uploadTask(with: request, fromFile: fileURL)
            lock.lock()
            states[task.taskIdentifier] = State(
                continuation: continuation,
                progress: progress
            )
            lock.unlock()
            task.resume()
        }
        return (result.1, result.2)
    }

    func download(
        request: URLRequest,
        progress: @escaping @Sendable (Int64, Int64) -> Void,
        note: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> (URL, HTTPURLResponse) {
        // With Basir open, fetch the result directly: it starts at once and
        // runs at full speed. iOS schedules background-session transfers in a
        // separate process, which can leave a small file crawling for minutes.
        let isActive = await MainActor.run { UIApplication.shared.applicationState == .active }
        if isActive {
            do {
                note("path=direct partialBytes=\(storedPartialBytes(for: request))")
                return try await activeDownload(request: request, progress: progress)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let stillActive = await MainActor.run { UIApplication.shared.applicationState == .active }
                note("direct_failed appActive=\(stillActive) partialBytes=\(storedPartialBytes(for: request)) \(DiagnosticLogger.describe(error))")
                if stillActive { throw error }
                // When suspended, hand recovery to the background session.
            }
        }
        do {
            note("path=background partialBytes=\(storedPartialBytes(for: request))")
            return try await resumingBackgroundDownload(request: request, progress: progress)
        } catch let staging as DownloadStagingError {
            note("background_staging_failed \(DiagnosticLogger.describe(staging.underlying))")
            return try await foregroundDownload(
                request: request,
                progress: progress,
                firstFailure: staging.underlying
            )
        } catch let urlError as URLError where Self.isLocalFileFailure(urlError) {
            note("background_file_failed \(DiagnosticLogger.describe(urlError))")
            return try await foregroundDownload(
                request: request,
                progress: progress,
                firstFailure: urlError
            )
        } catch {
            note("background_failed \(DiagnosticLogger.describe(error))")
            throw error
        }
    }

    private func storedPartialBytes(for request: URLRequest) -> Int64 {
        guard let files = partialFiles(for: request) else { return 0 }
        return Int64((try? files.data.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    /// Streams the result to a staging file, reporting real byte progress.
    /// Continues a stored partial with a Range request when possible.
    private func activeDownload(
        request: URLRequest,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (URL, HTTPURLResponse) {
        let manager = FileManager.default
        let files = partialFiles(for: request)
        var storedMeta: PartialMeta?
        var storedBytes: Int64 = 0
        if let files {
            storedMeta = (try? Data(contentsOf: files.meta)).flatMap { try? JSONDecoder().decode(PartialMeta.self, from: $0) }
            storedBytes = Int64((try? files.data.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        var ranged = request
        let resume = Self.resumeRange(meta: storedMeta, partialBytes: storedBytes)
        if let resume {
            ranged.setValue(resume.range, forHTTPHeaderField: "Range")
            ranged.setValue(resume.ifRange, forHTTPHeaderField: "If-Range")
        } else if let files {
            try? manager.removeItem(at: files.data)
            try? manager.removeItem(at: files.meta)
            storedMeta = nil
            storedBytes = 0
        }

        let (bytes, response) = try await foregroundSession.bytes(for: ranged)
        guard let http = response as? HTTPURLResponse else {
            throw BasirError.invalidResponse("Missing HTTP response.")
        }
        let expected = Self.expectedResultBytes(response: http, fallback: http.expectedContentLength)
        let etag = http.value(forHTTPHeaderField: "ETag") ?? ""
        let continuing = resume != nil && Self.continuesPartial(http, from: storedBytes, meta: storedMeta)
        if http.statusCode == 416, let files {
            // The stored partial no longer fits the result: start over next time.
            try? manager.removeItem(at: files.data)
            try? manager.removeItem(at: files.meta)
            throw BasirError.checksumMismatch
        }
        // Keep received bytes across attempts only for a complete, identifiable
        // result (200) or for an exact continuation of the stored partial (206).
        let resumable = files != nil && !etag.isEmpty && expected > 0
            && (http.statusCode == 200 || continuing)
        let target: URL
        if resumable, let files {
            target = files.data
            if !continuing {
                try? manager.removeItem(at: files.data)
                manager.createFile(atPath: files.data.path, contents: nil)
                let meta = PartialMeta(etag: etag, total: expected)
                try JSONEncoder().encode(meta).write(to: files.meta, options: .atomic)
            }
        } else {
            if http.statusCode == 206, let files {
                // A range answer that does not continue our partial is unusable.
                try? manager.removeItem(at: files.data)
                try? manager.removeItem(at: files.meta)
                throw BasirError.checksumMismatch
            }
            target = manager.temporaryDirectory
                .appendingPathComponent("BasirActiveDownload-\(UUID().uuidString).tmp")
            manager.createFile(atPath: target.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: target)
        var completed = false
        defer {
            try? handle.close()
            // An interrupted resumable transfer keeps its bytes for the next attempt.
            if !completed && !resumable { try? manager.removeItem(at: target) }
        }
        var received: Int64 = 0
        if continuing {
            received = try Int64(handle.seekToEnd())
            progress(received, expected)
        }
        var buffer = Data()
        buffer.reserveCapacity(256 * 1024)
        var lastReport = Date.distantPast
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 256 * 1024 {
                try handle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if Date().timeIntervalSince(lastReport) > 0.2 {
                    lastReport = Date()
                    // Never report more than the expected size: a compressed
                    // transfer can decode to more bytes than its header said.
                    progress(received, expected)
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            received += Int64(buffer.count)
        }
        try handle.synchronize()
        try handle.close()
        progress(received, received)
        let retained = try retainDownloadedFile(target)
        if resumable, let files { try? manager.removeItem(at: files.meta) }
        completed = true
        return (retained, http)
    }

    /// Background transfer that also continues a partial left by an
    /// interrupted direct download: it asks only for the missing bytes and
    /// appends them, so locking the phone never restarts a large result.
    private func resumingBackgroundDownload(
        request: URLRequest,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (URL, HTTPURLResponse) {
        let manager = FileManager.default
        guard let files = partialFiles(for: request) else {
            return try await backgroundDownload(request: request, progress: progress)
        }
        let meta = (try? Data(contentsOf: files.meta)).flatMap { try? JSONDecoder().decode(PartialMeta.self, from: $0) }
        let stored = Int64((try? files.data.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        guard let resume = Self.resumeRange(meta: meta, partialBytes: stored) else {
            return try await backgroundDownload(request: request, progress: progress)
        }
        var ranged = request
        ranged.setValue(resume.range, forHTTPHeaderField: "Range")
        ranged.setValue(resume.ifRange, forHTTPHeaderField: "If-Range")
        let (file, http) = try await backgroundDownload(request: ranged) { bytes, _ in
            progress(stored + bytes, meta?.total ?? 0)
        }
        guard Self.continuesPartial(http, from: stored, meta: meta) else {
            // The server sent the whole file (or an unusable range): the
            // partial is obsolete either way.
            try? manager.removeItem(at: files.data)
            try? manager.removeItem(at: files.meta)
            if http.statusCode == 206 {
                try? manager.removeItem(at: file)
                throw BasirError.checksumMismatch
            }
            return (file, http)
        }
        do {
            let output = try FileHandle(forWritingTo: files.data)
            defer { try? output.close() }
            _ = try output.seekToEnd()
            let input = try FileHandle(forReadingFrom: file)
            defer { try? input.close() }
            while let chunk = try input.read(upToCount: 1024 * 1024), !chunk.isEmpty {
                try output.write(contentsOf: chunk)
            }
            try output.synchronize()
        } catch {
            try? manager.removeItem(at: file)
            throw DownloadStagingError(underlying: error)
        }
        try? manager.removeItem(at: file)
        let retained = try retainDownloadedFile(files.data)
        try? manager.removeItem(at: files.meta)
        let total = Int64((try? retained.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        progress(total, total)
        return (retained, http)
    }

    /// Transfers left in the shared background session by an earlier launch
    /// have no one waiting for them; they only hold the session's connections
    /// and slow the next transfer. Cancel them once at launch.
    func cancelTransfersFromEarlierLaunch() async {
        let tasks = await session.allTasks
        lock.lock()
        let owned = Set(states.keys)
        lock.unlock()
        let orphans = tasks.filter { !owned.contains($0.taskIdentifier) }
        orphans.forEach { $0.cancel() }
        if !orphans.isEmpty {
            DiagnosticLogger.recordGlobal("TRANSFER cancelled \(orphans.count) orphaned background tasks")
        }
    }

    private func backgroundDownload(
        request: URLRequest,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (URL, HTTPURLResponse) {
        let key = request.url.map(BackgroundResultInbox.transferKey)
        let result: (URL?, Data, HTTPURLResponse) = try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            let stored = key.flatMap { resumeData.removeValue(forKey: $0) }
            lock.unlock()
            // Continue an interrupted background transfer instead of restarting it.
            let task = stored.map { session.downloadTask(withResumeData: $0) } ?? session.downloadTask(with: request)
            var state = State(continuation: continuation, progress: progress)
            state.resumeKey = key
            lock.lock()
            states[task.taskIdentifier] = state
            lock.unlock()
            task.resume()
        }
        guard let url = result.0 else {
            throw BasirError.invalidResponse("Missing downloaded file.")
        }
        return (url, result.2)
    }

    private func foregroundDownload(
        request: URLRequest,
        progress: @escaping @Sendable (Int64, Int64) -> Void,
        firstFailure: Error
    ) async throws -> (URL, HTTPURLResponse) {
        do {
            let (location, response) = try await foregroundSession.download(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw BasirError.invalidResponse("Missing HTTP response for recovered result download.")
            }
            let retained = try retainDownloadedFile(location)
            let bytes = Int64(
                (try? retained.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            )
            progress(bytes, bytes)
            return (retained, http)
        } catch let urlError as URLError where Self.isLocalFileFailure(urlError) {
            throw BasirError.conversionFailed(
                "RESULT_LOCAL_FILE_WRITE_FAILED: background=\(firstFailure.localizedDescription); foreground=\(urlError.localizedDescription)"
            )
        } catch let staging as DownloadStagingError {
            throw BasirError.conversionFailed(
                "RESULT_LOCAL_FILE_WRITE_FAILED: background=\(firstFailure.localizedDescription); foreground=\(staging.underlying.localizedDescription)"
            )
        } catch {
            throw error
        }
    }

    private func retainDownloadedFile(_ location: URL) throws -> URL {
        let manager = FileManager.default
        let base: URL
        do {
            base = try manager.url(
                for: .cachesDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        } catch {
            base = manager.temporaryDirectory
        }
        let directory = base.appendingPathComponent("Basir Transfers", isDirectory: true)
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            // Results may finish while the phone is locked. This protection class
            // keeps the app-owned staging directory available after first unlock.
            try? manager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: directory.path
            )
            let retained = directory.appendingPathComponent(
                "BasirDownload-\(UUID().uuidString).tmp"
            )
            do {
                try manager.moveItem(at: location, to: retained)
            } catch {
                // A move can fail when URLSession's temporary file lives in a
                // different file-system container. Copying is a safe recovery.
                do {
                    try manager.copyItem(at: location, to: retained)
                    try? manager.removeItem(at: location)
                } catch {
                    throw DownloadStagingError(underlying: error)
                }
            }
            try? manager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: retained.path
            )
            return retained
        } catch let staging as DownloadStagingError {
            throw staging
        } catch {
            throw DownloadStagingError(underlying: error)
        }
    }

    func reconnectBackgroundEvents(
        identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        guard identifier == Self.sessionIdentifier else {
            completionHandler()
            return
        }
        lock.lock()
        backgroundCompletionHandler = completionHandler
        lock.unlock()
        _ = session
    }
}

extension BackgroundTransferCoordinator: URLSessionDataDelegate, URLSessionDownloadDelegate {
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        lock.lock()
        let completion = backgroundCompletionHandler
        backgroundCompletionHandler = nil
        lock.unlock()
        DispatchQueue.main.async { completion?() }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        lock.lock()
        states[dataTask.taskIdentifier]?.data.append(data)
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        lock.lock()
        let callback = states[task.taskIdentifier]?.progress
        lock.unlock()
        callback?(totalBytesSent, totalBytesExpectedToSend)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        lock.lock()
        let callback = states[downloadTask.taskIdentifier]?.progress
        lock.unlock()
        callback?(totalBytesWritten, Self.expectedResultBytes(response: downloadTask.response as? HTTPURLResponse, fallback: totalBytesExpectedToWrite))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            let retained = try retainDownloadedFile(location)
            lock.lock()
            states[downloadTask.taskIdentifier]?.downloadedURL = retained
            lock.unlock()
        } catch {
            // Do not cancel the task and turn a file-system problem into a fake
            // transport cancellation. Preserve the exact staging failure so
            // download() can recover through the foreground session.
            lock.lock()
            states[downloadTask.taskIdentifier]?.stagingError = error
            lock.unlock()
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        lock.lock()
        let state = states.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        guard let state else { return }
        if let stagingError = state.stagingError {
            state.continuation.resume(
                throwing: DownloadStagingError(underlying: stagingError)
            )
            return
        }
        if let error {
            if let key = state.resumeKey,
               let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                lock.lock()
                resumeData[key] = data
                lock.unlock()
            }
            state.continuation.resume(throwing: error)
            return
        }
        guard let response = task.response as? HTTPURLResponse else {
            state.continuation.resume(
                throwing: BasirError.invalidResponse("Missing HTTP response.")
            )
            return
        }
        state.continuation.resume(
            returning: (state.downloadedURL, state.data, response)
        )
    }
}
