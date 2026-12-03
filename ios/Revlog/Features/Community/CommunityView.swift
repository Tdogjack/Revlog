import SwiftUI

@Observable
final class FeedModel {
    private(set) var options: CommunityOptions?
    private(set) var posts: [FeedPost] = []
    private(set) var hasMore = false
    private(set) var isLoading = false
    private(set) var loadError: String?
    // Until the first page arrives the feed shows placeholder posts, not "No posts".
    private(set) var hasLoaded = false
    private var page = 1

    var sort = ""
    var tag = ""
    var query = ""

    func load() async {
        do {
            if options == nil {
                let loaded = try await CommunityOptionsStore.load()
                options = loaded
                if sort.isEmpty { sort = loaded.defaultSort }
            }
            page = 1
            let feed = try await fetch(page: 1)
            posts = feed.posts
            hasMore = feed.hasMore
            hasLoaded = true
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            if posts.isEmpty { loadError = error.localizedDescription }
        }
    }

    func loadMore() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let feed = try await fetch(page: page + 1)
            page += 1
            let known = Set(posts.map(\.id))
            posts += feed.posts.filter { !known.contains($0.id) }
            hasMore = feed.hasMore
        } catch {}
    }

    var problem: String?

    func toggleLike(_ postId: String) async {
        guard let index = posts.firstIndex(where: { $0.id == postId }) else { return }
        let next = !posts[index].liked
        // Show it right away; put it back if the server says no.
        adjustLike(postId, liked: next)
        do {
            let result = try await CommunityActions.like(postId, liked: next)
            if let count = result.likeCount, let index = posts.firstIndex(where: { $0.id == postId }) {
                posts[index].likeCount = count
            }
        } catch {
            adjustLike(postId, liked: !next)
            problem = error.localizedDescription
        }
    }

    private func adjustLike(_ postId: String, liked: Bool) {
        guard let index = posts.firstIndex(where: { $0.id == postId }), posts[index].liked != liked else { return }
        posts[index].liked = liked
        posts[index].likeCount += liked ? 1 : -1
    }

    func replace(_ post: FeedPost) {
        if let index = posts.firstIndex(where: { $0.id == post.id }) { posts[index] = post }
    }

    func remove(postId: String) {
        posts.removeAll { $0.id == postId }
    }

    func removePosts(by userId: String) {
        posts.removeAll { $0.userId == userId }
    }

    private func fetch(page: Int) async throws -> Feed {
        var items = [URLQueryItem(name: "page", value: String(page))]
        if !sort.isEmpty { items.append(URLQueryItem(name: "sort", value: sort)) }
        if !tag.isEmpty { items.append(URLQueryItem(name: "tag", value: tag)) }
        let q = query.trimmed
        if !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        var parts = URLComponents()
        parts.queryItems = items
        return try await APIClient.shared.request("community/posts\(parts.string ?? "")")
    }
}

struct CommunityView: View {
    @State private var model = FeedModel()
    @State private var composing = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Community")
                .themedScreen()
                .searchable(text: $model.query, prompt: "Search posts")
                .onSubmit(of: .search) { Task { await model.load() } }
                .onChange(of: model.query) { _, query in
                    if query.isEmpty { Task { await model.load() } }
                }
                .toolbar {
                    if let options = model.options {
                        ToolbarItem(placement: .topBarLeading) {
                            filterMenu(options)
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("New post", systemImage: "square.and.pencil") { composing = true }
                    }
                }
                .alert("That didn't work", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(model.problem ?? "")
                }
                .task { await model.load() }
                .refreshable { await model.load() }
                .onChange(of: model.sort) { Task { await model.load() } }
                .onChange(of: model.tag) { Task { await model.load() } }
                .communityDestinations(onPostChange: { model.replace($0) }, onPostGone: { model.remove(postId: $0) })
                .sheet(isPresented: $composing) {
                    PostComposerView { postId in
                        Task { await model.load() }
                        path.append(PostRoute.post(postId))
                    }
                }
        }
    }

    // The label of the post type being shown, when one is picked.
    private var tagLabel: String? {
        guard !model.tag.isEmpty else { return nil }
        return model.options?.tags.first { $0.value == model.tag }?.label ?? model.tag
    }

    private func filterMenu(_ options: CommunityOptions) -> some View {
        // Filled while a post type is picked, so an emptier feed has a visible reason.
        Menu(
            "Sort and filter",
            systemImage: model.tag.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill"
        ) {
            Picker("Sort", selection: $model.sort) {
                ForEach(options.sorts, id: \.value) { Text($0.label).tag($0.value) }
            }
            Picker("Show", selection: $model.tag) {
                Text("All posts").tag("")
                ForEach(options.tags, id: \.value) { Text($0.label).tag($0.value) }
            }
            if !model.tag.isEmpty {
                Button("Show all posts", systemImage: "xmark") { model.tag = "" }
            }
        }
        .accessibilityValue(tagLabel.map { "Showing \($0)" } ?? "")
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.loadError, model.posts.isEmpty {
            ContentUnavailableView {
                Label("Can't load the community", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await model.load() } }
            }
        } else if !model.hasLoaded {
            FeedSkeleton()
        } else if model.posts.isEmpty, let tagLabel, model.query.isEmpty {
            ContentUnavailableView {
                Label("No \(tagLabel.lowercased()) posts", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Nothing has been posted with this type yet.")
            } actions: {
                Button("Show all posts") { model.tag = "" }
                    .buttonStyle(.borderedProminent)
            }
        } else if model.posts.isEmpty {
            ContentUnavailableView {
                Label(model.query.isEmpty ? "No posts yet" : "No posts found", systemImage: "person.3")
            } description: {
                Text(model.query.isEmpty ? "Share your car's progress, a mod, or a question." : model.tag.isEmpty ? "Try different words." : "Try different words, or show all posts from the filter menu.")
            } actions: {
                if model.query.isEmpty {
                    Button("New post") { composing = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        } else {
            ThemedList(rows: .page) {
                ForEach(model.posts) { post in
                    PostCard(post: post) {
                        Task { await model.toggleLike(post.id) }
                    }
                    // A hidden link opens the post, so the card runs edge to edge with no chevron.
                    .background {
                        NavigationLink(value: PostRoute.post(post.id)) { EmptyView() }
                            .opacity(0)
                    }
                    .postCardRow()
                    .task {
                        if post.id == model.posts.last?.id { await model.loadMore() }
                    }
                }
                if model.isLoading {
                    PostCardSkeleton().skeleton().postCardRow()
                }
            }
            .listStyle(.plain)
        }
    }
}

extension View {
    // The post and profile screens, reachable from any community list.
    func communityDestinations(
        onPostChange: @escaping (FeedPost) -> Void = { _ in },
        onPostGone: @escaping (String) -> Void = { _ in }
    ) -> some View {
        navigationDestination(for: PostRoute.self) { route in
            switch route {
            case .post(let id):
                PostDetailView(postId: id, onChange: onPostChange, onGone: onPostGone)
            case .profile(let username):
                ProfileView(username: username)
            }
        }
    }
}
