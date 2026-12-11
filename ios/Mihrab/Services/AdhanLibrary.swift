import Foundation
import UserNotifications
import AVFoundation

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
/// the app bundle or in Library/Sounds; otherwise it falls back to the default sound. A full-length
/// adhan therefore cannot play from a notification. The app ships only an original chime;
/// recorded adhans are added from the admin dashboard once their rights are cleared, and then
/// downloaded here as ≤30 s clips.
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
