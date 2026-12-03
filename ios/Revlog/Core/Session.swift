import Foundation
import Observation

private nonisolated struct SignInBody: Encodable {
    let email: String
    let password: String
}

@Observable
final class Session {
    enum Status {
        case signedIn
        case signedOut
    }

    private(set) var status: Status
    private(set) var me: Me?
    // Set when the profile couldn't load and there's none to show yet.
    private(set) var meError: String?

    private let api: APIClient

    init(api: APIClient = .shared) {
        self.api = api
        status = api.isSignedIn ? .signedIn : .signedOut
        api.onSignedOut = { [weak self] in
            self?.me = nil
            self?.status = .signedOut
            WidgetSync.clear()
            Task { await ImageStore.shared.removeAll() }
        }
    }

    func signIn(email: String, password: String) async throws {
        let tokens: Tokens = try await api.request(
            "auth/signin",
            method: "POST",
            body: SignInBody(email: email, password: password)
        )
        api.accept(tokens)
        status = .signedIn
    }

    // For Apple and Google, which hand back tokens of their own.
    func signIn(with tokens: Tokens) {
        api.accept(tokens)
        status = .signedIn
    }

    /// True when the account is signed in; false when the email needs confirming first.
    func signUp(email: String, password: String, username: String, agreed: Bool) async throws -> Bool {
        struct Body: Encodable { let email, password, username: String; let agree: Bool }
        struct Result: Decodable { let tokens: Tokens? }
        let result: Result = try await api.request(
            "auth/signup",
            method: "POST",
            body: Body(email: email, password: password, username: username, agree: agreed)
        )
        guard let tokens = result.tokens else { return false }
        signIn(with: tokens)
        return true
    }

    func loadMe() async {
        do {
            me = try await api.request("me") as Me
            meError = nil
        } catch is CancellationError {
            return
        } catch {
            // Keep showing the profile already loaded if a refresh fails.
            if me == nil { meError = error.localizedDescription }
        }
    }

    func chooseUsername(_ username: String) async throws {
        struct Body: Encodable { let username: String }
        let _: Empty = try await api.request("me/username", method: "POST", body: Body(username: username))
        await loadMe()
    }

    // The server crops it to a square from the middle.
    func setAvatar(_ photo: UploadPhoto) async throws {
        struct Result: Decodable { let avatarUrl: URL? }
        let result: Result = try await api.upload("me/avatar", photo: photo)
        me?.avatarUrl = result.avatarUrl
    }

    func removeAvatar() async throws {
        let _: Empty = try await api.request("me/avatar", method: "DELETE")
        me?.avatarUrl = nil
    }

    // The switch moves right away; it goes back only if the server says no.
    func setAiConsent(_ allowed: Bool) async throws {
        me?.aiConsent = allowed
        do {
            let _: Empty = try await api.request("me/ai-consent", method: allowed ? "POST" : "DELETE", body: Empty())
        } catch {
            // A later tap may have changed it again; only undo this one.
            if me?.aiConsent == allowed { me?.aiConsent = !allowed }
            throw error
        }
    }

    /// True when the email was already confirmed, so no link was sent.
    func resendConfirmation() async throws -> Bool {
        struct Result: Decodable { let alreadyConfirmed: Bool }
        let result: Result = try await api.request("me/resend-confirmation", method: "POST", body: Empty())
        if result.alreadyConfirmed { await loadMe() }
        return result.alreadyConfirmed
    }

    // Both app stores require deleting the account inside the app.
    func deleteAccount(confirm: String) async throws {
        struct Body: Encodable { let confirm: String }
        let _: Empty = try await api.request("me", method: "DELETE", body: Body(confirm: confirm))
        api.forget()
        WidgetSync.clear()
        await ImageStore.shared.removeAll()
        me = nil
        status = .signedOut
    }

    func signOut() async {
        // So this phone stops getting the account's reminders.
        await PushNotifications.shared.unregister()
        // The phone forgets the session even if the server can't be reached.
        let _: Empty? = try? await api.request("auth/signout", method: "POST", body: Empty())
        api.forget()
        WidgetSync.clear()
        await ImageStore.shared.removeAll()
        me = nil
        status = .signedOut
    }
}
