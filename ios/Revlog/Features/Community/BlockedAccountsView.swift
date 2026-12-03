import SwiftUI

struct BlockedAccountsView: View {
    @State private var blocked: [BlockedUser]?
    @State private var loadError: String?
    @State private var problem: String?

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
                                        do {
                                            try await CommunityActions.unblock(user.userId)
                                            await load()
                                        } catch {
                                            problem = error.localizedDescription
                                        }
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            } else if let loadError {
                ContentUnavailableView {
                    Label("Can't load blocked accounts", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                SkeletonList(sections: 1, rows: 3, leading: .circle)
            }
        }
        .navigationTitle("Blocked accounts")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func load() async {
        do {
            blocked = try await APIClient.shared.request("community/blocks")
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }
}
