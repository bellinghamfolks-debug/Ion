import Foundation
import AVFoundation
import MediaPlayer
import Observation
import OSLog

/// Verse-by-verse recitation with repeat, range and speed controls, background playback
/// (UIBackgroundModes audio) and Now Playing / remote control support.
@MainActor
@Observable
final class AudioPlayerService {
    struct Track: Equatable { let surah: Int; let ayah: Int }

    private(set) var current: Track?
    private(set) var isPlaying = false
    private(set) var queue: [Track] = []
    private(set) var reciter: Reciter?
    private(set) var errorMessage: String?

    var rate: Float = 1.0 { didSet { if isPlaying { player?.rate = rate } } }
    /// Times each ayah is repeated (memorization).
    var verseRepeat = 1
    /// Times the whole range is repeated.
    var rangeRepeat = 1
    /// Stop playback after this many minutes (sleep timer), or nil.
    var sleepTimerMinutes: Int? { didSet { scheduleSleepTimer() } }

    private var player: AVPlayer?
    private var index = 0
    private var verseCount = 0
    private var rangeCount = 0
    private var endObserver: NSObjectProtocol?
    private var sleepTask: Task<Void, Never>?
    private let log = Logger(subsystem: "Mihrab", category: "audio")
    var surahNameProvider: (Int) -> String = { "\($0)" }

    init() { setupRemoteCommands() }

    func play(surah: Int, from ayah: Int, to last: Int, reciter: Reciter) {
        self.reciter = reciter
        queue = (ayah...max(ayah, last)).map { Track(surah: surah, ayah: $0) }
        index = 0; verseCount = 0; rangeCount = 0
        errorMessage = nil
        activateSession()
        playCurrent()
    }

    func togglePause() {
        guard let player else { return }
        if isPlaying { player.pause(); isPlaying = false } else { player.playImmediately(atRate: rate); isPlaying = true }
        updateNowPlaying()
    }

    func stop() {
        player?.pause()
        player = nil
        isPlaying = false
        current = nil
        queue = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func next() { guard !queue.isEmpty else { return }; index = min(index + 1, queue.count - 1); verseCount = 0; playCurrent() }
    func previous() { guard !queue.isEmpty else { return }; index = max(index - 1, 0); verseCount = 0; playCurrent() }

    private func activateSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { log.error("session: \(error.localizedDescription)") }
    }

    private func playCurrent() {
        guard index < queue.count, let reciter else { return }
        let track = queue[index]
        current = track
        let url = DownloadService.localFile(reciterID: reciter.id, surah: track.surah, ayah: track.ayah)
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? reciter.url(surah: track.surah, ayah: track.ayah)
        guard let url else { errorMessage = L10n.t("audio.error"); return }
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = .timeDomain
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.itemFinished() }
        }
        if player == nil { player = AVPlayer() }
        player?.replaceCurrentItem(with: item)
        player?.playImmediately(atRate: rate)
        isPlaying = true
        updateNowPlaying()
    }

    private func itemFinished() {
        verseCount += 1
        if verseCount < max(1, verseRepeat) { player?.seek(to: .zero); player?.playImmediately(atRate: rate); return }
        verseCount = 0
        if index + 1 < queue.count { index += 1; playCurrent(); return }
        rangeCount += 1
        if rangeCount < max(1, rangeRepeat) { index = 0; playCurrent(); return }
        isPlaying = false
        updateNowPlaying()
    }

    private func scheduleSleepTimer() {
        sleepTask?.cancel()
        guard let minutes = sleepTimerMinutes else { return }
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.stop() }
        }
    }

    private func updateNowPlaying() {
        guard let current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "\(surahNameProvider(current.surah)) • \(current.ayah)",
            MPMediaItemPropertyArtist: reciter?.localizedName ?? "",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
        ]
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.togglePause() }; return .success }
        center.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.togglePause() }; return .success }
        center.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        center.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
    }
}

/// Downloads recitations for offline listening, one surah at a time.
@MainActor
@Observable
final class DownloadService {
    private(set) var progress: [String: Double] = [:]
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
        progress[key] = 0
        tasks[key] = Task {
            let dir = Self.root.appendingPathComponent(reciter.id, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for a in 1...ayahCount {
                if Task.isCancelled { break }
                guard let remote = reciter.url(surah: surah, ayah: a),
                      let target = Self.localFile(reciterID: reciter.id, surah: surah, ayah: a) else { continue }
                if FileManager.default.fileExists(atPath: target.path) { progress[key] = Double(a) / Double(ayahCount); continue }
                if let result = try? await URLSession.shared.download(from: remote),
                   (result.1 as? HTTPURLResponse)?.statusCode == 200 {
                    try? FileManager.default.moveItem(at: result.0, to: target)
                }
                progress[key] = Double(a) / Double(ayahCount)
            }
            tasks[key] = nil
            progress[key] = nil
        }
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
