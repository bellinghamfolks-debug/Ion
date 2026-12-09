import Foundation
import UserNotifications
final class DiagnosticLogger: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private var destinationURL: URL?
    private var lastProgressSignature = ""
    private var lastNetworkSignature = ""
    private let formatter = ISO8601DateFormatter()
    private static let maximumMemoryLines = 4_000
    /// One line never exceeds this many characters: a giant line (a page
    /// list, a server error body) must not crowd out everything else.
    static let maximumLineCharacters = 6_000
    /// Every write to every log file goes through this one lock, so lines
    /// from different threads never overwrite each other.
    private static let fileLock = NSLock()
    /// A task's own log keeps its beginning and its end: the start says what
    /// was asked, the end says how it finished.
    static let maximumFileBytes = 8 * 1024 * 1024
    static let keptHeadBytes = 512 * 1024
    static let keptTailBytes = 6 * 1024 * 1024

    /// Loggers of tasks in progress, so app-wide events (locking the phone,
    /// going to the background) appear in each running task's own report.
    private static let liveLock = NSLock()
    private static let live = NSHashTable<DiagnosticLogger>.weakObjects()

    /// Record an app-wide event in every running task's log and the live log.
    static func broadcast(_ event: String) {
        liveLock.lock()
        let loggers = live.allObjects
        liveLock.unlock()
        recordGlobal(event)
        loggers.forEach { $0.record(event, global: false) }
    }

    init(sourceName: String, options: ConversionOptions, destinationURL: URL? = nil) {
        self.destinationURL = destinationURL
        Self.liveLock.lock()
        Self.live.add(self)
        Self.liveLock.unlock()
        let sourceType = URL(fileURLWithPath: sourceName).pathExtension.lowercased()
        record("SESSION START sourceType=\(sourceType.isEmpty ? "unknown" : sourceType) operation=\(options.operation.rawValue) mode=\(options.encodedMode)")
        record(Self.environmentSummary())
    }

    func record(_ event: String) {
        record(event, global: true)
    }

    private func record(_ event: String, global includeGlobal: Bool) {
        let line = "\(formatter.string(from: Date())) \(Self.capped(Self.redact(event)))"
        lock.lock()
        lines.append(line)
        if lines.count > Self.maximumMemoryLines {
            lines.removeFirst(lines.count - Self.maximumMemoryLines)
        }
        let destination = destinationURL
        lock.unlock()

        if let destination { Self.append(line: line, to: destination) }
        if includeGlobal, let global = Self.globalLogURL(), global != destination {
            Self.append(line: line, to: global)
        }
    }

    func recordProgress(_ progress: ConversionProgress) {
        let byteBucket: Int64
        if progress.totalBytes > 0 {
            byteBucket = min(20, max(0, progress.transferredBytes * 20 / max(1, progress.totalBytes)))
        } else {
            byteBucket = progress.transferredBytes / (4 * 1024 * 1024)
        }
        let signature = "\(progress.stage.rawValue)|\(progress.current)|\(progress.total)|\(byteBucket)|\(progress.succeeded)|\(progress.failed)|\(progress.skipped ?? 0)|\(progress.detail ?? "")"
        lock.lock()
        let changed = signature != lastProgressSignature
        if changed { lastProgressSignature = signature }
        lock.unlock()
        guard changed else { return }
        record("PROGRESS stage=\(progress.stage.rawValue) current=\(progress.current) total=\(progress.total) transferred=\(progress.transferredBytes) totalBytes=\(progress.totalBytes) succeeded=\(progress.succeeded) failed=\(progress.failed) skipped=\(progress.skipped ?? 0) detail=\(progress.detail ?? "")")
    }

    func recordNetwork(_ snapshot: NetworkSnapshot, reason: String) {
        let signature = "\(snapshot.isConnected)|\(snapshot.usesWiFi)|\(snapshot.isExpensive)|\(snapshot.isConstrained)"
        lock.lock()
        let changed = signature != lastNetworkSignature
        if changed { lastNetworkSignature = signature }
        lock.unlock()
        guard changed else { return }
        record("NETWORK reason=\(reason) connected=\(snapshot.isConnected) wifi=\(snapshot.usesWiFi) expensive=\(snapshot.isExpensive) constrained=\(snapshot.isConstrained)")
    }

    /// One-line description of any error: its type, domain/code and message,
    /// and the underlying error when there is one.
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        var text = "type=\(String(reflecting: type(of: error))) domain=\(ns.domain) code=\(ns.code) message=\(error.localizedDescription)"
        if let url = error as? URLError {
            text += " urlCode=\(url.code.rawValue)"
            if url.userInfo[NSURLSessionDownloadTaskResumeData] != nil { text += " resumable=true" }
        }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += " underlying=\(underlying.domain)#\(underlying.code)"
        }
        if let ready = error as? ReadyResultDownloadError {
            text += " cause={\(describe(ready.cause))}"
        }
        return text
    }

    func recordError(_ error: Error, context: String) {
        let typeName = String(reflecting: type(of: error))
        if let urlError = error as? URLError {
            record("ERROR context=\(context) type=\(typeName) urlCode=\(urlError.code.rawValue) description=\(urlError.localizedDescription)")
        } else {
            record("ERROR context=\(context) type=\(typeName) description=\(error.localizedDescription)")
        }
    }

    /// Attach this task's log file. Lines already in the file (from an
    /// earlier launch or session of the same task) are kept: only lines the
    /// file does not have yet are added.
    func write(to url: URL) throws {
        lock.lock()
        let previous = destinationURL
        destinationURL = url
        let snapshot = lines
        lock.unlock()
        // Lines recorded while attached to this file are already in it.
        guard previous != url else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        Self.fileLock.lock()
        defer { Self.fileLock.unlock() }
        let existing = (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let present = Set(existing.split(separator: "\n", omittingEmptySubsequences: true).map(String.init))
        let missing = snapshot.filter { !present.contains($0) }
        guard !missing.isEmpty else { return }
        Self.appendLocked(Data((missing.joined(separator: "\n") + "\n").utf8), to: url)
    }

    static func recordGlobal(_ event: String) {
        guard let url = globalLogURL() else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        append(line: "\(stamp) \(capped(redact(event)))", to: url)
    }

    static func globalLogURL() -> URL? {
        do {
            let documents = try FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let root = documents.appendingPathComponent("Basir Diagnostics", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let url = root.appendingPathComponent("Basir-live.log")
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: Data())
            }
            return url
        } catch {
            return nil
        }
    }

    private static func environmentSummary() -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let locale = Locale.current.identifier
        let freeBytes: Int64 = {
            guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
                  let number = attributes[.systemFreeSize] as? NSNumber else { return -1 }
            return number.int64Value
        }()
        return "ENV appVersion=\(version) build=\(build) os=\(os) locale=\(locale) freeDiskBytes=\(freeBytes)"
    }

    private static func append(line: String, to url: URL) {
        fileLock.lock()
        defer { fileLock.unlock() }
        appendLocked(Data((line + "\n").utf8), to: url)
    }

    /// Caller holds fileLock.
    private static func appendLocked(_ data: Data, to url: URL) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: Data())
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            let size = try handle.seekToEnd()
            try handle.write(contentsOf: data)
            if size + UInt64(data.count) > UInt64(maximumFileBytes) {
                try? handle.close()
                trim(url)
            }
        } catch {
            // Diagnostics must never be able to break a conversion.
        }
    }

    /// A log file's text, tolerating damage: logs trimmed by older builds
    /// can start in the middle of a character, and a strict UTF-8 read then
    /// returns nothing at all (every count in a report read as zero).
    /// Broken bytes become U+FFFD; the file is repaired once, in place.
    static func readText(_ url: URL) -> (text: String, bytes: Int, repaired: Bool)? {
        fileLock.lock()
        defer { fileLock.unlock() }
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let strict = String(data: data, encoding: .utf8) { return (strict, data.count, false) }
        let lossy = String(decoding: data, as: UTF8.self)
        try? Data(lossy.utf8).write(to: url, options: .atomic)
        return (lossy, data.count, true)
    }

    static func capped(_ text: String) -> String {
        guard text.count > maximumLineCharacters else { return text }
        let omitted = text.count - maximumLineCharacters
        return String(text.prefix(maximumLineCharacters)) + " …[\(omitted) characters omitted]"
    }

    /// Keep the head and the tail, cut only between whole lines, and say
    /// how much was left out, so the file stays valid UTF-8 and readable.
    static func trimmed(_ data: Data) -> Data {
        guard data.count > maximumFileBytes else { return data }
        let newline = UInt8(ascii: "\n")
        var headEnd = min(keptHeadBytes, data.count)
        while headEnd > 0, data[data.startIndex + headEnd - 1] != newline { headEnd -= 1 }
        var tailStart = max(headEnd, data.count - keptTailBytes)
        while tailStart < data.count, data[data.startIndex + tailStart - 1] != newline { tailStart += 1 }
        let omitted = tailStart - headEnd
        let marker = "… [\(omitted) bytes of older lines omitted to keep this report small] …\n"
        var output = Data(data[data.startIndex..<(data.startIndex + headEnd)])
        output.append(Data(marker.utf8))
        output.append(data[(data.startIndex + tailStart)...])
        return output
    }

    private static func trim(_ url: URL) {
        guard let data = try? Data(contentsOf: url), data.count > maximumFileBytes else { return }
        try? trimmed(data).write(to: url, options: .atomic)
    }

    private static func redact(_ text: String) -> String {
        var output = text
        let home = NSHomeDirectory()
        if !home.isEmpty { output = output.replacingOccurrences(of: home, with: "[APP_HOME]") }
        output = output.replacingOccurrences(
            of: #"(?i)(x-basir-client-token|authorization|client[_-]?token)\s*[:=]\s*(?:Bearer\s+)?[^\s,;]+"#,
            with: "$1=[REDACTED]",
            options: .regularExpression
        )
        output = output.replacingOccurrences(
            of: #"(?i)([?&](?:x-goog-[^=]+|signature|credential|token|key)\s*=)[^&\s]+"#,
            with: "$1[REDACTED]",
            options: .regularExpression
        )
        return output
    }
}


