import SwiftUI

struct BlockedAccountsView: View {
    @State private var blocked: [BlockedUser]?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let blocked {
                if blocked.isEmpty {
                    ContentUnavailableView(
                        "No blocked accounts",
                        systemImage: "nosign",
                        description: Text("Accounts you block from a post, comment, or profile show up here.")
                    )
                } else {
                    ThemedList {
                        ForEach(blocked) { user in
                            LabeledContent("@\(user.username)") {
                                Button("Unblock") {
                                    Task {
                                        try? await CommunityActions.unblock(user.userId)
                                        await load()
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            } else if let loadError {
                ContentUnavailableView("Can't load blocked accounts", systemImage: "wifi.exclamationmark", description: Text(loadError))
            } else {
                SkeletonList(sections: 1, rows: 3, leading: .circle)
            }
        }
        .navigationTitle("Blocked accounts")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do {
            blocked = try await APIClient.shared.request("community/blocks")
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }
}
