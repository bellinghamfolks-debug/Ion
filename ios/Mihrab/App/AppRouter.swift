import Foundation
import Observation
import PrayerKit

enum AppTab: String, Hashable, CaseIterable {
    case home, prayer, quran, worship, more
}

enum Route: Hashable {
    case surah(Int, ayah: Int?)
    case page(Int)
    case adhkar(String)
    case duas(String)
    case tasbeeh
    case qibla
    case hijriCalendar
    case monthlyTimes
    case ramadan
    case zakat
    case assistant
    case settings
    case notificationSettings
    case prayerSettings
    case sources
    case announcements
    case khatma
    case trackers
    case stats
    case privacy
    case terms
    case diagnostics
    case help
    case about
    case zakatFitr
    case laylatAlQadr
    case translations
    case reciterDownloads
    case quranSettings
    case prayerAlert(Prayer)
}

/// Central navigation state, so notifications, widgets, Siri and deep links can open any screen.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    var tab: AppTab = .home
    var homePath: [Route] = []
    var prayerPath: [Route] = []
    var quranPath: [Route] = []
    var worshipPath: [Route] = []
    var morePath: [Route] = []
    /// Set when the user tapped "I prayed" on a notification; handled once the store is ready.
    var pendingPrayerLog: (Prayer, Date)?

    func go(_ route: Route) {
        switch route {
        case .surah, .page, .khatma:
            tab = .quran; quranPath = [route]
        case .adhkar, .duas, .tasbeeh, .trackers, .stats:
            tab = .worship; worshipPath = [route]
        case .qibla, .monthlyTimes, .prayerSettings:
            tab = .prayer; prayerPath = [route]
        default:
            tab = .more; morePath = [route]
        }
    }

    /// Opens a screen inside the tab the user is already on, so Back returns to where they were.
    /// (`go` is for deep links, widgets and Siri, which choose the tab themselves.)
    func push(_ route: Route) {
        switch tab {
        case .home: homePath.append(route)
        case .prayer: prayerPath.append(route)
        case .quran: quranPath.append(route)
        case .worship: worshipPath.append(route)
        case .more: morePath.append(route)
        }
    }

    /// mihrab://quran/18, mihrab://adhkar/morning, mihrab://qibla, mihrab://tasbeeh …
    func open(url: URL) {
        guard url.scheme == "mihrab" else { return }
        let parts = [url.host ?? ""] + url.pathComponents.filter { $0 != "/" }
        open(deepLink: parts.joined(separator: ":"))
    }

    func open(deepLink: String) {
        let parts = deepLink.split(separator: ":").map(String.init)
        switch parts.first {
        case "quran": go(.surah(Int(parts.dropFirst().first ?? "") ?? 1, ayah: parts.count > 2 ? Int(parts[2]) : nil))
        case "adhkar": go(.adhkar(parts.dropFirst().first ?? "morning"))
        case "dua": go(.duas(parts.dropFirst().first ?? "quranic"))
        case "qibla": go(.qibla)
        case "tasbeeh": go(.tasbeeh)
        case "ramadan": go(.ramadan)
        case "prayer": tab = .prayer
        default: tab = .home
        }
    }
}