/// One file with everything needed to understand a task: the app and device,
/// the task, its status on the server right now, its own log, and the end of
/// the app-wide log (background wake-ups, transfers, notifications).
enum DiagnosticBundle {
    static let globalTailLines = 3_000

    static func make(job: BasirJob, arabic: Bool) async -> URL? {
        var sections: [String] = []
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let stamp = ISO8601DateFormatter().string(from: Date())
        sections.append("""
        === Basir diagnostic report ===
        created=\(stamp) app=\(version) build=\(build) os=\(ProcessInfo.processInfo.operatingSystemVersionString)
        task=\(job.sourceName) appJob=\(job.id.uuidString) serverJob=\(job.remoteJobID ?? "none") request=\(job.requestID)
        status=\(job.status.rawValue) stage=\(job.progress.stage.rawValue) current=\(job.progress.current) total=\(job.progress.total) transferred=\(job.progress.transferredBytes) totalBytes=\(job.progress.totalBytes)
        created=\(ISO8601DateFormatter().string(from: job.createdAt)) updated=\(ISO8601DateFormatter().string(from: job.updatedAt)) failedPages=\(job.failedItems)
        """)
        sections.append("=== Server status now ===\n" + (await serverStatus(job) ?? "unavailable (no connection or no server task)"))
        if let url = job.diagnosticURL, let text = DiagnosticLogger.readText(url)?.text {
            sections.append("=== Task log ===\n" + text)
        } else {
            sections.append("=== Task log ===\nnot found")
        }
        if let url = DiagnosticLogger.globalLogURL(), let text = DiagnosticLogger.readText(url)?.text {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            sections.append("=== App-wide log (last \(globalTailLines) lines) ===\n"
                            + lines.suffix(globalTailLines).joined(separator: "\n"))
        }
        let name = job.sourceName.replacingOccurrences(of: "/", with: "-")
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(arabic ? "تقرير بصير - \(name).txt" : "Basir report - \(name).txt")
        do {
            try Data(sections.joined(separator: "\n\n").utf8).write(to: file, options: .atomic)
            return file
        } catch {
            return job.diagnosticURL
        }
    }

