import Foundation
import Darwin
import MachO
import UIKit
import OSLog

/// The app's own record of a crash, read on the next launch: the reason (for an Objective-C
/// exception, e.g. "Attempt to insert non-property list object…") and the call stack as
/// image + offset, which the server turns into function names with the build's symbol map.
/// MetricKit still reports crashes too; this one is immediate and has the screen and reason.
enum CrashCapture {
    private static var dir: URL { DiagnosticsStorage.root.appendingPathComponent("Crashes", isDirectory: true) }
    private static var signalURL: URL { dir.appendingPathComponent("signal.pending") }
    private static var exceptionURL: URL { dir.appendingPathComponent("exception.pending") }
    private static let screenKey = "diagnostics.lastScreen" // l10n-ignore (UserDefaults key)

    // Set up before a crash so the signal handler only copies numbers into a file it already has open.
    private nonisolated(unsafe) static var fd: Int32 = -1
    private nonisolated(unsafe) static var frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 64)
    private nonisolated(unsafe) static var text = UnsafeMutablePointer<UInt8>.allocate(capacity: 2048)
    private nonisolated(unsafe) static var used = 0
    private nonisolated(unsafe) static var mainName = ""
    private nonisolated(unsafe) static var mainUUID = ""

    /// Called first thing at launch: collects what the previous run left, then arms the handlers.
    static func install() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        collectPending()
        guard let image = mainImage() else { return }
        mainName = image.name
        mainUUID = image.uuid
        fd = open(signalURL.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { return }
        let header = "main \(String(image.header, radix: 16)) \(String(image.size, radix: 16)) \(image.uuid) \(AppConfig.buildID)\n"
        _ = header.withCString { write(fd, $0, strlen($0)) }
        for sig in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] { signal(sig, signalHandler) }
        NSSetUncaughtExceptionHandler(exceptionHandler)
    }

    /// The screen on view, kept for the crash record.
    static func noteScreen(_ name: String) { UserDefaults.standard.set(name, forKey: screenKey) }

    // MARK: At the moment of the crash

    private static let exceptionHandler: @convention(c) (NSException) -> Void = { exception in
        CrashCapture.record(exception)
    }

    private static func record(_ exception: NSException) {
        let record: [String: Any] = [
            "name": exception.name.rawValue,
            "reason": String((exception.reason ?? "").prefix(1000)),
            "frames": exception.callStackReturnAddresses.prefix(64).map { frame(UInt(truncating: $0)) },
            "time": ISO8601DateFormatter().string(from: Date()),
            "build": AppConfig.buildID,
            "screen": UserDefaults.standard.string(forKey: screenKey) ?? "",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: record) { try? data.write(to: exceptionURL) }
    }

    private static let signalHandler: @convention(c) (Int32) -> Void = { sig in
        CrashCapture.handle(signal: sig)
    }

    /// Only async-signal-safe work: numbers into a preallocated buffer, one write() call.
    private static func handle(signal sig: Int32) {
        if fd >= 0 {
            used = 0
            put(0x73); put(0x69); put(0x67); put(0x20) // "sig "
            putNumber(UInt(sig), radix: 10)
            put(0x0A)
            let count = backtrace(frames, 64)
            for i in 0..<Int(count) {
                putNumber(UInt(bitPattern: frames[i]), radix: 16)
                put(0x0A)
            }
            _ = write(fd, text, used)
            close(fd)
            fd = -1
        }
        Darwin.signal(sig, SIG_DFL)
        raise(sig)
    }

    private static func put(_ byte: UInt8) {
        guard used < 2047 else { return }
        text[used] = byte
        used += 1
    }

    private static func putNumber(_ value: UInt, radix: UInt) {
        var digits: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                     UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                     UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) =
            (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        var v = value, n = 0
        withUnsafeMutableBytes(of: &digits) { buf in
            repeat {
                let d = UInt8(v % radix)
                buf[n] = d < 10 ? 0x30 + d : 0x61 + d - 10
                v /= radix
                n += 1
            } while v > 0 && n < 24
            while n > 0 { n -= 1; put(buf[n]) }
        }
    }

    // MARK: On the next launch

    private static func collectPending() {
        let fm = FileManager.default
        var crash: [String: Any]?
        if let data = try? Data(contentsOf: exceptionURL),
           let record = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            crash = record
        } else if let text = try? String(contentsOf: signalURL, encoding: .utf8) {
            crash = parseSignalFile(text)
        }
        try? fm.removeItem(at: exceptionURL)
        try? fm.removeItem(at: signalURL)
        guard var crash else { return }
        crash["uuid"] = crash["uuid"] ?? mainImage()?.uuid
        let stamp = Int(Date().timeIntervalSince1970)
        if let data = try? JSONSerialization.data(withJSONObject: crash, options: [.prettyPrinted]) {
            try? data.write(to: dir.appendingPathComponent("crash-\(stamp).json"))
        }
        let name = crash["name"] as? String ?? "crash"
        let reason = crash["reason"] as? String ?? ""
        let screen = crash["screen"] as? String ?? ""
        DiagnosticLog.shared.record("crash", "the app closed unexpectedly last time: \(name)\(reason.isEmpty ? "" : " — \(reason.prefix(300))")\(screen.isEmpty ? "" : " [\(screen)]")")
        Task { @MainActor in send(crash) }
    }

    /// "main <header> <size> <uuid> <build>", then "sig <n>" and one return address per line.
    private static func parseSignalFile(_ text: String) -> [String: Any]? {
        let lines = text.split(separator: "\n").map(String.init)
        guard lines.count >= 2, lines[1].hasPrefix("sig ") else { return nil }
        let head = lines[0].split(separator: " ").map(String.init)
        guard head.count >= 5, head[0] == "main", let base = UInt(head[1], radix: 16), let size = UInt(head[2], radix: 16) else { return nil }
        let sig = Int32(lines[1].dropFirst(4)) ?? 0
        let addresses = lines.dropFirst(2).compactMap { UInt($0, radix: 16) }
        let frames: [[String: Any]] = addresses.map { address in
            if address >= base && address < base + size {
                return ["image": mainName.isEmpty ? (mainImage()?.name ?? "Mihrab") : mainName,
                        "offset": Int(address - base), "uuid": head[3]]
            }
            // System libraries keep their addresses until the device restarts.
            return frame(address)
        }
        return ["name": signalName(sig), "signal": Int(sig), "reason": signalReason(sig), "frames": frames,
                "build": head[4], "uuid": head[3], "time": ISO8601DateFormatter().string(from: Date()),
                "screen": UserDefaults.standard.string(forKey: screenKey) ?? ""]
    }

    private static func signalName(_ sig: Int32) -> String {
        switch sig {
        case SIGABRT: return "SIGABRT"
        case SIGSEGV: return "SIGSEGV"
        case SIGBUS: return "SIGBUS"
        case SIGILL: return "SIGILL"
        case SIGTRAP: return "SIGTRAP"
        case SIGFPE: return "SIGFPE"
        default: return "signal \(sig)"
        }
    }

    private static func signalReason(_ sig: Int32) -> String {
        switch sig {
        case SIGTRAP, SIGILL: return "Swift runtime check (force unwrap of nil, index out of range, fatalError…)"
        case SIGSEGV, SIGBUS: return "Bad memory access"
        case SIGABRT: return "Abort"
        default: return ""
        }
    }

    static func describe(_ address: UInt) -> [String: Any] { frame(address) }

    private static func frame(_ address: UInt) -> [String: Any] {
        var info = Dl_info()
        guard let pointer = UnsafeRawPointer(bitPattern: address), dladdr(pointer, &info) != 0, let base = info.dli_fbase else {
            return ["image": "?", "address": String(address, radix: 16)]
        }
        let image = info.dli_fname.map { (String(cString: $0) as NSString).lastPathComponent } ?? "?"
        var f: [String: Any] = ["image": image, "offset": Int(address) - Int(bitPattern: base)]
        if image == mainName { f["uuid"] = mainUUID }
        if let symbol = info.dli_sname { f["symbol"] = String(cString: symbol) }
        return f
    }

    @MainActor
    static func send(_ crash: [String: Any], kind: String = "crash") {
        guard AnalyticsService.shared.isEnabled, !AnalyticsService.isTestRun, let api = APIClient() else { return }
        let reason = crash["reason"] as? String ?? ""
        let body: [String: Any] = [
            "kind": kind, "crash": crash, "appVersion": AppConfig.appVersion, "build": AppConfig.buildID,
            "install": AnalyticsService.shared.installID, "os": "iOS \(UIDevice.current.systemVersion)",
            "device": AnalyticsService.deviceModel,
            "summary": "\(crash["name"] as? String ?? "crash"): \(reason)".prefix(280).description,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: api.base.appendingPathComponent("v1/diagnostics"))
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        Task {
            let ok = ((try? await api.session.data(for: request))?.1 as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
            DiagnosticLog.shared.record(kind, ok ? "report sent" : "report kept on the device")
        }
    }

    /// Crash records kept on the device, newest first.
    static func storedCrashes(limit: Int = 10) -> [[String: Any]] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("crash-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        return files.prefix(limit).compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
    }

    // MARK: The app's binary

    struct Image { let header: UInt; let size: UInt; let uuid: String; let name: String }

    static func mainImage() -> Image? {
        let exeName = (Bundle.main.executablePath as NSString?)?.lastPathComponent ?? "Mihrab"
        for i in 0..<_dyld_image_count() {
            guard let header = _dyld_get_image_header(i), let cName = _dyld_get_image_name(i) else { continue }
            let path = String(cString: cName)
            guard (path as NSString).lastPathComponent == exeName, path.contains(".app/") else { continue }
            let (uuid, size) = loadCommands(header)
            return Image(header: UInt(bitPattern: header), size: size, uuid: uuid, name: exeName)
        }
        return nil
    }

    /// The binary's UUID (to match the symbol map) and the size of its __TEXT segment.
    private static func loadCommands(_ header: UnsafePointer<mach_header>) -> (String, UInt) {
        guard header.pointee.magic == MH_MAGIC_64 else { return ("", 0) }
        var uuid = "", size: UInt = 0
        var cursor = UnsafeRawPointer(header).advanced(by: MemoryLayout<mach_header_64>.size)
        for _ in 0..<header.pointee.ncmds {
            let command = cursor.load(as: load_command.self)
            if command.cmd == LC_UUID {
                uuid = UUID(uuid: cursor.load(as: uuid_command.self).uuid).uuidString
            } else if command.cmd == LC_SEGMENT_64 {
                let segment = cursor.load(as: segment_command_64.self)
                let name = withUnsafeBytes(of: segment.segname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
                if name == "__TEXT" { size = UInt(segment.vmsize) }
            }
            cursor = cursor.advanced(by: Int(command.cmdsize))
        }
        return (uuid, size)
    }
}

/// Notes when the screen stops responding for two seconds or more (the main thread is busy),
/// with how long, on which screen and where the main thread was: its call stack is sampled at
/// two and at eight seconds, so even a freeze that never ends is recorded (in the log, the
/// system log and, with statistics on, a report the server turns into function names).
/// Time in the background is not counted.
final class HangWatchdog: @unchecked Sendable {
    static let shared = HangWatchdog()
    private let lock = NSLock()
    private var answered = true
    /// False until the app is really on screen: the system may start it in the background.
    private var active = false
    private var generation = 0
    private var started = false
    private var mainThread: thread_act_t = 0
    private let log = Logger(subsystem: "Mihrab", category: "hang") // l10n-ignore (log names)
    // Filled while the main thread is suspended, so nothing is allocated meanwhile.
    private let buffer = UnsafeMutablePointer<UInt>.allocate(capacity: 96)

    /// Called on the main thread at launch.
    func start() {
        lock.lock(); defer { lock.unlock() }
        guard !started else { return }
        started = true
        mainThread = mach_thread_self()
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.setActive(true) }
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.setActive(false) }
        let thread = Thread { [weak self] in self?.run() }
        thread.name = "mihrab.watchdog" // l10n-ignore (thread name)
        thread.qualityOfService = .utility
        thread.start()
    }

    private func setActive(_ value: Bool) {
        lock.lock(); active = value; generation += 1; lock.unlock()
    }

    private func run() {
        while true {
            Thread.sleep(forTimeInterval: 1)
            lock.lock()
            let ready = active
            let gen = generation
            answered = false
            lock.unlock()
            guard ready else { continue }
            let sent = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock(); self.answered = true; self.lock.unlock()
            }
            Thread.sleep(forTimeInterval: 2)
            // This thread overslept too: the whole app was suspended, not busy.
            if isAnswered() || ProcessInfo.processInfo.systemUptime - sent > 3.5 { continue }
            guard isSameRun(gen) else { continue }
            let screen = UserDefaults.standard.string(forKey: "diagnostics.lastScreen") ?? "" // l10n-ignore (UserDefaults key)
            var stacks = [sampleMain()]
            report(stacks: stacks, seconds: nil, screen: screen)
            var sampledAgain = false, suspended = false
            while !isAnswered(), ProcessInfo.processInfo.systemUptime - sent < 120 {
                let before = ProcessInfo.processInfo.systemUptime
                Thread.sleep(forTimeInterval: 0.2)
                if ProcessInfo.processInfo.systemUptime - before > 1.5 { suspended = true; break }
                if !sampledAgain, ProcessInfo.processInfo.systemUptime - sent >= 8, !isAnswered() {
                    sampledAgain = true
                    stacks.append(sampleMain())
                    report(stacks: [stacks[1]], seconds: nil, screen: screen)
                }
            }
            let seconds = ProcessInfo.processInfo.systemUptime - sent
            guard !suspended, isSameRun(gen) else { continue } // the app went to the background meanwhile
            DiagnosticLog.shared.record("hang", String(format: "the screen stopped responding for %.1f s", seconds) + (screen.isEmpty ? "" : " [\(screen)]"))
            if seconds >= 4 { send(stacks: stacks, seconds: seconds, screen: screen) }
        }
    }

    private func isAnswered() -> Bool { lock.lock(); defer { lock.unlock() }; return answered }
    private func isSameRun(_ gen: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return generation == gen && active }

    /// The top of the main thread's stack while it is busy: program counter, then the return
    /// addresses found by following the frame pointers.
    private func sampleMain() -> [[String: Any]] {
        guard mainThread != 0, thread_suspend(mainThread) == KERN_SUCCESS else { return [] }
        var count = 0
        #if arch(arm64)
        var state = arm_thread_state64_t()
        var size = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &state) {
            $0.withMemoryRebound(to: natural_t.self, capacity: Int(size)) { thread_get_state(mainThread, ARM_THREAD_STATE64, $0, &size) }
        }
        if kr == KERN_SUCCESS {
            buffer[0] = UInt(state.__pc); buffer[1] = UInt(state.__lr); count = 2
            count = walk(fp: UInt(state.__fp), from: count)
        }
        #elseif arch(x86_64)
        var state = x86_thread_state64_t()
        var size = mach_msg_type_number_t(MemoryLayout<x86_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &state) {
            $0.withMemoryRebound(to: natural_t.self, capacity: Int(size)) { thread_get_state(mainThread, x86_THREAD_STATE64, $0, &size) }
        }
        if kr == KERN_SUCCESS {
            buffer[0] = UInt(state.__rip); count = 1
            count = walk(fp: UInt(state.__rbp), from: count)
        }
        #endif
        thread_resume(mainThread)
        #if arch(arm64)
        let mask: UInt = 0x0000_000F_FFFF_FFFF // strips pointer-authentication bits
        #else
        let mask: UInt = .max
        #endif
        return (0..<count).map { CrashCapture.describe(buffer[$0] & mask) }
    }

    /// Each frame record holds the caller's frame pointer and the return address.
    private func walk(fp start: UInt, from first: Int) -> Int {
        var fp = start, count = first
        var pair: (UInt, UInt) = (0, 0)
        while count < 96, fp != 0, fp % 8 == 0 {
            var read: vm_size_t = 0
            let ok = withUnsafeMutableBytes(of: &pair) { bytes in
                vm_read_overwrite(mach_task_self_, vm_address_t(fp), vm_size_t(16),
                                  vm_address_t(UInt(bitPattern: bytes.baseAddress)), &read) == KERN_SUCCESS
            }
            guard ok, read == 16, pair.1 != 0, pair.0 > fp else { break }
            buffer[count] = pair.1
            count += 1
            fp = pair.0
        }
        return count
    }

    private func report(stacks: [[[String: Any]]], seconds: Double?, screen: String) {
        guard let stack = stacks.last else { return }
        let lines = stack.prefix(40).map { f in "\(f["image"] ?? "?") \(f["symbol"] ?? "+\(f["offset"] ?? "?")")" }
        log.fault("MIHRAB-HANG screen=\(screen, privacy: .public) stack:\n\(lines.joined(separator: "\n"), privacy: .public)")
    }

    private func send(stacks: [[[String: Any]]], seconds: Double, screen: String) {
        let record: [String: Any] = [
            "name": "hang", "reason": String(format: "main thread busy for %.1f s", seconds), "screen": screen,
            "frames": stacks.last ?? [], "firstFrames": stacks.first ?? [],
            "build": AppConfig.buildID, "uuid": CrashCapture.mainImage()?.uuid ?? "",
        ]
        Task { @MainActor in CrashCapture.send(record, kind: "hang") }
    }
}
