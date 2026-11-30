import SwiftUI

private nonisolated struct BuildBody: Encodable {
    let vehicleId: String
    let title: String
    let body: String
    let showParts: Bool
    let photoIds: [String]
    let keepPhotoIds: [String]
}

// Each car has one public build: this posts it, or updates the one it has.
struct BuildPostView: View {
    let vehicleId: String
    let onSaved: (String) -> Void

    @State private var draft: BuildDraft?
    @State private var loadError: String?
    @State private var title = ""
    @State private var text = ""
    @State private var showParts = true
    @State private var entries: [PostEntry] = []
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var needsUsername = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(draft?.post == nil ? "Post your build" : "Edit build")
                .themedScreen()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button(draft?.post == nil ? "Post" : "Save", role: .confirm) { Task { await save() } }
                                .disabled(draft == nil || title.trimmed.isEmpty)
                        }
                    }
                }
                .task { await load() }
                .interactiveDismissDisabled(isSaving)
                .sheet(isPresented: $needsUsername) {
                    NavigationStack { UsernameView() }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let draft {
            ThemedForm {
                Section {
                    TextField("Title", text: $title)
                    TextField("About the build (optional)", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                } footer: {
                    Text("Your installed mods are listed on the post automatically.")
                }
                if draft.partCount > 0 {
                    Section {
                        Toggle("Share the parts list", isOn: $showParts)
                    } footer: {
                        Text(draft.partCount == 1 ? "1 part with its link and price." : "\(draft.partCount) parts with their links and prices.")
                    }
                }
                PostPhotosEditor(entries: $entries, garage: draft.gallery, maxPhotos: draft.maxPhotos)
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Can't load your build", systemImage: "wifi.exclamationmark")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else {
            ProgressView()
        }
    }

    private func load() async {
        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "vehicleId", value: vehicleId)]
        do {
            let loaded: BuildDraft = try await APIClient.shared.request("community/build\(parts.string ?? "")")
            draft = loaded
            title = loaded.post?.title ?? loaded.defaultTitle
            text = loaded.post?.body ?? ""
            showParts = loaded.post?.showParts ?? true
            entries = loaded.post?.photos.map(PostEntry.existing) ?? []
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        let ids = PostEntry.ids(entries)
        do {
            let saved: SavedPost = try await APIClient.shared.request(
                "community/build",
                method: "PUT",
                body: BuildBody(
                    vehicleId: vehicleId, title: title, body: text, showParts: showParts,
                    photoIds: ids.photoIds, keepPhotoIds: ids.keepPhotoIds
                )
            )
            _ = await PostEntry.finish(saved, entries: entries)
            onSaved(saved.id)
            dismiss()
        } catch let error as APIError where error.status == 409 {
            needsUsername = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
