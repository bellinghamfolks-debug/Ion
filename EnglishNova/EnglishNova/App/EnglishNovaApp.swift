import SwiftUI

@main
struct EnglishNovaApp: App {
    @StateObject private var container = AppContainer.live()

    init() {
        #if DEBUG
        GuideShots.setUp()
        #endif
        DiagnosticsCenter.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(container)
                .environmentObject(container.settings)
                .environmentObject(container.session)
                .environmentObject(container.networkMonitor)
                .environmentObject(container.speechService)
                .environmentObject(container.textToSpeech)
                .environmentObject(container.reminderService)
                .environmentObject(container.accountService)
                .environmentObject(container.progressSyncService)
                .environment(\.layoutDirection, container.settings.interfaceLanguage == .arabic ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: container.settings.interfaceLanguage == .arabic ? "ar" : "en"))
        }
    }
}
