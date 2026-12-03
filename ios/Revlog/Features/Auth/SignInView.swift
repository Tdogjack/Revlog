import AuthenticationServices
import SwiftUI

struct SignInView: View {
    @Environment(Session.self) private var session
    @Environment(\.colorScheme) private var colorScheme
    @State private var email = ""
    @State private var password = ""
    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @State private var appleNonce = ""
    @FocusState private var focus: Field?

    private enum Field {
        case email
        case password
    }

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isSigningIn
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    VStack(spacing: 6) {
                        Image("Logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 72, height: 72)
                            .clipShape(.rect(cornerRadius: 16))
                        Text("Your car's service log, reminders, and build.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }

                Section {
                    SignInWithAppleButton(.signIn) { request in
                        appleNonce = ProviderSignIn.randomHex(32)
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = ProviderSignIn.sha256Hex(appleNonce)
                    } onCompletion: { result in
                        Task { await finishApple(result) }
                    }
                    // White on dark backgrounds and black on light, as Apple's guidelines ask.
                    .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                    // The style is read once, so a theme change rebuilds the button.
                    .id(colorScheme)
                    .frame(height: 48)
                    .listRowInsets(EdgeInsets())
                    .disabled(isSigningIn)
                }
                Section {
                    Button {
                        Task { await signInWithGoogle() }
                    } label: {
                        // Google's own "G", in its colors, as its brand rules ask.
                        HStack(spacing: 10) {
                            Image("GoogleLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 20, height: 20)
                                .accessibilityHidden(true)
                            Text("Continue with Google")
                                .font(.body.weight(.medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                    }
                    .tint(.primary)
                    .listRowInsets(EdgeInsets())
                    .disabled(isSigningIn)
                }

                Section {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                } header: {
                    Text("Or use your email")
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }

                Section {
                    Button(action: signIn) {
                        Text("Sign in")
                        .busy(isSigningIn)
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(!canSubmit)
                }

                Section {
                    NavigationLink("Create an account") { SignUpView() }
                    Link("Forgot password?", destination: Config.siteURL.appending(path: "forgot-password"))
                }
            }
            .navigationTitle("Revlog")
            .themedScreen()
        }
    }

    private func signIn() {
        guard canSubmit else { return }
        isSigningIn = true
        errorMessage = nil
        Task {
            defer { isSigningIn = false }
            do {
                try await session.signIn(
                    email: email.trimmingCharacters(in: .whitespaces),
                    password: password
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) async {
        errorMessage = nil
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return }
            isSigningIn = true
            defer { isSigningIn = false }
            do {
                let tokens = try await ProviderSignIn.apple(identityToken: credential.identityToken, nonce: appleNonce)
                session.signIn(with: tokens)
            } catch {
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = ProviderSignIn.Failed().errorDescription
        }
    }

    private func signInWithGoogle() async {
        isSigningIn = true
        errorMessage = nil
        defer { isSigningIn = false }
        do {
            if let tokens = try await ProviderSignIn.google() {
                session.signIn(with: tokens)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    SignInView().environment(Session())
}
