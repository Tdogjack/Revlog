import SwiftUI

struct PostCard: View {
    let post: FeedPost

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Avatar(name: post.username, size: 28)
                Text("@\(post.username)").font(.subheadline.weight(.semibold))
                Text("·").foregroundStyle(.secondary)
                if let created = post.created {
                    Text(created, format: .relative(presentation: .named))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Pill(text: post.tagLabel, color: post.isBuild ? .orange : .secondary)
            }
            if let photo = post.photos.first {
                Color.clear
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay {
                        CachedImage(url: photo.thumbUrl ?? photo.url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Rectangle().fill(.quaternary)
                        }
                        .allowsHitTesting(false)
                    }
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay(alignment: .bottomTrailing) {
                        if post.photos.count > 1 {
                            Label("\(post.photos.count)", systemImage: "square.on.square")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: .capsule)
                                .padding(8)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title).font(.headline)
                Text([post.carName, post.modName].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let body = post.body, !body.isEmpty {
                    Text(body)
                        .font(.subheadline)
                        .lineLimit(3)
                }
            }
            HStack(spacing: 16) {
                Label("\(post.likeCount)", systemImage: post.liked ? "heart.fill" : "heart")
                    .foregroundStyle(post.liked ? Color.accentColor : Color.secondary)
                Label("\(post.commentCount)", systemImage: "bubble.right")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(post.likeCount) likes, \(post.commentCount) comments")
        }
        .padding(.vertical, 6)
    }
}
