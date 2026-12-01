import SwiftUI

private nonisolated struct NewPostBody: Encodable {
    let vehicleId: String
    let modId: String?
    let tag: String
    let title: String
    let body: String
    let showParts: Bool
    let photoIds: [String]
}

private nonisolated struct EditPostBody: Encodable {
    let title: String
    let body: String
    let tag: String
    let showParts: Bool
    let keepPhotoIds: [String]
    let photoIds: [String]
}

// Writes a new post, or edits one. A car's public build has its own screen.
struct PostComposerView: View {
    let editing: FeedPost?
    let onSaved: (String) -> Void

    @State private var cars: [GarageCar] = []
    @State private var options: CommunityOptions?
    @State private var car: CarDetail?
    @State private var vehicleId: String
    @State private var modId: String
    @State private var tag: String
    @State private var title: String
    @State private var text: String
    @State private var showParts: Bool
    @State private var entries: [PostEntry]
    @State private var loadError: String?
    @State private var errorMessage: String?
    @State private var isSaving = false
    @State private var needsUsername = false
    @State private var confirmingDiscard = false
    @Environment(\.dismiss) private var dismiss

    private static let maxPhotos = 10

    init(editing: FeedPost? = nil, vehicleId: String? = nil, modId: String? = nil, onSaved: @escaping (String) -> Void) {
        self.editing = editing
        self.onSaved = onSaved
        _vehicleId = State(initialValue: editing?.vehicleId ?? vehicleId ?? "")
        _modId = State(initialValue: editing?.modId ?? modId ?? "")
        _tag = State(initialValue: editing?.tag ?? (modId == nil ? "progress" : "mod"))
        _title = State(initialValue: editing?.title ?? "")
        _text = State(initialValue: editing?.body ?? "")
        _showParts = State(initialValue: editing?.showParts ?? false)
        _entries = State(initialValue: editing?.photos.map(PostEntry.existing) ?? [])
    }

    private var isEditing: Bool { editing != nil }

    private var canSave: Bool {
        !isSaving && !vehicleId.isEmpty && !title.trimmed.isEmpty
    }

    private var hasChanges: Bool {
        guard let editing else { return !title.isEmpty || !text.isEmpty || !entries.isEmpty }
        return title != editing.title || text != (editing.body ?? "") || tag != editing.tag
            || showParts != editing.showParts || entries.map(\.id) != editing.photos.map { "post-\($0.id)" }
    }

    // Garage photos that can go on a post: not service photos, and for a mod
    // post, that mod's photos first.
    private var garagePhotos: [PostPhoto] {
        guard let car else { return [] }
        let usable = car.photos.filter { $0.recordId == nil && ($0.modId == nil || modId.isEmpty || $0.modId == modId) }
        let sorted = modId.isEmpty ? usable : usable.filter { $0.modId == modId } + usable.filter { $0.modId != modId }
        return sorted.map(\.asPostPhoto)
    }

    // Parts the post can link to, as the website counts them: the chosen mod's
    // parts, or the parts of every installed mod. Nil until the car loads.
    private var shareableParts: [CarPart]? {
        guard let car else { return nil }
        let mods = modId.isEmpty ? car.mods.filter { $0.status == .installed } : car.mods.filter { $0.id == modId }
        return mods.flatMap(\.parts)
    }

