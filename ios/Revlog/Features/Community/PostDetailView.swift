import SwiftUI

@Observable
final class PostDetailModel {
    let postId: String
    private(set) var detail: PostDetail?
    private(set) var loadError: String?
    private(set) var isSending = false
    var draft = ""
    var problem: String?

    init(postId: String) {
        self.postId = postId
    }

    func load() async {
        do {
            detail = try await APIClient.shared.request("community/posts/\(postId)")
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            if detail == nil { loadError = error.localizedDescription }
        }
    }

    func toggleLike() async {
        guard var post = detail?.post else { return }
        let next = !post.liked
        // Show it right away; put it back if the server says no.
        post.liked = next
        post.likeCount += next ? 1 : -1
        detail?.post = post
        do {
            let result = try await CommunityActions.like(postId, liked: next)
            if let count = result.likeCount { detail?.post.likeCount = count }
        } catch {
            detail?.post.liked = !next
            detail?.post.likeCount += next ? -1 : 1
            problem = error.localizedDescription
        }
    }

    /// Returns true when the comment was posted; false with `needsUsername` set when one is needed first.
    func sendComment() async -> Bool {
        let text = draft.trimmed
        guard !text.isEmpty else { return false }
        isSending = true
        defer { isSending = false }
        do {
            try await CommunityActions.comment(on: postId, body: text)
            draft = ""
            await load()
            return true
        } catch let error as APIError where error.status == 409 {
            needsUsername = true
            return false
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    var needsUsername = false

    func removeComment(_ id: String) {
        detail?.comments.removeAll { $0.id == id }
        detail?.post.commentCount = max(0, (detail?.post.commentCount ?? 1) - 1)
    }

    func removeComments(by userId: String) {
        detail?.comments.removeAll { $0.userId == userId }
    }
}

struct PostDetailView: View {
    let onChange: (FeedPost) -> Void
    let onGone: (String) -> Void

    @State private var model: PostDetailModel
    @State private var editing = false
    @State private var reporting: ReportTarget?
    @State private var confirming: ConfirmAction?
    @FocusState private var commentFocused: Bool
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss

    init(postId: String, onChange: @escaping (FeedPost) -> Void = { _ in }, onGone: @escaping (String) -> Void = { _ in }) {
        self.onChange = onChange
        self.onGone = onGone
        _model = State(initialValue: PostDetailModel(postId: postId))
    }

    var body: some View {
        content
            .navigationTitle(model.detail?.post.tagLabel ?? "Post")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .tabBar)
            .toolbar {
                if let post = model.detail?.post {
                    ToolbarItem(placement: .primaryAction) { postMenu(post) }
                }
            }
            .task { await model.load() }
            .refreshable { await model.load() }
            .onChange(of: model.detail?.post) { _, post in
                if let post { onChange(post) }
            }
            .sheet(isPresented: $editing) {
                if let post = model.detail?.post {
                    if post.isBuild {
                        BuildPostView(vehicleId: post.vehicleId) { _ in Task { await model.load() } }
                    } else {
                        PostComposerView(editing: post) { _ in Task { await model.load() } }
                    }
                }
            }
            .sheet(item: $reporting) { target in
                ReportView(target: target)
            }
            .sheet(isPresented: $model.needsUsername) {
                NavigationStack { UsernameView() }
            }
            .confirmAction($confirming)
            .alert("That didn't work", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.problem ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let detail = model.detail {
            ThemedList {
                postSection(detail.post)
                if !detail.buildList.isEmpty {
                    Section("Build list") {
                        ForEach(detail.buildList) { mod in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mod.name)
                                Text(mod.categoryLabel).font(.subheadline).foregroundStyle(.secondary)
                            }
                            ForEach(detail.sharedParts.filter { $0.modId == mod.id }) { part in
                                SharedPartRow(part: part).padding(.leading, 16)
                            }
                        }
                    }
                }
                let looseParts = detail.sharedParts.filter { part in
                    !detail.buildList.contains { $0.id == part.modId }
                }
                if !looseParts.isEmpty {
                    Section("Parts") {
                        ForEach(looseParts) { SharedPartRow(part: $0) }
                    }
                }
                commentsSection(detail)
            }
            .safeAreaBar(edge: .bottom) { commentBar }
        } else if let error = model.loadError {
            ContentUnavailableView {
                Label("Can't load this post", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await model.load() } }
            }
        } else {
            ThemedList {
                Section { PostCardSkeleton().skeleton() }
                SkeletonSections(sections: 1, rows: 2, leading: .circle)
            }
            .scrollDisabled(true)
        }
    }

    private func postSection(_ post: FeedPost) -> some View {
        Section {
            if !post.photos.isEmpty {
                PostPhotoPager(photos: post.photos)
                    .listRowInsets(EdgeInsets())
            }
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink(value: PostRoute.profile(post.username)) {
                    HStack(spacing: 8) {
                        Avatar(name: post.username, url: post.avatarUrl, size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("@\(post.username)").font(.subheadline.weight(.semibold))
                            if let created = post.created {
                                Text(created, format: .dateTime.month().day().year())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Text(post.title).font(.title2.bold())
                Text([post.carName, post.modName].compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if let body = post.body, !body.isEmpty {
                    Text(body).textSelection(.enabled)
                }
                HStack(spacing: 20) {
                    Button {
                        Task { await model.toggleLike() }
                    } label: {
                        Label("\(post.likeCount)", systemImage: post.liked ? "heart.fill" : "heart")
                            .foregroundStyle(post.liked ? Color.accentColor : Color.primary)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.borderless)
                    .sensoryFeedback(.impact(weight: .light), trigger: post.liked)
                    .accessibilityLabel(post.liked ? "Unlike, \(post.likeCount) likes" : "Like, \(post.likeCount) likes")
                    Button {
                        commentFocused = true
                    } label: {
                        Label("\(post.commentCount)", systemImage: "bubble.right")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Comment, \(post.commentCount) comments")
                }
                .font(.title3)
                .padding(.top, 4)
            }
            .padding(.vertical, 4)
        }
    }

    private func commentsSection(_ detail: PostDetail) -> some View {
        Section("Comments") {
            if detail.comments.isEmpty {
                Text("No comments yet.").foregroundStyle(.secondary)
            }
            ForEach(detail.comments) { comment in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        NavigationLink(value: PostRoute.profile(comment.username)) {
                            HStack(spacing: 6) {
                                Avatar(name: comment.username, url: comment.avatarUrl, size: 22)
                                Text("@\(comment.username)").font(.subheadline.weight(.semibold))
                            }
                        }
                        .fixedSize()
                        if let created = comment.created {
                            Text(created, format: .relative(presentation: .named))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(comment.body).textSelection(.enabled)
                }
                .contextMenu { commentMenu(comment, post: detail.post) }
                .swipeActions {
                    if comment.userId == session.me?.id || detail.post.userId == session.me?.id {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            confirmDeleteComment(comment)
                        }
                    }
                }
            }
        }
    }

    private var commentBar: some View {
        HStack(spacing: 8) {
            TextField("Add a comment", text: $model.draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($commentFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(in: .rect(cornerRadius: 20))
            Button("Send", systemImage: "arrow.up.circle.fill") {
                Task {
                    if await model.sendComment() { commentFocused = false }
                }
            }
            .labelStyle(.iconOnly)
            .font(.title)
            .disabled(model.draft.trimmed.isEmpty)
            .busy(model.isSending)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    // MARK: Menus

    @ViewBuilder
    private func postMenu(_ post: FeedPost) -> some View {
        let mine = post.userId == session.me?.id
        let target = ReportTarget(kind: "post", id: post.id, userId: post.userId, username: post.username)
        Menu("More", systemImage: "ellipsis") {
            if let url = post.shareURL {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            if mine {
                Button(post.isBuild ? "Edit build" : "Edit post", systemImage: "pencil") { editing = true }
                Button(post.isBuild ? "Take down build" : "Delete post", systemImage: "trash", role: .destructive) {
                    confirming = ConfirmAction(
                        title: post.isBuild ? "Take down your public build?" : "Delete this post?",
                        message: post.isBuild ? "The post and its shared photos are removed. You can post it again any time." : "This can't be undone.",
                        button: post.isBuild ? "Take down" : "Delete post"
                    ) {
                        try await CommunityActions.deletePost(post.id)
                        onGone(post.id)
                        dismiss()
                    }
                }
            } else {
                othersActions(target)
            }
            moderatorActions(target, mine: mine)
        }
    }

    @ViewBuilder
    private func commentMenu(_ comment: PostComment, post: FeedPost) -> some View {
        let mine = comment.userId == session.me?.id
        let target = ReportTarget(kind: "comment", id: comment.id, userId: comment.userId, username: comment.username)
        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = comment.body }
        if mine || post.userId == session.me?.id {
            Button("Delete comment", systemImage: "trash", role: .destructive) { confirmDeleteComment(comment) }
        }
        if !mine { othersActions(target) }
        moderatorActions(target, mine: mine)
    }

    @ViewBuilder
    private func othersActions(_ target: ReportTarget) -> some View {
        Button("Report \(target.noun)", systemImage: "flag") { reporting = target }
        Button("Block @\(target.username)", systemImage: "nosign", role: .destructive) {
            confirming = .block(target) {
                if target.kind == "post" {
                    onGone(target.id)
                    dismiss()
                } else {
                    model.removeComments(by: target.userId)
                }
            }
        }
    }

    @ViewBuilder
    private func moderatorActions(_ target: ReportTarget, mine: Bool) -> some View {
        if session.me?.moderator == true {
            Section("Moderator") {
                Button("Remove \(target.noun) as moderator", systemImage: "xmark.shield", role: .destructive) {
                    confirming = ConfirmAction(
                        title: "Remove this \(target.noun)?",
                        message: "It's deleted for everyone.",
                        button: "Remove \(target.noun)"
                    ) {
                        try await CommunityActions.removeContent(kind: target.kind, id: target.id)
                        if target.kind == "post" {
                            onGone(target.id)
                            dismiss()
                        } else {
                            model.removeComment(target.id)
                        }
                    }
                }
                if !mine {
                    Button("Suspend @\(target.username)", systemImage: "person.slash", role: .destructive) {
                        confirming = .suspend(target)
                    }
                }
            }
        }
    }

    private func confirmDeleteComment(_ comment: PostComment) {
        confirming = ConfirmAction(title: "Delete this comment?", message: "This can't be undone.", button: "Delete comment") {
            try await CommunityActions.deleteComment(comment.id)
            model.removeComment(comment.id)
        }
    }
}

private struct SharedPartRow: View {
    let part: SharedPart

    var body: some View {
        LabeledContent {
            if let price = part.price {
                Text(Format.money(price)).monospacedDigit()
            }
        } label: {
            let name = part.quantity > 1 ? "\(part.quantity)× \(part.name)" : part.name
            if let url = part.url {
                Link(name, destination: url)
            } else {
                Text(name)
            }
        }
    }
}

struct PostPhotoPager: View {
    let photos: [PostPhoto]
    @State private var viewing: PostPhoto?

    var body: some View {
        TabView {
            ForEach(photos) { photo in
                Button {
                    viewing = photo
                } label: {
                    Color.clear
                        .overlay {
                            CachedImage(url: photo.url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                CachedImage(url: photo.thumbUrl) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Rectangle().fill(.quaternary)
                                }
                            }
                            .allowsHitTesting(false)
                        }
                        .clipped()
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo")
            }
        }
        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
        .aspectRatio(4 / 3, contentMode: .fit)
        .fullScreenCover(item: $viewing) { photo in
            PostPhotoViewer(photos: photos, startingAt: photo)
        }
    }
}

private struct PostPhotoViewer: View {
    let photos: [PostPhoto]
    @State private var currentId: String
    @Environment(\.dismiss) private var dismiss

    init(photos: [PostPhoto], startingAt photo: PostPhoto) {
        self.photos = photos
        _currentId = State(initialValue: photo.id)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $currentId) {
                ForEach(photos) { photo in
                    CachedImage(url: photo.url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        Rectangle()
                            .fill(.quaternary)
                            .aspectRatio(4 / 3, contentMode: .fit)
                            .skeleton()
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// A destructive action that asks first, then reports a failure.
struct ConfirmAction: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let button: String
    let run: () async throws -> Void

    static func block(_ target: ReportTarget, then done: @escaping () -> Void) -> ConfirmAction {
        ConfirmAction(
            title: "Block @\(target.username)?",
            message: "You won't see their posts or comments, and they can't comment on or like yours. Revlog's moderators are told.",
            button: "Block account"
        ) {
            try await CommunityActions.block(target.userId)
            done()
        }
    }

    static func suspend(_ target: ReportTarget) -> ConfirmAction {
        ConfirmAction(
            title: "Suspend @\(target.username)?",
            message: "Their posts and comments are hidden, and they can't post. Their garage isn't touched.",
            button: "Suspend account"
        ) {
            try await CommunityActions.setSuspended(target.userId, true)
        }
    }
}

private struct ConfirmActionModifier: ViewModifier {
    @Binding var action: ConfirmAction?
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                action?.title ?? "",
                isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }),
                titleVisibility: .visible,
                presenting: action
            ) { action in
                Button(action.button, role: .destructive) {
                    Task {
                        do {
                            try await action.run()
                        } catch {
                            failure = error.localizedDescription
                        }
                    }
                }
            } message: { action in
                Text(action.message)
            }
            .alert("That didn't work", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
    }
}

extension View {
    func confirmAction(_ action: Binding<ConfirmAction?>) -> some View {
        modifier(ConfirmActionModifier(action: action))
    }
}
