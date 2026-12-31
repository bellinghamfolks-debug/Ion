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
                .modifier(LanguageDirection(settings: container.settings))
        }
    }
}

/// Watches the language itself: the container does not announce changes inside the settings.
private struct LanguageDirection: ViewModifier {
    @ObservedObject var settings: AppSettings

    func body(content: Content) -> some View {
        content
            .environment(\.layoutDirection, settings.interfaceLanguage == .arabic ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: settings.interfaceLanguage.rawValue))
    }
}
