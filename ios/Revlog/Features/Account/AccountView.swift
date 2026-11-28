import SwiftUI

struct AccountView: View {
    @Environment(Session.self) private var session

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let me = session.me {
                        LabeledContent("Username", value: me.username ?? "Not set")
                        LabeledContent("Email", value: me.email ?? "None")
                    } else {
                        ProgressView()
                    }
                }
                Section {
                    Button("Sign out", role: .destructive) {
                        Task { await session.signOut() }
                    }
                }
            }
            .navigationTitle("Account")
            .task { await session.loadMe() }
        }
    }
}
