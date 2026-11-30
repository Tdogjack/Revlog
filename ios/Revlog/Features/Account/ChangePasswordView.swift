import SwiftUI

private nonisolated struct PasswordBody: Encodable {
    let password: String
    let confirm: String
}

struct ChangePasswordView: View {
    @State private var password = ""
    @State private var confirm = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var changed = false
    @Environment(\.dismiss) private var dismiss

    private var canSave: Bool {
        !isSaving && PasswordRules.passes(password) && password == confirm
    }

    var body: some View {
        ThemedForm {
            Section {
                SecureField("New password", text: $password)
                    .textContentType(.newPassword)
                SecureField("New password again", text: $confirm)
                    .textContentType(.newPassword)
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    PasswordChecklist(password: password)
                    if !confirm.isEmpty, confirm != password {
                        Text("The passwords don't match.").foregroundStyle(.red)
                    }
                }
                .padding(.top, 4)
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Change password")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView()
                } else {
                    Button("Save", role: .confirm) { Task { await save() } }
                        .disabled(!canSave)
                }
            }
        }
        .alert("Password changed", isPresented: $changed) {
            Button("OK") { dismiss() }
        } message: {
            Text("Use the new password the next time you log in.")
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "me/password",
                method: "POST",
                body: PasswordBody(password: password, confirm: confirm)
            )
            changed = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
