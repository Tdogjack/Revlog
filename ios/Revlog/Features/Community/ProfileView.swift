import SwiftUI

struct ProfileView: View {
    let username: String

    @State private var profile: CommunityProfile?
    @State private var loadError: String?
    @State private var reporting: ReportTarget?
    @State private var confirming: ConfirmAction?
    @State private var problem: String?
    @Environment(Session.self) private var session

    var body: some View {
        content
            .navigationTitle("@\(username)")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let profile, !profile.isOwn {
                    ToolbarItem(placement: .primaryAction) { menu(profile) }
                }
            }
            .task { await load() }
            .refreshable { await load() }
            .communityDestinations()
            .sheet(item: $reporting) { ReportView(target: $0) }
            .confirmAction($confirming)
            .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
    }

    // Runs an action on this account, then reloads it, saying so if it fails.
    private func run(_ action: () async throws -> Void) async {
        do {
            try await action()
            await load()
        } catch {
            problem = error.localizedDescription
        }
    }

    @ViewBuilder
    private var content: some View {
        if let profile {
            ThemedList {
                Section {
                    HStack(spacing: 14) {
                        Avatar(name: profile.username, url: profile.blocked ? nil : profile.avatarUrl, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("@\(profile.username)").font(.title3.bold())
                            Text(profile.posts.count == 1 ? "1 post" : "\(profile.posts.count) posts")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if profile.blocked {
                        Label("You blocked this account.", systemImage: "nosign").foregroundStyle(.secondary)
                        Button("Unblock") {
                            Task {
                                await run { try await CommunityActions.unblock(profile.userId) }
                            }
                        }
                    }
                    if profile.suspended {
                        Label("Suspended", systemImage: "person.slash").foregroundStyle(.red)
                    }
                }
                if !profile.posts.isEmpty {
                    Section("Posts") {
                        ForEach(profile.posts) { post in
                            PostCard(post: post)
                                // A hidden link opens the post, so the card runs edge to edge with no chevron.
                                .background {
                                    NavigationLink(value: PostRoute.post(post.id)) { EmptyView() }
                                        .opacity(0)
                                }
                                .postCardRow()
                        }
                    }
                } else if !profile.blocked {
                    Text(profile.isOwn ? "You haven't posted yet." : "No posts yet.")
                        .foregroundStyle(.secondary)
                }
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Can't load this profile", systemImage: "person.crop.circle.badge.exclamationmark")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else {
            ProfileSkeleton()
        }
    }

    private func menu(_ profile: CommunityProfile) -> some View {
        let target = ReportTarget(kind: "user", id: profile.userId, userId: profile.userId, username: profile.username)
        return Menu("More", systemImage: "ellipsis") {
            Button("Report account", systemImage: "flag") { reporting = target }
            if !profile.blocked {
                Button("Block @\(profile.username)", systemImage: "nosign", role: .destructive) {
                    confirming = .block(target) { Task { await load() } }
                }
            }
            if session.me?.moderator == true {
                Section("Moderator") {
                    if profile.suspended {
                        Button("Restore @\(profile.username)", systemImage: "person.badge.shield.checkmark") {
                            Task {
                                await run { try await CommunityActions.setSuspended(profile.userId, false) }
                            }
                        }
                    } else {
                        Button("Suspend @\(profile.username)", systemImage: "person.slash", role: .destructive) {
                            confirming = .suspend(target)
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "username", value: username)]
        do {
            profile = try await APIClient.shared.request("community/profile\(parts.string ?? "")")
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            if profile == nil { loadError = error.localizedDescription }
        }
    }
}

// The avatar, name and first post in outline while a profile loads.
private struct ProfileSkeleton: View {
    var body: some View {
        ThemedList {
            Section {
                HStack(spacing: 14) {
                    Circle().fill(.quaternary).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 8) {
                        SkeletonBlock(width: 140, height: 18)
                        SkeletonBlock(width: 60)
                    }
                }
                .skeleton()
            }
            Section {
                PostCardSkeleton().skeleton()
            } header: {
                SkeletonBlock(width: 50, height: 10).skeleton()
            }
        }
        .scrollDisabled(true)
    }
}