    private static func serverStatus(_ job: BasirJob) async -> String? {
        guard let remote = job.remoteJobID,
              let request = try? ProxyClient(configuration: BundledServerConfiguration.current())
                .statusRequest(serverJobID: remote) else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        guard let fetched = try? await URLSession(configuration: configuration).data(for: request) else {
            return nil
        }
        let (data, response) = fetched
        let http = (response as? HTTPURLResponse)?.statusCode ?? 0
        var body = String(decoding: data.prefix(200_000), as: UTF8.self)
        if let object = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) {
            body = String(decoding: pretty.prefix(200_000), as: UTF8.self)
        }
        return "http=\(http)\n" + body
    }
}

/// A short summary of the last seven days from the app-wide log: how many
/// errors, interrupted downloads, failed background wake-ups and memory
/// warnings, followed by the error lines themselves. Made on request, or
/// reminded weekly when the person turns that on.
enum WeeklyDiagnostics {
    static let reminderIdentifier = "basir-weekly-diagnostics"

    struct Summary: Equatable {
        var lines = 0
        var errors = 0
        var downloadRetries = 0
        var downloadErrors = 0
        var refreshFailures = 0
        var memoryWarnings = 0
        var appLaunches = 0
        var appReturns = 0
        var errorLines: [String] = []
    }

