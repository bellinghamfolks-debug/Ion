import Foundation
import AVFoundation
import MediaPlayer
import Observation
import OSLog
import UIKit

/// Verse-by-verse recitation with repeat, range and speed controls, background playback
/// (UIBackgroundModes audio) and Now Playing / remote control support.
@MainActor
@Observable
final class AudioPlayerService {
    /// One file to play. `basmala` is the opening basmala recited before a surah (from 1:1),
    /// shown as the surah's start but not highlighted as an ayah.
    struct Track: Equatable {
        let surah: Int
        let ayah: Int
        var basmala = false
    }

    private(set) var current: Track?
    private(set) var isPlaying = false
    private(set) var queue: [Track] = []
    private(set) var reciter: Reciter?
    private(set) var errorMessage: String?

    var rate: Float = 1.0 { didSet { if isPlaying { player?.rate = rate } } }
    /// Times each ayah is repeated (memorization).
    var verseRepeat = 1 { didSet { oneOffRepeat = nil } }
    /// Times the whole range is repeated.
    var rangeRepeat = 1
    /// Stop playback after this many minutes (sleep timer), or nil.
    var sleepTimerMinutes: Int? { didSet { if sleepTimerMinutes != nil { sleepAtSurahEnd = false }; scheduleSleepTimer() } }
    /// Stop when the surah being recited ends.
    var sleepAtSurahEnd = false { didSet { if sleepAtSurahEnd, sleepTimerMinutes != nil { sleepTimerMinutes = nil } } }

    private var player: AVPlayer?
    private var index = 0
    private var verseCount = 0
    private var rangeCount = 0
    /// Candidate URLs for the current track (local file, primary host, fallback hosts) and which one is playing.
    private var candidates: [URL] = []
    private var candidateIndex = 0
    private var consecutiveFailures = 0
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var interruptionObserver: NSObjectProtocol?
    private var stallTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var wasPlayingBeforeInterruption = false
    private let log = Logger(subsystem: "Mihrab", category: "audio")
    var surahNameProvider: (Int) -> String = { "\($0)" }

    init() {
        setupRemoteCommands()
        observeInterruptions()
    }

    /// Plays `ayah...last` of a surah. Starting from the first ayah of any surah except
    /// Al-Fatiha (whose first ayah is the basmala) and At-Tawbah (which has none),
    /// the basmala is recited first, as in a complete recitation.
    /// `repeatEach` repeats every ayah of this playback only (the "repeat ayah" action),
    /// leaving the listener's own repeat setting as it was.
    func play(surah: Int, from ayah: Int, to last: Int, reciter: Reciter, repeatEach: Int? = nil) {
        play(segments: [(surah, ayah, last)], reciter: reciter, repeatEach: repeatEach)
    }

    /// Plays several ranges in order, e.g. a mushaf page that ends one surah and starts the next.
    func play(segments: [(surah: Int, from: Int, to: Int)], reciter: Reciter, repeatEach: Int? = nil) {
        FullAdhanPlayer.shared.stop()
        AnalyticsService.shared.count("recitation_play")
        self.reciter = reciter
        var tracks: [Track] = []
        for segment in segments {
            if segment.from == 1, segment.surah != 1, segment.surah != 9 {
                tracks.append(Track(surah: segment.surah, ayah: 1, basmala: true))
            }
            tracks += (segment.from...max(segment.from, segment.to)).map { Track(surah: segment.surah, ayah: $0) }
        }
        guard !tracks.isEmpty else { return }
        queue = tracks
        oneOffRepeat = repeatEach
        index = 0; verseCount = 0; rangeCount = 0; consecutiveFailures = 0
        errorMessage = nil
        activateSession()
        playCurrent()
    }

    private var oneOffRepeat: Int?
    private var effectiveVerseRepeat: Int { max(1, oneOffRepeat ?? verseRepeat) }

    func togglePause() {
        guard let player else { return }
        if isPlaying { player.pause(); isPlaying = false } else { activateSession(); player.playImmediately(atRate: rate); isPlaying = true }
        updateNowPlaying()
    }

    func stop() {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        isPlaying = false
        current = nil
        queue = []
        clearItemObservers()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func next() { guard !queue.isEmpty else { return }; index = min(index + 1, queue.count - 1); verseCount = 0; playCurrent() }
    func previous() { guard !queue.isEmpty else { return }; index = max(index - 1, 0); verseCount = 0; playCurrent() }

    private func activateSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { log.error("session: \(error.localizedDescription)") }
    }