    private var partScope: String { modId.isEmpty ? "your installed mods" : "this mod" }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(isEditing ? "Edit post" : "New post")
                .themedScreen()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .task { await loadLists() }
                .task(id: vehicleId) { await loadCar() }
                .interactiveDismissDisabled(hasChanges || isSaving)
                .sheet(isPresented: $needsUsername) {
                    NavigationStack { UsernameView() }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let options, !cars.isEmpty || isEditing {
            ThemedForm {
                Section {
                    if isEditing {
                        LabeledContent("Car", value: editing?.carName ?? "")
                    } else {
                        Picker("Car", selection: $vehicleId) {
                            if vehicleId.isEmpty { Text("Choose").tag("") }
                            ForEach(cars) { car in
                                Text(car.nickname ?? car.name).tag(car.id)
                            }
                        }
                        .onChange(of: vehicleId) {
                            // Garage photos belong to a car, so a new car drops the old car's.
                            modId = ""
                            entries.removeAll { if case .garage = $0 { true } else { false } }
                        }
                    }
                    Picker("Type of post", selection: $tag) {
                        // The car's public build is posted from its car page.
                        ForEach(options.tags.filter { $0.value != "build" }, id: \.value) {
                            Text($0.label).tag($0.value)
                        }
                    }
                    if !isEditing, let mods = car?.mods, !mods.isEmpty {
                        Picker("Mod", selection: $modId) {
                            Text("None").tag("")
                            ForEach(mods) { mod in
                                Text(mod.brand.map { "\($0) \(mod.part)" } ?? mod.part).tag(mod.id)
                            }
                        }
                    }
                }
                partLinksSection
                Section {
                    TextField("Title", text: $title)
                    TextField("What's new? (optional)", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                }
                PostPhotosEditor(entries: $entries, garage: garagePhotos, maxPhotos: Self.maxPhotos)
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Can't start a post", systemImage: "wifi.exclamationmark")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try again") { Task { await loadLists() } }
            }
        } else if options != nil, cars.isEmpty {
            ContentUnavailableView(
                "Add a car first",
                systemImage: "car",
                description: Text("Posts are shared from a car in your garage.")
            )
        } else {
            SkeletonForm(sections: 2, rows: 3)
        }
    }

    private var partLinksSection: some View {
        let count = shareableParts?.count
        return Section {
            Toggle("Include part links", isOn: $showParts)
                .disabled((count ?? 0) == 0)
        } footer: {
            if let count {
                Text(count == 0
                    ? "No parts on \(partScope) yet. Add parts with links on the car's page to share them."
                    : "Lists \(count) \(count == 1 ? "part" : "parts") from \(partScope) with their links and current prices. Stays up to date as you edit them.")
            }
        }
        .onChange(of: count) { _, count in
            if count == 0 { showParts = false }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", role: .cancel) {
                if hasChanges { confirmingDiscard = true } else { dismiss() }
            }
            .confirmationDialog(isEditing ? "Discard your changes?" : "Discard this post?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(isEditing ? "Save" : "Post", role: .confirm) { Task { await save() } }
                .disabled(!canSave)
                .busy(isSaving)
        }
    }

    private func loadLists() async {
        do {
            options = try await CommunityOptionsStore.load()
            if !isEditing {
                cars = try await APIClient.shared.request("vehicles")
                if vehicleId.isEmpty, cars.count == 1 { vehicleId = cars[0].id }
            }
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func loadCar() async {
        guard !vehicleId.isEmpty else {
            car = nil
            return
        }
        car = try? await APIClient.shared.request("vehicles/\(vehicleId)")
        // Sharing a mod starts with its photos.
        if !isEditing, !modId.isEmpty, entries.isEmpty {
            entries = garagePhotos.filter { photo in
                car?.photos.contains { $0.id == photo.id && $0.modId == modId } == true
            }
            .prefix(Self.maxPhotos)
            .map(PostEntry.garage)
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        let ids = PostEntry.ids(entries)
        do {
            let saved: SavedPost
            if let editing {
                saved = try await APIClient.shared.request(
                    "community/posts/\(editing.id)",
                    method: "PATCH",
                    body: EditPostBody(
                        title: title, body: text, tag: tag, showParts: showParts,
                        keepPhotoIds: ids.keepPhotoIds, photoIds: ids.photoIds
                    )
                )
            } else {
                saved = try await APIClient.shared.request(
                    "community/posts",
                    method: "POST",
                    body: NewPostBody(
                        vehicleId: vehicleId, modId: modId.isEmpty ? nil : modId, tag: tag,
                        title: title, body: text, showParts: showParts, photoIds: ids.photoIds
                    )
                )
            }
            // The post is live now, so a failed photo doesn't lose it.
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
