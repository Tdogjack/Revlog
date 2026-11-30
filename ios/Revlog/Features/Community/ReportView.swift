import SwiftUI

struct ReportView: View {
    let target: ReportTarget

    @State private var reasons: [CommunityOptions.Option] = []
    @State private var reason = ""
    @State private var details = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var sent = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    if reasons.isEmpty {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    Picker("Reason", selection: $reason) {
                        ForEach(reasons, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("What's wrong with this \(target.noun)?")
                }
                Section {
                    TextField("Anything that helps us understand (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...8)
                } footer: {
                    Text("Revlog's moderators review every report. @\(target.username) isn't told who reported them.")
                }
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Report \(target.noun)")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button("Send", role: .confirm) { Task { await send() } }
                            .disabled(reason.isEmpty)
                    }
                }
            }
            .task {
                reasons = (try? await CommunityOptionsStore.load().reasons) ?? []
            }
            .alert("Report sent", isPresented: $sent) {
                Button("OK") { dismiss() }
            } message: {
                Text("Thanks. A moderator will take a look.")
            }
        }
    }

    private func send() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await CommunityActions.report(kind: target.kind, targetId: target.id, reason: reason, details: details)
            sent = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
