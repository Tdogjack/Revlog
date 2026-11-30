import AuthenticationServices
import CryptoKit
import Foundation

// Sign in with Apple and Google, the same way the Expo app did, against
// /auth/apple and /auth/oauth.
enum ProviderSignIn {
    static func randomHex(_ bytes: Int) -> String {
        var data = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes, &data)
        return data.map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Base64URL(_ text: String) -> String {
        Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    struct Failed: LocalizedError {
        var errorDescription: String? { "Couldn't sign you in with that account. Try again, or use your email." }
    }

    /// Apple gets a hash of the nonce and the server gets the nonce itself, so
    /// a stolen token can't be replayed.
    static func apple(identityToken: Data?, nonce: String) async throws -> Tokens {
        struct Body: Encodable { let idToken: String; let nonce: String }
        guard let identityToken, let token = String(data: identityToken, encoding: .utf8) else { throw Failed() }
        return try await APIClient.shared.request("auth/apple", method: "POST", body: Body(idToken: token, nonce: nonce))
    }

    /// Google in the system's secure sign-in browser, with Revlog's own iOS
    /// client so Google's page names Revlog. Servers without that client answer
    /// 404, and the Supabase flow runs instead. Nil when closed.
    static func google() async throws -> Tokens? {
        struct Start: Decodable { let url: URL; let scheme: String }
        struct Body: Encodable { let code: String; let codeVerifier: String; let nonce: String }
        let verifier = randomHex(32)
        let nonce = randomHex(32)
        var parts = URLComponents()
        parts.queryItems = [
            URLQueryItem(name: "codeChallenge", value: sha256Base64URL(verifier)),
            URLQueryItem(name: "nonce", value: sha256Hex(nonce)),
        ]
        let start: Start
        do {
            start = try await APIClient.shared.request("auth/google\(parts.percentEncodedQuery.map { "?\($0)" } ?? "")")
        } catch let error as APIError where error.status == 404 {
            return try await googleThroughSupabase()
        }
        guard let callback = try await BrowserSession.run(start.url, scheme: start.scheme) else { return nil }
        let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "code" }?.value
        guard let code else { throw Failed() }
        return try await APIClient.shared.request(
            "auth/google", method: "POST", body: Body(code: code, codeVerifier: verifier, nonce: nonce)
        )
    }

    /// The older flow through Supabase's sign-in page, which shows its address.
    private static func googleThroughSupabase() async throws -> Tokens? {
        struct Start: Decodable { let url: URL }
        struct Body: Encodable { let code: String; let codeVerifier: String }
        let verifier = randomHex(32)
        let redirect = "revlog://auth-callback"
        var parts = URLComponents()
        parts.queryItems = [
            URLQueryItem(name: "provider", value: "google"),
            URLQueryItem(name: "redirectTo", value: redirect),
            URLQueryItem(name: "codeChallenge", value: sha256Base64URL(verifier)),
        ]
        let start: Start = try await APIClient.shared.request("auth/oauth\(parts.percentEncodedQuery.map { "?\($0)" } ?? "")")
        guard let callback = try await BrowserSession.run(start.url, scheme: "revlog") else { return nil }
        let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "code" }?.value
        guard let code else { throw Failed() }
        return try await APIClient.shared.request("auth/oauth", method: "POST", body: Body(code: code, codeVerifier: verifier))
    }
}

private final class BrowserSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    private static var current: BrowserSession?
    private var session: ASWebAuthenticationSession?

    static func run(_ url: URL, scheme: String) async throws -> URL? {
        try await withCheckedThrowingContinuation { continuation in
            let holder = BrowserSession()
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(scheme)) { callback, error in
                current = nil
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(returning: nil)
                } else if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: callback)
                }
            }
            session.presentationContextProvider = holder
            holder.session = session
            current = holder
            session.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let window = scenes.compactMap(\.keyWindow).first { return window }
        guard let scene = scenes.first else { preconditionFailure("No window to show sign-in in.") }
        return ASPresentationAnchor(windowScene: scene)
    }
}
