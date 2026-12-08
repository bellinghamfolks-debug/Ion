import Foundation
import UIKit
import AudioToolbox
import UserNotifications

@MainActor
enum OperationFeedback {
    static func play(_ event: Event, theme: SoundTheme) {
        guard theme != .off else { return }
        switch theme {
        case .off:
            break
        case .gentle:
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(event == .failed ? .error : (event == .completed ? .success : .warning))
        case .clear:
            AudioServicesPlaySystemSound(event == .completed ? 1025 : (event == .failed ? 1073 : 1104))
        case .tactile:
            let generator = UIImpactFeedbackGenerator(style: event == .progress ? .light : .heavy)
            generator.impactOccurred()
        }
    }

    /// A short sound, distinct for each stage, when that stage is done:
    /// upload, reading, checking, writing. The finish keeps its own sound.
    static func stageFinished(_ step: JobStep, theme: SoundTheme) {
        switch theme {
        case .off:
            return
        case .clear:
            let sounds: [JobStep: SystemSoundID] = [.upload: 1057, .read: 1054, .verify: 1052, .writeWord: 1103, .download: 1025]
            AudioServicesPlaySystemSound(sounds[step] ?? 1104)
        case .gentle, .tactile:
            // Haptics: one tap per finished stage number (1 to 4 taps).
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.prepare()
            for index in 0...min(3, step.rawValue) {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.18) {
                    generator.impactOccurred()
                }
            }
        }
    }

    static func selectionChanged() {
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    static func warningImpact() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.warning)
    }

    static func requestNotificationPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    enum Event { case progress, paused, completed, failed }
}

