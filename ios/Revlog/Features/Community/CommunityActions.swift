import Foundation

// One place for the community calls the screens share.
enum CommunityActions {
    static func like(_ postId: String, liked: Bool) async throws -> LikeResult {
        struct Body: Encodable { let liked: Bool }
        return try await APIClient.shared.request("community/posts/\(postId)/like", method: "POST", body: Body(liked: liked))
    }

    static func deletePost(_ id: String) async throws {
        let _: Empty = try await APIClient.shared.request("community/posts/\(id)", method: "DELETE")
    }

    static func deleteComment(_ id: String) async throws {
        let _: Empty = try await APIClient.shared.request("community/comments/\(id)", method: "DELETE")
    }

    static func comment(on postId: String, body: String) async throws {
        struct Body: Encodable { let body: String }
        let _: Empty = try await APIClient.shared.request("community/posts/\(postId)/comments", method: "POST", body: Body(body: body))
    }

    static func block(_ userId: String) async throws {
        struct Body: Encodable { let userId: String }
        let _: Empty = try await APIClient.shared.request("community/blocks", method: "POST", body: Body(userId: userId))
    }

    static func unblock(_ userId: String) async throws {
        let _: Empty = try await APIClient.shared.request("community/blocks/\(userId)", method: "DELETE")
    }

    static func report(kind: String, targetId: String, reason: String, details: String) async throws {
        struct Body: Encodable { let kind, targetId, reason, details: String }
        let _: Empty = try await APIClient.shared.request(
            "community/reports",
            method: "POST",
            body: Body(kind: kind, targetId: targetId, reason: reason, details: details)
        )
    }

    // Moderator actions.
    static func removeContent(kind: String, id: String) async throws {
        struct Body: Encodable { let kind: String }
        let _: Empty = try await APIClient.shared.request("moderation/content/\(id)", method: "DELETE", body: Body(kind: kind))
    }

    static func setSuspended(_ userId: String, _ suspended: Bool) async throws {
        struct Body: Encodable { let action: String }
        let _: Empty = try await APIClient.shared.request(
            "moderation/users/\(userId)",
            method: "POST",
            body: Body(action: suspended ? "suspend" : "restore")
        )
    }

    static func resolveReport(_ id: String, action: String) async throws {
        struct Body: Encodable { let action: String }
        let _: Empty = try await APIClient.shared.request("moderation/reports/\(id)", method: "POST", body: Body(action: action))
    }
}

// What can be reported, blocked, or removed from a menu.
struct ReportTarget: Identifiable, Hashable {
    let kind: String // "post", "comment", or "user"
    let id: String
    let userId: String
    let username: String

    var noun: String { kind == "user" ? "account" : kind }
}

enum PostRoute: Hashable {
    case post(String)
    case profile(String)
}

extension FeedPost {
    // The post's page on the website, to send to someone.
    var shareURL: URL? {
        URL(string: "\(Config.siteURL.absoluteString)/community/\(id)")
    }
}