    /// The local file when downloaded, then every host the catalogue lists.
    private func sources(for track: Track, reciter: Reciter) -> [URL] {
        let surah = track.basmala ? 1 : track.surah
        let ayah = track.basmala ? 1 : track.ayah
        var list: [URL] = []
        if let local = DownloadService.localFile(reciterID: reciter.id, surah: surah, ayah: ayah),
           FileManager.default.fileExists(atPath: local.path) {
            list.append(local)
        }
        list.append(contentsOf: reciter.urls(surah: surah, ayah: ayah))
        return list
    }

    private func playCurrent() {
        guard index < queue.count, let reciter else { return }
        let track = queue[index]
        current = track
        candidates = sources(for: track, reciter: reciter)
        candidateIndex = 0
        playCandidate()
    }

    private func playCandidate() {
        guard candidateIndex < candidates.count else { trackFailed(); return }
        let item = AVPlayerItem(url: candidates[candidateIndex])
        item.audioTimePitchAlgorithm = .timeDomain
        clearItemObservers()
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.itemFinished() }
        }
        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.candidateFailed() }
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            Task { @MainActor in
                guard let self else { return }
                if status == .failed { self.candidateFailed() }
                if status == .readyToPlay { self.consecutiveFailures = 0; self.stallTask?.cancel() }
            }
        }
        if player == nil { player = AVPlayer() }
        player?.replaceCurrentItem(with: item)
        player?.playImmediately(atRate: rate)
        isPlaying = true
        updateNowPlaying()
        // A host that never answers would leave playback silent; move on after a while.
        stallTask?.cancel()
        let expected = item
        stallTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self, self.player?.currentItem === expected,
                  expected.status != .readyToPlay else { return }
            self.candidateFailed()
        }
    }

    private func candidateFailed() {
        guard player?.currentItem != nil else { return }
        stallTask?.cancel()
        log.info("audio source failed: \(self.candidates[safe: self.candidateIndex]?.host() ?? "local", privacy: .public)")
        candidateIndex += 1
        playCandidate()
    }

    /// Every source failed: skip the ayah, and stop after three ayahs in a row fail (no connection).
    private func trackFailed() {
        consecutiveFailures += 1
        let failed = current
        DiagnosticLog.shared.record("audio", "all sources failed for \(failed.map { "\($0.surah):\($0.ayah)" } ?? "-") (\(reciter?.id ?? "-"))")
        AnalyticsService.shared.count("recitation_error")
        if !Connectivity.shared.isOnline || consecutiveFailures >= 3 || index + 1 >= queue.count {
            errorMessage = Connectivity.shared.isOnline ? L10n.t("audio.error") : L10n.t("offline.recitationError")
            if UIAccessibility.isVoiceOverRunning, let errorMessage { SpeechService.shared.say(errorMessage) }
            player?.pause()
            isPlaying = false
            updateNowPlaying()
            return
        }
        if let failed, !failed.basmala { errorMessage = L10n.t("audio.skipped", failed.ayah) }
        index += 1
        verseCount = 0
        playCurrent()
    }

    private func clearItemObservers() {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        endObserver = nil; failObserver = nil
        statusObservation?.invalidate(); statusObservation = nil
        stallTask?.cancel()
    }

    private func itemFinished() {
        consecutiveFailures = 0
        if errorMessage != nil, current?.basmala == false { errorMessage = nil }
        let isBasmala = current?.basmala ?? false
        if !isBasmala {
            verseCount += 1
            if verseCount < effectiveVerseRepeat { player?.seek(to: .zero); player?.playImmediately(atRate: rate); return }
        }
        verseCount = 0
        if sleepAtSurahEnd, !isBasmala, index + 1 >= queue.count || queue[index + 1].surah != current?.surah {
            sleepAtSurahEnd = false
            stop()
            return
        }
        if index + 1 < queue.count { index += 1; playCurrent(); return }
        rangeCount += 1
        if rangeCount < max(1, rangeRepeat) { index = 0; playCurrent(); return }
        isPlaying = false
        updateNowPlaying()
    }

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor in
                guard let self, let raw, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
                switch type {
                case .began:
                    self.wasPlayingBeforeInterruption = self.isPlaying
                    self.isPlaying = false
                    self.updateNowPlaying()
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    if self.wasPlayingBeforeInterruption, options.contains(.shouldResume) {
                        self.activateSession()
                        self.player?.playImmediately(atRate: self.rate)
                        self.isPlaying = true
                        self.updateNowPlaying()
                    }
                @unknown default: break
                }
            }
        }
    }

    private func scheduleSleepTimer() {
        sleepTask?.cancel()
        player?.volume = 1
        guard let minutes = sleepTimerMinutes else { return }
        sleepTask = Task { [weak self] in
            // The voice fades over the last twenty seconds instead of stopping on a word.
            let fade = 20
            try? await Task.sleep(for: .seconds(max(1, minutes * 60 - fade)))
            for step in 1...40 {
                guard !Task.isCancelled, let self else { return }
                self.player?.volume = Float(40 - step) / 40
                try? await Task.sleep(for: .milliseconds(fade * 25))
            }
            guard !Task.isCancelled, let self else { return }
            self.stop()
            self.sleepTimerMinutes = nil
        }
    }

    private func updateNowPlaying() {
        guard let current else { return }
        let title = current.basmala
            ? "\(surahNameProvider(current.surah)) • \(L10n.t("audio.basmala"))"
            : "\(surahNameProvider(current.surah)) • \(current.ayah)"
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: reciter?.localizedName ?? "",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
        ]
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.isPlaying == false { self?.togglePause() } }; return .success }
        center.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.isPlaying == true { self?.togglePause() } }; return .success }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.togglePause() }; return .success }
        center.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        center.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Downloads recitations for offline listening, one surah at a time.
