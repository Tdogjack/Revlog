import SwiftUI

// A feed post laid out like a Reddit card: author and title on top, then the
// photo, then the like, comment and share buttons each in their own capsule.
struct PostCard: View {
    let post: FeedPost
    // Without it the like count shows but can't be tapped.
    var onLike: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text([post.carName, post.modName].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let photo = post.photos.first {
                photoView(photo)
            } else if let body = post.body, !body.isEmpty {
                Text(body)
                    .font(.subheadline)
                    .lineLimit(3)
            }
            actions
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Avatar(name: post.username, url: post.avatarUrl, size: 28)
            Text("@\(post.username)").font(.subheadline.weight(.semibold))
            if let created = post.created {
                Text("·").foregroundStyle(.secondary)
                Text(created, format: .relative(presentation: .named))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Pill(text: post.tagLabel, color: post.isBuild ? .orange : .secondary)
        }
    }

    private func photoView(_ photo: PostPhoto) -> some View {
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
            .clipShape(.rect(cornerRadius: 16))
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

    private var actions: some View {
        HStack(spacing: 8) {
            likeButton
            // Not a button: a tap falls through to the row and opens the post.
            ActionCapsule {
                Label("\(post.commentCount)", systemImage: "bubble.right")
            }
            .accessibilityLabel("\(post.commentCount) comments")
            Spacer(minLength: 0)
            if let url = post.shareURL {
                ShareLink(item: url, subject: Text(post.title)) {
                    ActionCapsule {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .labelStyle(.iconOnly)
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Share post")
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.primary)
    }

    @ViewBuilder
    private var likeButton: some View {
        let label = ActionCapsule(tint: post.liked ? .accentColor : nil) {
            Label("\(post.likeCount)", systemImage: post.liked ? "heart.fill" : "heart")
                .contentTransition(.numericText(value: Double(post.likeCount)))
        }
        if let onLike {
            Button(action: onLike) { label }
                .buttonStyle(.borderless)
                .sensoryFeedback(.selection, trigger: post.liked)
                .accessibilityLabel(post.liked ? "Unlike" : "Like")
                .accessibilityValue("\(post.likeCount) likes")
        } else {
            label.accessibilityLabel("\(post.likeCount) likes")
        }
    }
}

// One of the outlined capsules along the bottom of a post card.
private struct ActionCapsule<Content: View>: View {
    var tint: Color?
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(tint ?? .primary)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 34)
            .background {
                Capsule()
                    .strokeBorder(tint?.opacity(0.6) ?? Color.secondary.opacity(0.35), lineWidth: 1)
            }
            .contentShape(.capsule)
    }
}

extension View {
    // Lets a post card's separator run the full width of the screen.
    func postCardRow() -> some View {
        listRowInsets(EdgeInsets())
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            .alignmentGuide(.listRowSeparatorTrailing) { $0.width }
    }
}
