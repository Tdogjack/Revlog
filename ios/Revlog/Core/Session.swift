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

    private let api: APIClient

    init(api: APIClient = .shared) {
        self.api = api
        status = api.isSignedIn ? .signedIn : .signedOut
        api.onSignedOut = { [weak self] in
            self?.me = nil
            self?.status = .signedOut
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

    func loadMe() async {
        if let me = try? await api.request("me") as Me { self.me = me }
    }

    func signOut() async {
        // The phone forgets the session even if the server can't be reached.
        let _: Empty? = try? await api.request("auth/signout", method: "POST", body: Empty())
        api.forget()
        await ImageStore.shared.removeAll()
        me = nil
        status = .signedOut
    }
}
