import Foundation

struct APIError: LocalizedError {
    let message: String
    let status: Int
    // Which row of a batch the error is about, when the server says.
    var rowKey: Int?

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
    let rowKey: Int?
}

private nonisolated struct RefreshBody: Encodable {
    let refreshToken: String
}

private nonisolated struct Payload: Sendable {
    let data: Data
    let contentType: String
}

// A photo ready to send: already shrunk to the server's limits.
nonisolated struct UploadPhoto: Sendable {
    let data: Data
    let mimeType: String
    let fileName: String
}

private nonisolated enum Multipart {
    static func photo(_ photo: UploadPhoto, field: String, fields: [String: String]) -> Payload {
        let boundary = "revlog-\(UUID().uuidString)"
        var body = Data()
        func line(_ text: String) { body.append(Data((text + "\r\n").utf8)) }
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(name)\"")
            line("")
            line(value)
        }
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"\(field)\"; filename=\"\(photo.fileName)\"")
        line("Content-Type: \(photo.mimeType)")
        line("")
        body.append(photo.data)
        line("")
        line("--\(boundary)--")
        return Payload(data: body, contentType: "multipart/form-data; boundary=\(boundary)")
    }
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
        let payload = try body.map { Payload(data: try encoder.encode($0), contentType: "application/json") }
        return try await perform(path, method: method, payload: payload)
    }

    /// Sends a photo or file as multipart form data, as `field` plus any other fields.
    func upload<T: Decodable>(
        _ path: String,
        method: String = "POST",
        photo: UploadPhoto,
        field: String = "photo",
        fields: [String: String] = [:]
    ) async throws -> T {
        try await perform(path, method: method, payload: Multipart.photo(photo, field: field, fields: fields))
    }

    /// The raw bytes of a response, for downloads like the service history PDF.
    func download(_ path: String, method: String = "GET", body: (any Encodable)? = nil) async throws -> Data {
        let payload = try body.map { Payload(data: try encoder.encode($0), contentType: "application/json") }
        return try await raw(path, method: method, payload: payload)
    }

    private func perform<T: Decodable>(_ path: String, method: String, payload: Payload?) async throws -> T {
        let data = try await raw(path, method: method, payload: payload)
        if let empty = Empty() as? T { return empty }
        return try decoder.decode(T.self, from: data)
    }

    private func raw(_ path: String, method: String, payload: Payload?) async throws -> Data {
        if let tokens, tokens.expiringSoon { _ = await refresh() }
        let hadSession = tokens != nil

        var (data, response) = try await send(path, method: method, payload: payload)
        if response.statusCode == 401, hadSession, await refresh() {
            (data, response) = try await send(path, method: method, payload: payload)
        }

        guard (200..<300).contains(response.statusCode) else {
            let body = try? decoder.decode(ErrorBody.self, from: data)
            throw APIError(
                message: body?.error ?? "Something went wrong. Try again.",
                status: response.statusCode,
                rowKey: body?.rowKey
            )
        }
        return data
    }

    private func send(
        _ path: String,
        method: String,
        payload: Payload?,
        authorized: Bool = true
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: Self.url(for: path))
        request.httpMethod = method
        if authorized, let token = tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let payload {
            request.setValue(payload.contentType, forHTTPHeaderField: "Content-Type")
            request.httpBody = payload.data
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

    // appending(path:) would escape a "?", so a query string is added on its own.
    private static func url(for path: String) -> URL {
        let pieces = path.split(separator: "?", maxSplits: 1)
        let url = Config.apiURL.appending(path: String(pieces.first ?? ""))
        guard pieces.count == 2, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.percentEncodedQuery = String(pieces[1])
        return parts.url ?? url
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
              let body = try? encoder.encode(RefreshBody(refreshToken: refreshToken)),
              let (data, response) = try? await send(
                  "auth/refresh",
                  method: "POST",
                  payload: Payload(data: body, contentType: "application/json"),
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
