import Foundation
import Network
import Observation
import SwiftUI
import UIKit
import PrayerKit

/// Whether the device can reach the internet, for the screens that need it (recitation,
/// downloads, translations and tafsir, the assistant, metal prices, sending a report, city
/// search). Everything else in the app works offline and says nothing.
@MainActor
@Observable
final class Connectivity {
    static let shared = Connectivity()

    private(set) var isOnline = true
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in Connectivity.shared.update(online) }
        }
        monitor.start(queue: DispatchQueue(label: "mihrab.connectivity")) // l10n-ignore (queue label)
    }

    private func update(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        DiagnosticLog.shared.record("network", online ? "connection back" : "no connection")
    }

    /// Errors that mean the device has no connection at all.
    nonisolated static func isOffline(_ error: Error) -> Bool {
        let codes: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
                                         .internationalRoamingOff, .callIsActive]
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && codes.contains(URLError.Code(rawValue: ns.code))
    }

    /// Errors that mean the connection is too weak or the service did not answer.
    nonisolated static func isWeak(_ error: Error) -> Bool {
        let codes: Set<URLError.Code> = [.timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .secureConnectionFailed]
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && codes.contains(URLError.Code(rawValue: ns.code))
    }

    /// What to tell the user about a failed request: no connection, a weak one, or `otherwise`.
    static func message(for error: Error?, otherwise key: String) -> String {
        if !shared.isOnline || error.map(isOffline) == true { return L10n.t("offline.error") }
        if error.map(isWeak) == true { return L10n.t("offline.weak") }
        return L10n.t(key)
    }
}

/// The notice at the top of a screen that needs the internet, shown only while there is none.
/// VoiceOver hears it when the screen opens offline, when the connection drops, and when it is back.
struct OfflineNotice: ViewModifier {
    let reasonKey: String
    let active: Bool
    @State private var connectivity = Connectivity.shared
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if active && !connectivity.isOnline {
                    OfflineBanner(reasonKey: reasonKey)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: connectivity.isOnline)
            .onAppear {
                visible = true
                if active && !connectivity.isOnline { announce(online: false) }
            }
            .onDisappear { visible = false }
            .onChange(of: connectivity.isOnline) { _, online in
                if visible && active { announce(online: online) }
            }
    }

    private func announce(online: Bool) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        SpeechService.shared.say(online ? L10n.t("offline.restored") : L10n.t("offline.title") + ". " + L10n.t(reasonKey))
    }
}

struct OfflineBanner: View {
    let reasonKey: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "wifi.slash").font(.body.weight(.semibold)).foregroundStyle(MihrabPalette.redAdaptive)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("offline.title").font(.subheadline.weight(.semibold))
                Text(LocalizedStringKey(reasonKey)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(MihrabPalette.surfaceRaised)
        .overlay(alignment: .bottom) { Rectangle().fill(MihrabPalette.terracotta.opacity(0.45)).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offline.banner") // l10n-ignore (UI test identifier)
    }
}

extension View {
    /// Marks a screen that needs the internet; `reasonKey` says what does not work offline.
    func offlineNotice(_ reasonKey: String, active: Bool = true) -> some View {
        modifier(OfflineNotice(reasonKey: reasonKey, active: active))
    }
}
