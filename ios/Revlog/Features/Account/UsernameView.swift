import SwiftUI

struct UsernameView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        ThemedForm {
            Section {
                TextField("Username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
            } footer: {
                Text("Shown on your community posts and comments. \(UsernameRules.hint)")
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Choose username")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView()
                } else {
                    Button("Save", role: .confirm) { Task { await save() } }
                        .disabled(UsernameRules.normalize(username).count < 3)
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await session.chooseUsername(UsernameRules.normalize(username))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
