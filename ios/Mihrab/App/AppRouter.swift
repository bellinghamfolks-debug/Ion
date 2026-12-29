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
    case guide(String)
    case hajj
    case ritualCounter(RitualCounter.Kind)
    case travel
    case recite(surah: Int, from: Int, to: Int)
    case hifz
    case meaningSearch(String)
    case askAyah(surah: Int, ayah: Int)
    case mushafCamera
    case voiceCommands
    case hadithCheck
    case groups
    case group(String)
    case kids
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

    /// The simplified home has one stack; everything opens on it.
    private var isSimple: Bool { UserDefaults.standard.bool(forKey: SimpleHomeView.storageKey) }

    func go(_ route: Route) {
        if isSimple { tab = .home; homePath = [route]; return }
        switch route {
        case .surah, .page, .khatma, .recite, .hifz, .meaningSearch, .askAyah, .mushafCamera:
            tab = .quran; quranPath = [route]
        case .adhkar, .duas, .tasbeeh, .trackers, .stats, .groups, .group, .kids, .hadithCheck:
            tab = .worship; worshipPath = [route]
        case .qibla, .monthlyTimes, .prayerSettings, .travel:
            tab = .prayer; prayerPath = [route]
        default:
            tab = .more; morePath = [route]
        }
    }

    /// Opens a screen inside the tab the user is already on, so Back returns to where they were.
    /// (`go` is for deep links, widgets and Siri, which choose the tab themselves.)
    func push(_ route: Route) {
        if isSimple { homePath.append(route); return }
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

    #if DEBUG
    /// With `-uitest.tour`, the UI tests name the next screen in a file of the simulator's Mac, so
    /// they walk through the whole app without starting it again.
    func followTour() async {
        guard ProcessInfo.processInfo.arguments.contains("-uitest.tour") else { return }
        var last = ""
        while !Task.isCancelled {
            let line = (try? String(contentsOfFile: "/tmp/mihrab-tour", encoding: .utf8)) ?? "" // l10n-ignore (test file)
            if line != last {
                last = line
                let name = line.split(separator: " ").first.map(String.init) ?? ""
                let start = ContinuousClock.now
                openForTesting(name)
                // This task runs on the main thread, so it goes on only when the screen is drawn.
                try? await Task.sleep(for: .milliseconds(900))
                // How long the main thread was held beyond the wait: a screen that is slow to open.
                let held = Int((ContinuousClock.now - start - .milliseconds(900)) / .milliseconds(1))
                let times = (try? String(contentsOfFile: "/tmp/mihrab-tour-times", encoding: .utf8)) ?? "" // l10n-ignore (test file)
                try? (times + "\(name)=\(held) ").write(toFile: "/tmp/mihrab-tour-times", atomically: true, encoding: .utf8) // l10n-ignore (test file)
                try? line.write(toFile: "/tmp/mihrab-tour-shown", atomically: true, encoding: .utf8) // l10n-ignore (test file)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// UI tests open any screen directly: `-uitest.open settings`.
    func openForTesting(_ screen: String? = nil) {
        let args = ProcessInfo.processInfo.arguments
        let named = args.firstIndex(of: "-uitest.open").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        guard let name = screen ?? named else { return }
        let routes: [String: Route] = [
            "settings": .settings, "notifications": .notificationSettings, "prayerSettings": .prayerSettings, "monthly": .monthlyTimes,
            "ramadan": .ramadan, "lastTen": .laylatAlQadr, "eid": .guide("eidFitr"), "zakat": .zakat, "calendar": .hijriCalendar,
            "hajj": .hajj, "umrah": .guide("umrah"), "tawaf": .ritualCounter(.tawaf), "sai": .ritualCounter(.sai), "travel": .travel,
            "khatma": .khatma, "hifz": .hifz, "recite": .recite(surah: 112, from: 1, to: 4), "meaning": .meaningSearch(""),
            "ask": .askAyah(surah: 2, ayah: 255), "scan": .mushafCamera, "voice": .voiceCommands, "hadith": .hadithCheck,
            "groups": .groups, "kids": .kids, "trackers": .trackers, "stats": .stats, "about": .about, "sources": .sources,
            "help": .help, "diagnostics": .diagnostics, "assistant": .assistant, "adhkar": .adhkar("morning"), "page": .page(3),
            "quranSettings": .quranSettings, "privacy": .privacy, "terms": .terms, "misbaha": .tasbeeh, "qibla": .qibla,
        ]
        if let route = routes[name] { go(route) } else if let tab = AppTab(rawValue: name) {
            self.tab = tab
            homePath = []; prayerPath = []; quranPath = []; worshipPath = []; morePath = []
        }
    }
    #endif

    func open(deepLink: String) {
        let parts = deepLink.split(separator: ":").map(String.init)
        switch parts.first {
        case "quran": go(.surah(Int(parts.dropFirst().first ?? "") ?? 1, ayah: parts.count > 2 ? Int(parts[2]) : nil))
        case "adhkar": go(.adhkar(parts.dropFirst().first ?? "morning"))
        case "dua": go(.duas(parts.dropFirst().first ?? "quranic"))
        case "qibla": go(.qibla)
        case "tasbeeh": go(.tasbeeh)
        case "ramadan": go(.ramadan)
        case "hajj": go(.hajj)
        case "travel": go(.travel)
        case "voice": go(.voiceCommands)
        case "group": go(parts.count > 1 ? .group(parts[1].uppercased()) : .groups)
        case "guide": go(.guide(parts.count > 1 ? parts[1] : "umrah"))
        case "prayer": tab = .prayer
        default: tab = .home
        }
    }
}
