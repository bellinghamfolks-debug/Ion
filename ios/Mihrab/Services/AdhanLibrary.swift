import Foundation
import UserNotifications
import AVFoundation
import Observation

/// A sound that can be used for prayer alerts.
struct AdhanSound: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let titleKey: String?
    let title: String?
    /// File name inside the bundle or Library/Sounds (≤ 30 seconds, CAF/WAV/AIFF), or nil for the system sound.
    let fileName: String?
    let license: String?

    var displayName: String { titleKey.map(L10n.t) ?? title ?? id }
}

/// Manages alert sounds.
///
/// iOS plays a custom notification sound only if it is shorter than 30 seconds and stored in
/// the app bundle or in Library/Sounds. So each bundled adhan comes as a 29-second clip with a
/// fade for the notification, and a full recording that `FullAdhanPlayer` plays in the app when
/// the notification is opened or arrives while the app is open.
///
/// The bundled adhans are freely licensed recordings from Wikimedia Commons (CC0 and
/// CC BY-SA 4.0); their credits are listed below and on the Sources page.
final class AdhanLibrary: @unchecked Sendable {
    static let shared = AdhanLibrary()
    private let registryKey = "adhan.downloaded"

    static var soundsDirectory: URL {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    let builtIn: [AdhanSound] = [
        AdhanSound(id: "default", titleKey: "sound.system", title: nil, fileName: nil, license: nil),
        AdhanSound(id: "adhan_beautiful", titleKey: "sound.adhan.beautiful", title: nil, fileName: "adhan_beautiful.caf",
                   license: "Wikimedia Commons · Adam-synagda · CC0"),
        AdhanSound(id: "adhan_azeez", titleKey: "sound.adhan.azeez", title: nil, fileName: "adhan_azeez.caf",
                   license: "Wikimedia Commons · Aaqib Azeez (uploaded by Atcovi) · CC0"),
        AdhanSound(id: "adhan_andrewler", titleKey: "sound.adhan.andrewler", title: nil, fileName: "adhan_andrewler.caf",
                   license: "Wikimedia Commons · Andrewler · CC BY-SA 4.0"),
        AdhanSound(id: "mihrab_chime", titleKey: "sound.chime", title: nil, fileName: "mihrab_chime.wav",
                   license: "Original sound generated for this app"),
        AdhanSound(id: "silent", titleKey: "sound.silent", title: nil, fileName: nil, license: nil),
    ]

    var downloaded: [AdhanSound] {
        guard let data = UserDefaults.standard.data(forKey: registryKey),
              let list = try? JSONDecoder().decode([AdhanSound].self, from: data) else { return [] }
        return list.filter { s in
            s.fileName.map { FileManager.default.fileExists(atPath: Self.soundsDirectory.appendingPathComponent($0).path) } ?? false
        }
    }

    var all: [AdhanSound] { builtIn + downloaded }

    func registerDownloaded(key: String, title: String?, license: String?) {
        let file = (key as NSString).lastPathComponent
        let id = (file as NSString).deletingPathExtension
        var list = downloaded.filter { $0.id != id }
        list.append(AdhanSound(id: id, titleKey: nil, title: title ?? id, fileName: file, license: license))
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: registryKey) }
    }

    func sound(id: String) -> AdhanSound? { all.first { $0.id == id } }

    /// The full-length recording for a bundled adhan, if there is one.
    func fullRecording(for id: String?) -> URL? {
        guard let id, id.hasPrefix("adhan_") else { return nil }
        return Bundle.main.url(forResource: "\(id)_full", withExtension: "m4a")
    }

    func notificationSound(for id: String?, timeSensitive: Bool) -> UNNotificationSound? {
        guard let id, id != "default" else { return .default }
        if id == "silent" { return nil }
        guard let file = sound(id: id)?.fileName else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(file))
    }

    /// Preview inside the app.
    private var previewPlayer: AVAudioPlayer?

    func preview(_ sound: AdhanSound) {
        stopPreview()
        guard let file = sound.fileName else { return }
        let url = Bundle.main.url(forResource: (file as NSString).deletingPathExtension,
                                  withExtension: (file as NSString).pathExtension)
            ?? Self.soundsDirectory.appendingPathComponent(file)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        previewPlayer = try? AVAudioPlayer(contentsOf: url)
        previewPlayer?.play()
    }

    func stopPreview() { previewPlayer?.stop(); previewPlayer = nil }
}


/// Plays the whole adhan inside the app: when an adhan notification is opened, or arrives while
/// the app is open. Shown with a stop control; stops when another recitation starts.
@MainActor
@Observable
final class FullAdhanPlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = FullAdhanPlayer()

    private(set) var isPlaying = false
    private(set) var prayerName: String?
    private var player: AVAudioPlayer?

    func play(soundID: String?, prayerName: String?) {
        guard let url = AdhanLibrary.shared.fullRecording(for: soundID) else { return }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.duckOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.play()
            player = p
            AnalyticsService.shared.count("adhan_full_play")
            isPlaying = true
            self.prayerName = prayerName
        } catch { isPlaying = false }
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        prayerName = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
