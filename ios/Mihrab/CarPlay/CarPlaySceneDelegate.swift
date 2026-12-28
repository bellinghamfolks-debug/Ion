import CarPlay
import Foundation
import PrayerKit
import UIKit

/// The CarPlay screen: the next prayer, resuming the recitation, and the surahs to listen to.
///
/// It needs Apple's CarPlay audio entitlement, which is granted per developer account. Until then
/// this scene is not declared in Info.plist and never runs; docs/CARPLAY.md has the two lines to
/// add once Apple approves. Lock-screen controls already show in the car without it.
@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CPInterfaceController?
    private static let player = AudioPlayerService()

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        controller = interfaceController
        interfaceController.setRootTemplate(CPTabBarTemplate(templates: [prayers(), quran()]), animated: false, completion: nil)
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        controller = nil
    }

    private func prayers() -> CPListTemplate {
        let settings = SharedStore.shared.settings
        var items: [CPListItem] = []
        if let m = ScheduleEngine.moment(at: Date(), settings: settings) {
            items = Prayer.allCases.map { p in
                CPListItem(text: p == m.next ? L10n.t("home.nextPrayer", p.localizedName) : p.localizedName,
                           detailText: TimeText.time(m.today.time(for: p), zone: m.timeZone, settings: settings))
            }
        }
        let list = CPListTemplate(title: L10n.t("tab.prayer"), sections: [CPListSection(items: items)])
        list.tabImage = UIImage(systemName: "clock")
        return list
    }

    private func quran() -> CPListTemplate {
        let store = try? QuranStore(url: QuranStore.installedURL)
        let reciters = ContentRepository.shared.reciters
        let reciter = reciters.first { $0.id == UserDefaults.standard.string(forKey: "quran.reciter") } ?? reciters.first
        let items = (store?.surahs ?? []).prefix(CPListTemplate.maximumItemCount - 1).map { s -> CPListItem in
            let item = CPListItem(text: s.localizedName, detailText: reciter?.localizedName)
            item.handler = { [weak self] _, done in
                Task { @MainActor in
                    if let reciter { Self.player.play(surah: s.id, from: 1, to: s.ayahCount, reciter: reciter) }
                    _ = try? await self?.controller?.pushTemplate(CPNowPlayingTemplate.shared, animated: true)
                    done()
                }
            }
            return item
        }
        let list = CPListTemplate(title: L10n.t("tab.quran"), sections: [CPListSection(items: Array(items))])
        list.tabImage = UIImage(systemName: "book")
        return list
    }
}
