import AVFoundation
import Foundation
import UIKit

/// The one place that owns the app's audio session.
///
/// Rules:
/// - The app holds the audio session only while it is actually speaking,
///   listening or on a call. About a second after the last sound it lets go
///   and tells iOS, so the learner's music or podcast comes back by itself.
/// - Only the current owner may change or release the session, so the
///   microphone or a call can never silence speech that is playing.
/// - Interruptions (a song, a phone call, Siri) pause what is playing; when
///   they end the session is restored. If iOS resets its media services the
///   speech engines are rebuilt. No need to leave the app.
@MainActor
final class AudioCenter {
    static let shared = AudioCenter()

    enum Mode: Equatable {
        /// Lessons, stories, games: spoken audio that briefly lowers other audio.
        case playback
        /// Episodes, books and audio lessons: the app is the one playing, so the lock screen and earphone buttons control it.
        case longForm
        /// Speech recognition while the learner speaks.
        case recording
        /// A live call with the tutor (echo cancellation).
        case call
    }

    private(set) var mode: Mode?
    private(set) var isInterrupted = false
    private var activeUsers = 0
    private var releaseTask: Task<Void, Never>?
    private var interruptionHandlers: [UUID: () -> Void] = [:]
    private var resetHandlers: [UUID: () -> Void] = [:]
    private let session = AVAudioSession.sharedInstance()

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began
            Task { @MainActor in AudioCenter.shared.handleInterruption(began: began) }
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AudioCenter.shared.handleReset() }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            // Coming back from another app: forget any stale state.
            Task { @MainActor in AudioCenter.shared.isInterrupted = false }
        }
    }

    // MARK: Owning the session

    /// Takes the session for `mode`. Call `end()` once when that sound is over.
    @discardableResult
    func begin(_ mode: Mode) -> Bool {
        releaseTask?.cancel()
        releaseTask = nil
        activeUsers += 1
        isInterrupted = false
        do {
            if self.mode != mode || session.category != category(for: mode) {
                try configure(mode)
            }
            try session.setActive(true)
            self.mode = mode
            return true
        } catch {
            // One retry with a fresh configuration (another app may have just let go).
            do {
                try configure(mode)
                try session.setActive(true)
                self.mode = mode
                return true
            } catch {
                activeUsers = max(0, activeUsers - 1)
                return false
            }
        }
    }

    /// Gives the session back. When nothing else is playing, other audio resumes shortly after.
    func end() {
        activeUsers = max(0, activeUsers - 1)
        guard activeUsers == 0 else { return }
        releaseTask?.cancel()
        releaseTask = Task { @MainActor in
            // A short pause so consecutive sentences do not make other audio pump up and down.
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled, self.activeUsers == 0 else { return }
            try? self.session.setActive(false, options: [.notifyOthersOnDeactivation])
            self.mode = nil
        }
    }

    // MARK: Listeners

    /// Called when audio is interrupted, so the owner can stop or pause.
    @discardableResult
    func onInterruption(_ handler: @escaping () -> Void) -> UUID {
        let id = UUID()
        interruptionHandlers[id] = handler
        return id
    }

    /// Called after iOS rebuilt its audio system, so engines can be recreated.
    @discardableResult
    func onReset(_ handler: @escaping () -> Void) -> UUID {
        let id = UUID()
        resetHandlers[id] = handler
        return id
    }

    func remove(_ id: UUID) {
        interruptionHandlers[id] = nil
        resetHandlers[id] = nil
    }

    // MARK: Private

    private func category(for mode: Mode) -> AVAudioSession.Category {
        mode == .playback || mode == .longForm ? .playback : .playAndRecord
    }

    private func configure(_ mode: Mode) throws {
        switch mode {
        case .playback:
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        case .longForm:
            // Not mixable on purpose: iOS gives the lock-screen controls only to an app that owns the audio.
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
        case .recording:
            // .playAndRecord keeps output alive so the tutor's voice is heard while the mic listens.
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.duckOthers, .defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
        case .call:
            try session.setCategory(.playAndRecord, mode: .voiceChat,
                                    options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
        }
    }

    private func handleInterruption(began: Bool) {
        if began {
            isInterrupted = true
            activeUsers = 0
            mode = nil
            interruptionHandlers.values.forEach { $0() }
        } else {
            isInterrupted = false
            // The next sound re-activates the session; nothing is held meanwhile.
        }
    }

    private func handleReset() {
        activeUsers = 0
        mode = nil
        isInterrupted = false
        resetHandlers.values.forEach { $0() }
    }
}
