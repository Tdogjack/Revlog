import SwiftUI

struct SignUpView: View {
    @Environment(Session.self) private var session
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var agreed = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var checkEmail = false

    private var canSubmit: Bool {
        !isSaving && !email.trimmed.isEmpty && UsernameRules.normalize(username).count >= 3
            && PasswordRules.passes(password) && agreed
    }

    var body: some View {
        ThemedForm {
            Section {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Username", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("Your username shows on community posts. \(UsernameRules.hint)")
            }
            Section {
                SecureField("Password", text: $password)
                    .textContentType(.newPassword)
            } footer: {
                PasswordChecklist(password: password).padding(.top, 4)
            }
            Section {
                Toggle(isOn: $agreed) {
                    Text("I agree to the [Terms](\(Config.siteURL.absoluteString)/terms) and [Privacy Policy](\(Config.siteURL.absoluteString)/privacy)")
                }
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            }
            Section {
                Button {
                    Task { await signUp() }
                } label: {
                    ZStack {
                        Text("Create account").opacity(isSaving ? 0 : 1)
                        if isSaving { ProgressView() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(!canSubmit)
            }
        }
        .navigationTitle("Create account")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .alert("Check your email", isPresented: $checkEmail) {
            Button("OK") {}
        } message: {
            Text("We sent a link to \(email.trimmed). Open it to confirm your account, then sign in.")
        }
    }

    private func signUp() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let signedIn = try await session.signUp(
                email: email.trimmed,
                password: password,
                username: UsernameRules.normalize(username),
                agreed: agreed
            )
            if !signedIn { checkEmail = true }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
