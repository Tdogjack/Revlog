import PhotosUI
import SwiftUI

// A photo on a post being written: one it already has, one copied from the
// garage, or a new upload.
enum PostEntry: Identifiable {
    case existing(PostPhoto)
    case garage(PostPhoto)
    case upload(id: UUID, photo: UploadPhoto, preview: UIImage)

    var id: String {
        switch self {
        case .existing(let photo): "post-\(photo.id)"
        case .garage(let photo): "garage-\(photo.id)"
        case .upload(let id, _, _): "upload-\(id)"
        }
    }

    // What a saved post sends: garage photos to copy, and photos it keeps.
    static func ids(_ entries: [PostEntry]) -> (photoIds: [String], keepPhotoIds: [String]) {
        var photoIds: [String] = []
        var keep: [String] = []
        for entry in entries {
            switch entry {
            case .garage(let photo): photoIds.append(photo.id)
            case .existing(let photo): keep.append(photo.id)
            case .upload: break
            }
        }
        return (photoIds, keep)
    }

    /// After the post itself is saved: uploads the new photos, then puts every
    /// photo in the order shown. Returns how many uploads failed.
    static func finish(_ saved: SavedPost, entries: [PostEntry]) async -> Int {
        struct Uploaded: Decodable { let id: String }
        struct Order: Encodable { let order: [String] }
        var uploaded: [String: String] = [:]
        var failed = 0
        for entry in entries {
            guard case .upload(_, let photo, _) = entry else { continue }
            do {
                let result: Uploaded = try await APIClient.shared.upload("community/posts/\(saved.id)/photos", photo: photo)
                uploaded[entry.id] = result.id
            } catch {
                failed += 1
            }
        }
        let order = entries.compactMap { entry -> String? in
            switch entry {
            case .existing(let photo): photo.id
            case .garage(let photo): saved.added[photo.id]
            case .upload: uploaded[entry.id]
            }
        }
        if order.count > 1 {
            let _: Empty? = try? await APIClient.shared.request(
                "community/posts/\(saved.id)/photos",
                method: "PUT",
                body: Order(order: order)
            )
        }
        return failed
    }
}

extension CarPhoto {
    var asPostPhoto: PostPhoto { PostPhoto(id: id, url: url, thumbUrl: thumbUrl) }
}

struct PostPhotosEditor: View {
    @Binding var entries: [PostEntry]
    let garage: [PostPhoto]
    let maxPhotos: Int

    @State private var picked: [PhotosPickerItem] = []
    @State private var choosingGarage = false
    @State private var problem: String?

    private var room: Int { max(0, maxPhotos - entries.count) }

