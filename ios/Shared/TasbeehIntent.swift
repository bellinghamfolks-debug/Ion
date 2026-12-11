#if os(iOS)
import AppIntents
import WidgetKit

/// Counts one dhikr from the Home Screen or Lock Screen widget, into the same store the app uses.
struct IncrementTasbeehIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.tasbeehCount.title"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        let store = TasbeehStore.shared
        store.add(1, to: store.selectedID)
        return .result()
    }
}
#endif