@MainActor
@Observable
final class DownloadService {
    private(set) var progress: [String: Double] = [:]
    /// Why the last download stopped short (no connection, or files the hosts did not serve).
    var lastFailure: String?
    private var tasks: [String: Task<Void, Never>] = [:]

    nonisolated static var root: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Recitations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated static func localFile(reciterID: String, surah: Int, ayah: Int) -> URL? {
        root.appendingPathComponent(reciterID, isDirectory: true)
            .appendingPathComponent(String(format: "%03d%03d.mp3", surah, ayah))
    }

    static func key(_ reciter: Reciter, _ surah: Int) -> String { "\(reciter.id)-\(surah)" }

    func isDownloaded(_ reciter: Reciter, surah: Int, ayahCount: Int) -> Bool {
        (1...max(1, ayahCount)).allSatisfy { a in
            Self.localFile(reciterID: reciter.id, surah: surah, ayah: a).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }
    }

    func download(_ reciter: Reciter, surah: Int, ayahCount: Int) {
        let key = Self.key(reciter, surah)
        guard tasks[key] == nil else { return }
        lastFailure = nil
        guard Connectivity.shared.isOnline else { report(L10n.t("offline.downloadNeedsConnection")); return }
        progress[key] = 0
        tasks[key] = Task {
            let dir = Self.root.appendingPathComponent(reciter.id, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // The basmala recited before the surah is Al-Fatiha's first ayah.
            var files = (1...ayahCount).map { (surah, $0) }
            if surah != 1, surah != 9 { files.insert((1, 1), at: 0) }
            var done = 0
            var missing = 0
            for (s, a) in files {
                if Task.isCancelled { break }
                defer { done += 1; progress[key] = Double(done) / Double(files.count) }
                guard let target = Self.localFile(reciterID: reciter.id, surah: s, ayah: a) else { continue }
                if FileManager.default.fileExists(atPath: target.path) { continue }
                var saved = false
                for remote in reciter.urls(surah: s, ayah: a) {
                    guard let result = try? await URLSession.shared.download(from: remote),
                          (result.1 as? HTTPURLResponse)?.statusCode == 200 else { continue }
                    try? FileManager.default.removeItem(at: target)
                    if (try? FileManager.default.moveItem(at: result.0, to: target)) != nil { saved = true; break }
                }
                if !saved {
                    missing += 1
                    // No connection: stop instead of trying every remaining ayah.
                    if !Connectivity.shared.isOnline { break }
                }
            }
            let cancelled = Task.isCancelled
            tasks[key] = nil
            progress[key] = nil
            if !cancelled && missing > 0 {
                DiagnosticLog.shared.record("downloads", "\(reciter.id) surah \(surah): \(missing) files missing")
                report(Connectivity.shared.isOnline ? L10n.t("quran.downloadIncomplete") : L10n.t("offline.downloadStopped"))
            }
        }
    }

    private func report(_ message: String) {
        lastFailure = message
        if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(message) }
    }

    func cancel(_ reciter: Reciter, surah: Int) {
        let key = Self.key(reciter, surah)
        tasks[key]?.cancel(); tasks[key] = nil; progress[key] = nil
    }

    func delete(_ reciter: Reciter) {
        try? FileManager.default.removeItem(at: Self.root.appendingPathComponent(reciter.id, isDirectory: true))
    }

    func usedBytes() -> Int64 {
        guard let e = FileManager.default.enumerator(at: Self.root, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in e { total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return total
    }
}