    static func summarize(_ text: String, now: Date = Date()) -> Summary {
        let cutoff = now.addingTimeInterval(-7 * 24 * 60 * 60)
        let parser = ISO8601DateFormatter()
        var summary = Summary()
        for raw in text.split(separator: "\n") {
            let line = String(raw)
            guard let space = line.firstIndex(of: " "),
                  let date = parser.date(from: String(line[..<space])), date >= cutoff else { continue }
            summary.lines += 1
            let isError = line.contains(" ERROR ") || line.contains("_ERROR ") || line.contains(" failed")
            if isError {
                summary.errors += 1
                summary.errorLines.append(line)
            }
            if line.contains("RESULT_DOWNLOAD_RETRY") { summary.downloadRetries += 1 }
            if line.contains("RESULT_DOWNLOAD_ERROR") { summary.downloadErrors += 1 }
            if line.contains("WATCH refresh failed") { summary.refreshFailures += 1 }
            if line.contains("APP state=memory_warning") { summary.memoryWarnings += 1 }
            if line.contains("APP launched") { summary.appLaunches += 1 }
            if line.contains("APP state=foreground") { summary.appReturns += 1 }
        }
        summary.errorLines = Array(summary.errorLines.suffix(200))
        return summary
    }

    static func makeFile(arabic: Bool) -> URL? {
        let read = DiagnosticLogger.globalLogURL().flatMap(DiagnosticLogger.readText)
        let s = summarize(read?.text ?? "")
        // Say what was read, so an empty log is never mistaken for "no errors".
        let source: String
        if let read {
            let size = ByteCountFormatter.string(fromByteCount: Int64(read.bytes), countStyle: .file)
            source = arabic
                ? "السجل المقروء: \(size)، وفيه \(s.lines) سطرًا خلال الأيام السبعة." + (read.repaired ? " أُصلح ترميز تالف في بداية السجل من نسخة سابقة." : "")
                : "Log read: \(size), with \(s.lines) lines in the last seven days." + (read.repaired ? " Damaged characters at the start of the log, from an earlier build, were repaired." : "")
        } else {
            source = arabic ? "تعذرت قراءة السجل العام؛ لا تعني الأصفار عدم وجود أخطاء." : "The app-wide log could not be read; zeros do not mean there were no errors."
        }
        let header = arabic
            ? """
            ملخص تشخيص بصير لآخر 7 أيام
            \(source)
            مرات تشغيل التطبيق من جديد: \(s.appLaunches)
            مرات العودة إلى التطبيق: \(s.appReturns)
            الأخطاء المسجلة: \(s.errors)
            انقطاعات التنزيل التي استؤنفت: \(s.downloadRetries)
            أخطاء التنزيل: \(s.downloadErrors)
            تحديثات الحالة التي تعذرت: \(s.refreshFailures)
            تحذيرات امتلاء الذاكرة: \(s.memoryWarnings)
            """
            : """
            Basir diagnostic summary, last 7 days
            \(source)
            Fresh app launches: \(s.appLaunches)
            Returns to the app: \(s.appReturns)
            Errors recorded: \(s.errors)
            Interrupted downloads resumed: \(s.downloadRetries)
            Download errors: \(s.downloadErrors)
            Status refreshes that failed: \(s.refreshFailures)
            Memory warnings: \(s.memoryWarnings)
            """
        let body = header + "\n\n=== " + (arabic ? "سطور الأخطاء" : "Error lines") + " ===\n"
            + (s.errorLines.isEmpty ? (arabic ? "لا توجد" : "None") : s.errorLines.joined(separator: "\n"))
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(arabic ? "ملخص تشخيص بصير الأسبوعي.txt" : "Basir weekly diagnostics.txt")
        do {
            try Data(body.utf8).write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    /// Sunday at 10:30, every week, while the setting is on.
    static func scheduleReminder(enabled: Bool, arabic: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = arabic ? "بصير" : "Basir"
        content.body = arabic
            ? "ملخص التشخيص الأسبوعي جاهز: افتح الإعدادات ثم «ملخص التشخيص لآخر 7 أيام» لمشاركته."
            : "Your weekly diagnostic summary is ready: open Settings, then “Diagnostic summary for the last 7 days” to share it."
        content.userInfo = ["basir_kind": "weekly_diagnostics"]
        var when = DateComponents()
        when.weekday = 1
        when.hour = 10
        when.minute = 30
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        center.add(UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger))
    }
}
