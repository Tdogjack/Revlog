import Foundation

// Community parts of /api/v1. Keep in step with src/lib/api-types.ts.

nonisolated struct PostPhoto: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let url: URL
    let thumbUrl: URL?
}

nonisolated struct FeedPost: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let userId: String
    let username: String
    // Null shows the username's first letter.
    let avatarUrl: URL?
    let tag: String
    let tagLabel: String
    let title: String
    let body: String?
    let createdAt: String
    let carName: String
    let modName: String?
    let vehicleId: String
    let modId: String?
    let showParts: Bool
    let photos: [PostPhoto]
    var likeCount: Int
    var commentCount: Int
    var liked: Bool

    var created: Date? { try? Date(createdAt, strategy: .iso8601) }
    var isBuild: Bool { tag == "build" }
}

nonisolated struct PostComment: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let userId: String
    let username: String
    let avatarUrl: URL?
    let body: String
    let createdAt: String

    var created: Date? { try? Date(createdAt, strategy: .iso8601) }
}

nonisolated struct SharedPart: Codable, Identifiable, Sendable {
    let id: String
    let modId: String?
    let name: String
    let url: URL?
    let quantity: Int
    let price: String?
    let currency: String?
}

nonisolated struct BuildListMod: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let categoryLabel: String
}

nonisolated struct PostDetail: Codable, Sendable {
    var post: FeedPost
    var comments: [PostComment]
    let sharedParts: [SharedPart]
    let buildList: [BuildListMod]
}

nonisolated struct Feed: Codable, Sendable {
    let posts: [FeedPost]
    let hasMore: Bool
}

nonisolated struct CommunityProfile: Codable, Sendable {
    let userId: String
    let username: String
    let avatarUrl: URL?
    let isOwn: Bool
    let blocked: Bool
    let suspended: Bool
    let posts: [FeedPost]
}

nonisolated struct BlockedUser: Codable, Identifiable, Sendable {
    let userId: String
    let username: String
    var id: String { userId }
}

nonisolated struct CommunityOptions: Codable, Sendable {
    let defaultSort: String
    let sorts: [Option]
    let tags: [Option]
    let reasons: [Option]

    nonisolated struct Option: Codable, Hashable, Sendable {
        let value: String
        let label: String
    }
}

nonisolated struct SavedPost: Decodable, Sendable {
    let id: String
    // Which post photo each chosen garage photo became.
    let added: [String: String]
}

nonisolated struct LikeResult: Decodable, Sendable {
    let liked: Bool?
    let likeCount: Int?
}

nonisolated struct OpenReport: Codable, Identifiable, Sendable {
    let id: String
    let createdAt: String
    let targetType: String
    let targetId: String
    let reportedUserId: String?
    let reportedUsername: String
    let contentSnapshot: String?
    let reason: String
    let details: String?
    let reporter: String?
    let gone: Bool
}

nonisolated struct ModerationQueue: Codable, Sendable {
    let reports: [OpenReport]
    let suspended: [BlockedUser]
}

nonisolated struct BuildDraft: Codable, Sendable {
    let post: Post?
    let defaultTitle: String
    let partCount: Int
    let maxPhotos: Int
    let gallery: [PostPhoto]

    nonisolated struct Post: Codable, Sendable {
        let id: String
        let title: String
        let body: String?
        let showParts: Bool
        let photos: [PostPhoto]
    }
}

// Options load once and are shared by the feed, composer, and report screens.
@MainActor
enum CommunityOptionsStore {
    private static var cached: CommunityOptions?

    static func load() async throws -> CommunityOptions {
        if let cached { return cached }
        let options: CommunityOptions = try await APIClient.shared.request("community/options")
        cached = options
        return options
    }
}
