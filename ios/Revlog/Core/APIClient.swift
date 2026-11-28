import Foundation

struct APIError: LocalizedError {
    let message: String
    let status: Int

    var errorDescription: String? { message }

    static let offline = APIError(
        message: "Can't reach Revlog. Check your connection and try again.",
        status: 0
    )
}

// For calls whose response body doesn't matter.
nonisolated struct Empty: Codable, Sendable {}

private nonisolated struct ErrorBody: Decodable {
    let error: String
}

private nonisolated struct RefreshBody: Encodable {
    let refreshToken: String
}

final class APIClient {
    static let shared = APIClient()

    // Called when the server rejects the refresh token and the session is gone.
    var onSignedOut: () -> Void = {}

    private(set) var tokens: Tokens? = TokenStore.load()
    private var refreshing: Task<Bool, Never>?
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    var isSignedIn: Bool { tokens != nil }

    func accept(_ tokens: Tokens) {
        self.tokens = tokens
        TokenStore.save(tokens)
    }

    func forget() {
        tokens = nil
        TokenStore.clear()
    }

    /// Paths are relative to /api/v1, without a leading slash: "vehicles", "auth/signin".
    func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: (any Encodable)? = nil
    ) async throws -> T {
        if let tokens, tokens.expiringSoon { _ = await refresh() }
        let hadSession = tokens != nil

        var (data, response) = try await send(path, method: method, body: body)
        if response.statusCode == 401, hadSession, await refresh() {
            (data, response) = try await send(path, method: method, body: body)
        }

        guard (200..<300).contains(response.statusCode) else {
            let message = (try? decoder.decode(ErrorBody.self, from: data))?.error
            throw APIError(
                message: message ?? "Something went wrong. Try again.",
                status: response.statusCode
            )
        }
        if let empty = Empty() as? T { return empty }
        return try decoder.decode(T.self, from: data)
    }

    private func send(
        _ path: String,
        method: String,
        body: (any Encodable)?,
        authorized: Bool = true
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: Config.apiURL.appending(path: path))
        request.httpMethod = method
        if authorized, let token = tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.offline }
            return (data, http)
        } catch let error as APIError {
            throw error
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw APIError.offline
        }
    }

    // Refresh tokens work once, so parallel requests share a single refresh.
    private func refresh() async -> Bool {
        if let refreshing { return await refreshing.value }
        let task = Task { await performRefresh() }
        refreshing = task
        defer { refreshing = nil }
        return await task.value
    }

    private func performRefresh() async -> Bool {
        guard let refreshToken = tokens?.refreshToken,
              let (data, response) = try? await send(
                  "auth/refresh",
                  method: "POST",
                  body: RefreshBody(refreshToken: refreshToken),
                  authorized: false
              )
        else { return false }

        guard response.statusCode == 200 else {
            // Only a rejected token ends the session; a server hiccup can be retried.
            if response.statusCode == 401 {
                forget()
                onSignedOut()
            }
            return false
        }
        guard let next = try? decoder.decode(Tokens.self, from: data) else { return false }
        accept(next)
        return true
    }
}
