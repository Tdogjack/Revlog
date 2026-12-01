import SwiftUI

struct AccountView: View {
    @Environment(Session.self) private var session
    @State private var notice: (title: String, message: String)?
    @State private var confirmingDelete = false
    @State private var deleteConfirmation = ""
    @State private var deleteError: String?
    @State private var aiError: String?
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        NavigationStack {
            ThemedList {
                if let me = session.me {
                    profile(me)
                    if !me.emailVerified {
                        Section {
                            Button("Resend confirmation link", systemImage: "envelope") {
                                Task { await resend(to: me.email) }
                            }
                        } footer: {
                            Text("Confirm your email to add photos.")
                        }
                    }
                    if me.username == nil {
                        Section {
                            NavigationLink {
                                UsernameView()
                            } label: {
                                Label("Choose username", systemImage: "at")
                            }
                        } footer: {
                            Text("Choose a username to post in the community.")
                        }
                    }
                    Section("Garage") {
                        NavigationLink {
                            CostsView()
                        } label: {
                            Label("Costs", systemImage: "chart.bar")
                        }
                    }
                    CommunityLinks(me: me)
                    settings(me)
                } else {
                    SkeletonSections(sections: 3, rows: 2)
                }
                Section("About") {
                    Link(destination: Config.siteURL.appending(path: "privacy")) {
                        Label("Privacy", systemImage: "lock")
                    }
                    Link(destination: Config.siteURL.appending(path: "terms")) {
                        Label("Terms", systemImage: "doc.text")
                    }
                }
                Section {
                    Button("Log out", systemImage: "rectangle.portrait.and.arrow.right") {
                        Task { await session.signOut() }
                    }
                    Button("Delete account", systemImage: "trash", role: .destructive) {
                        deleteConfirmation = ""
                        confirmingDelete = true
                    }
                } footer: {
                    if let deleteError {
                        Text(deleteError).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Account")
            .themedScreen()
            .task { await session.loadMe() }
            .refreshable { await session.loadMe() }
            .alert(notice?.title ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(notice?.message ?? "")
            }
            .alert("Delete your account?", isPresented: $confirmingDelete) {
                TextField("DELETE", text: $deleteConfirmation)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button("Delete account", role: .destructive) {
                    Task { await deleteAccount() }
                }
                Button("Keep account", role: .cancel) {}
            } message: {
                Text("This permanently removes your cars, records, photos, and posts. Type DELETE to confirm.")
            }
        }
    }

    private func profile(_ me: Me) -> some View {
        Section {
            HStack(spacing: 14) {
                Avatar(name: me.username ?? me.email ?? "R", size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    if let username = me.username {
                        Text("@\(username)").font(.title3.bold())
                    }
                    if let email = me.email {
                        Text(email).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func settings(_ me: Me) -> some View {
        Section {
            NavigationLink {
                ReminderSettingsView()
            } label: {
                Label("Reminders", systemImage: "bell")
            }
            NavigationLink {
                ChangePasswordView()
            } label: {
                Label("Change password", systemImage: "key")
            }
            Picker(selection: $appearance) {
                ForEach(Appearance.allCases) { Text($0.label).tag($0) }
            } label: {
                Label("Appearance", systemImage: "circle.lefthalf.filled")
            }
            Toggle(isOn: Binding(get: { me.aiConsent }, set: { allowed in
                aiError = nil
                Task {
                    do {
                        try await session.setAiConsent(allowed)
                    } catch {
                        aiError = error.localizedDescription
                    }
                }
            })) {
                Label {
                    Text("AI scanning")
                    Text("Scans you start are read by Anthropic's AI.")
                } icon: {
                    Image(systemName: "camera.viewfinder")
                }
            }
            Link(destination: URL(string: "\(Config.siteURL.absoluteString)/privacy#ai-scanning") ?? Config.siteURL) {
                Label("How scanning works", systemImage: "info.circle")
            }
        } header: {
            Text("Settings")
        } footer: {
            if let aiError {
                Text(aiError).foregroundStyle(.red)
            }
        }
    }

    private func resend(to email: String?) async {
        do {
            let already = try await session.resendConfirmation()
            notice = already
                ? ("Email confirmed", "Your email is already confirmed.")
                : ("Link sent", "Check \(email ?? "your email").")
        } catch {
            notice = ("Link not sent", error.localizedDescription)
        }
    }

    private func deleteAccount() async {
        deleteError = nil
        do {
            try await session.deleteAccount(confirm: deleteConfirmation)
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

// Filled in by the community screens: your posts, blocked accounts, moderation.
struct CommunityLinks: View {
    let me: Me

    var body: some View {
        Section("Community") {
            if let username = me.username {
                NavigationLink {
                    ProfileView(username: username)
                } label: {
                    Label("Your posts", systemImage: "person")
                }
            }
            NavigationLink {
                BlockedAccountsView()
            } label: {
                Label("Blocked accounts", systemImage: "nosign")
            }
            if me.moderator {
                NavigationLink {
                    ModerationView()
                } label: {
                    Label("Moderation", systemImage: "shield")
                }
            }
        }
    }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 36

    var body: some View {
        Circle()
            .fill(Color.accentColor.gradient)
            .frame(width: size, height: size)
            .overlay {
                Text(name.prefix(1).uppercased())
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}
