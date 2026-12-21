import AuthenticationServices
import Foundation
import UIKit

/// Google sign-in through the EnglishNova server.
///
/// The app carries no Google identifiers. It opens the server's start address in
/// the system sign-in sheet; Google returns the identity to the server, which
/// verifies it, opens a session and sends the session token back to
/// `englishnova://auth/google`.
enum GoogleWebSignInOutcome: Equatable {
    case token(String)
    case cancelled
    case failed(String)

    static let callbackScheme = "englishnova"

    /// Reads the server's answer from the callback address.
    static func parse(_ url: URL) -> GoogleWebSignInOutcome {
        guard url.scheme?.lowercased() == callbackScheme,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return .failed("invalid_callback")
        }
        let value = { (name: String) in items.first(where: { $0.name == name })?.value ?? "" }
        let token = value("token").trimmingCharacters(in: .whitespacesAndNewlines)
        if token.count >= 32 { return .token(token) }
        let error = value("error")
        if error == "cancelled" { return .cancelled }
        return .failed(error.isEmpty ? "invalid_callback" : error)
    }

    /// The server address that starts the flow.
    static func startURL(baseURL: URL) -> URL {
        baseURL.appendingPathComponent("auth/google/start")
    }
}

@MainActor
final class GoogleWebSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func signIn(startURL: URL) async -> GoogleWebSignInOutcome {
        await withCheckedContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: startURL,
                callbackURLScheme: GoogleWebSignInOutcome.callbackScheme
            ) { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: GoogleWebSignInOutcome.parse(callbackURL))
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(returning: .cancelled)
                } else {
                    continuation.resume(returning: .failed("google_failed"))
                }
            }
            session.presentationContextProvider = self
            // Shares Safari's Google sign-in, so a learner already signed in to
            // Google only has to pick the account.
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                self.session = nil
                continuation.resume(returning: .failed("google_failed"))
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