    var body: some View {
        Section {
            if !entries.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            thumbnail(entry)
                                .overlay(alignment: .topLeading) {
                                    if index == 0 {
                                        Text("Cover")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(.ultraThinMaterial, in: .capsule)
                                            .padding(4)
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    Button("Remove photo", systemImage: "xmark.circle.fill") {
                                        withAnimation { _ = entries.remove(at: index) }
                                    }
                                    .labelStyle(.iconOnly)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .padding(4)
                                }
                                .contextMenu {
                                    if case .upload(_, _, let preview) = entry {
                                        Button("Edit photo", systemImage: "crop.rotate") {
                                            Task { await edit(entry.id, preview) }
                                        }
                                    }
                                    if index > 0 {
                                        Button("Make cover", systemImage: "star") { move(index, to: 0) }
                                        Button("Move left", systemImage: "arrow.left") { move(index, to: index - 1) }
                                    }
                                    if index < entries.count - 1 {
                                        Button("Move right", systemImage: "arrow.right") { move(index, to: index + 1) }
                                    }
                                    Button("Remove", systemImage: "trash", role: .destructive) {
                                        withAnimation { _ = entries.remove(at: index) }
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
            }
            if room > 0 {
                if !availableGarage.isEmpty {
                    Button("Choose from garage", systemImage: "car") { choosingGarage = true }
                }
                PhotosPicker(selection: $picked, maxSelectionCount: room, selectionBehavior: .ordered, matching: .images) {
                    Label("Add from library", systemImage: "photo.badge.plus")
                }
            }
        } header: {
            // The sheet and picker handler hang on the header, one view that's
            // always there. On the Section they'd be copied onto every row, and
            // the copies opening at once closed the whole post composer.
            Text("Photos")
                .onChange(of: picked) { _, items in
                    guard !items.isEmpty else { return }
                    picked = []
                    Task { await add(items) }
                }
                .sheet(isPresented: $choosingGarage) {
                    GaragePhotoChooser(photos: availableGarage, limit: room) { chosen in
                        entries += chosen.map(PostEntry.garage)
                    }
                }
        } footer: {
            if let problem {
                Text(problem).foregroundStyle(.red)
            } else {
                Text("Up to \(maxPhotos). The first is the cover. Touch and hold a photo to move it.")
            }
        }
    }

    // Garage photos not already on the post.
    private var availableGarage: [PostPhoto] {
        let used = Set(entries.compactMap { entry -> String? in
            if case .garage(let photo) = entry { photo.id } else { nil }
        })
        return garage.filter { !used.contains($0.id) }
    }

    private func move(_ from: Int, to: Int) {
        withAnimation {
            let entry = entries.remove(at: from)
            entries.insert(entry, at: to)
        }
    }

    @ViewBuilder
    private func thumbnail(_ entry: PostEntry) -> some View {
        Group {
            switch entry {
            case .existing(let photo), .garage(let photo):
                CachedImage(url: photo.thumbUrl ?? photo.url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(.quaternary)
                }
            case .upload(_, _, let preview):
                Image(uiImage: preview).resizable().scaledToFill()
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(.rect(cornerRadius: 8))
    }

    private func add(_ items: [PhotosPickerItem]) async {
        problem = nil
        guard let prepared = await PhotoEditor.prepare(Array(items.prefix(room))) else { return }
        for photo in prepared.photos.prefix(room) {
            guard let preview = UIImage(data: photo.data) else { continue }
            entries.append(.upload(id: UUID(), photo: photo, preview: preview))
        }
        problem = prepared.problem
    }

    // A new photo can be cropped again before the post is shared.
    private func edit(_ id: String, _ preview: UIImage) async {
        problem = nil
        do {
            guard let photo = try await PhotoEditor.prepare(preview, done: "Save photo"),
                  let image = UIImage(data: photo.data),
                  let index = entries.firstIndex(where: { $0.id == id }) else { return }
            entries[index] = .upload(id: UUID(), photo: photo, preview: image)
        } catch {
            problem = error.localizedDescription
        }
    }
}

private struct GaragePhotoChooser: View {
    let photos: [PostPhoto]
    let limit: Int
    let onChoose: ([PostPhoto]) -> Void

    @State private var chosen: [String] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 4)], spacing: 4) {
                    ForEach(photos) { photo in
                        let order = chosen.firstIndex(of: photo.id)
                        Button {
                            toggle(photo.id)
                        } label: {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    CachedImage(url: photo.thumbUrl ?? photo.url) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: {
                                        Rectangle().fill(.quaternary)
                                    }
                                    .allowsHitTesting(false)
                                }
                                .clipped()
                                .overlay(alignment: .topTrailing) {
                                    ZStack {
                                        Circle().fill(order == nil ? Color.black.opacity(0.3) : Color.accentColor)
                                        Circle().strokeBorder(.white, lineWidth: 2)
                                        if let order { Text("\(order + 1)").font(.caption.bold()).foregroundStyle(.white) }
                                    }
                                    .frame(width: 26, height: 26)
                                    .padding(6)
                                }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(order == nil ? "Photo" : "Photo, chosen \(order! + 1)")
                    }
                }
                .padding(4)
            }
            .navigationTitle("Choose from garage")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", role: .confirm) {
                        onChoose(chosen.compactMap { id in photos.first { $0.id == id } })
                        dismiss()
                    }
                    .disabled(chosen.isEmpty)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if let index = chosen.firstIndex(of: id) {
            chosen.remove(at: index)
        } else if chosen.count < limit {
            chosen.append(id)
        }
    }
}
