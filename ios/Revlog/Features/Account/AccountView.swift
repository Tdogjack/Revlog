import PhotosUI
import SwiftUI

struct AccountView: View {
    @Environment(Session.self) private var session
    @State private var notice: (title: String, message: String)?
    @State private var confirmingDelete = false
    @State private var deleteConfirmation = ""
    @State private var deleteError: String?
    @State private var aiError: String?
    @State private var pickingAvatar = false
    @State private var avatarItem: PhotosPickerItem?
    @State private var savingAvatar = false
    @State private var avatarError: String?
    @State private var confirmingAvatarRemoval = false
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
                            Label("Costs", systemImage: "dollarsign.circle")
                        }
                    }
                    CommunityLinks(me: me)
                    settings(me)
                } else if let meError = session.meError {
                    // Log out and the links below stay usable while the profile is missing.
                    Section {
                        ContentUnavailableView {
                            Label("Can't load your account", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(meError)
                        } actions: {
                            Button("Try again") { Task { await session.loadMe() } }
                        }
                    }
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
            .photosPicker(isPresented: $pickingAvatar, selection: $avatarItem, matching: .images)
            .onChange(of: avatarItem) { _, item in
                guard let item else { return }
                avatarItem = nil
                Task { await saveAvatar(item) }
            }
            .confirmationDialog("Remove your profile picture?", isPresented: $confirmingAvatarRemoval, titleVisibility: .visible) {
                Button("Remove picture", role: .destructive) {
                    Task { await removeAvatar() }
                }
            } message: {
                Text("Your posts and comments show your initial instead.")
            }
            .alert("Profile picture not changed", isPresented: Binding(
                get: { avatarError != nil },
                set: { if !$0 { avatarError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(avatarError ?? "")
            }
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
                avatarMenu(me)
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

    // Tapping the picture offers to choose or remove one. It needs a username
    // (it shows beside posts) and a confirmed email (like every photo).
    @ViewBuilder
    private func avatarMenu(_ me: Me) -> some View {
        let avatar = Avatar(name: me.username ?? me.email ?? "R", url: me.avatarUrl, size: 56)
            .overlay {
                if savingAvatar {
                    Circle().fill(.black.opacity(0.4))
                    ProgressView().tint(.white)
                }
            }
        if me.username != nil && me.emailVerified {
            Menu {
                Button(me.avatarUrl == nil ? "Add profile picture" : "Choose new picture", systemImage: "photo") {
                    pickingAvatar = true
                }
                if me.avatarUrl != nil {
                    Button("Remove picture", systemImage: "trash", role: .destructive) {
                        confirmingAvatarRemoval = true
                    }
                }
            } label: {
                avatar.overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .font(.system(size: 20))
                        .background(Circle().fill(.background))
                        .offset(x: 2, y: 2)
                }
            }
            .disabled(savingAvatar)
            .accessibilityLabel(me.avatarUrl == nil ? "Add profile picture" : "Change profile picture")
        } else {
            avatar
        }
    }

    private func saveAvatar(_ item: PhotosPickerItem) async {
        savingAvatar = true
        defer { savingAvatar = false }
        do {
            guard let photo = try await PhotoEditor.prepare(item, done: "Use picture", aspect: 1) else { return }
            try await session.setAvatar(photo)
        } catch {
            avatarError = error.localizedDescription
        }
    }

    private func removeAvatar() async {
        savingAvatar = true
        defer { savingAvatar = false }
        do {
            try await session.removeAvatar()
        } catch {
            avatarError = error.localizedDescription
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

// A profile picture, or the first letter of the name until one is added.
struct Avatar: View {
    let name: String
    var url: URL? = nil
    var size: CGFloat = 36

    var body: some View {
        letter
            .overlay {
                if let url {
                    CachedImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(.circle)
            .accessibilityHidden(true)
    }

    private var letter: some View {
        Circle()
            .fill(Color.accentColor.gradient)
            .overlay {
                Text(name.prefix(1).uppercased())
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}
