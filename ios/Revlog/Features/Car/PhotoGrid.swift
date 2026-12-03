import PhotosUI
import SwiftUI

// Where a gallery photo belongs on the server: the build, or a record or mod.
nonisolated enum PhotoTarget: Sendable {
    case build
    case record(String)
    case mod(String)

    var fields: [String: String] {
        switch self {
        case .build: ["kind": "build"]
        case .record(let id): ["kind": "record", "targetId": id]
        case .mod(let id): ["kind": "mod", "targetId": id]
        }
    }
}

enum CarPhotos {
    /// Uploads one at a time, like the website, to stay under the size limit.
    /// Returns how many failed.
    static func upload(_ photos: [UploadPhoto], carId: String, to target: PhotoTarget,
                       progress: (Int) -> Void = { _ in }) async -> (failed: Int, lastError: String?) {
        var failed = 0
        var lastError: String?
        for (index, photo) in photos.enumerated() {
            progress(index + 1)
            do {
                let _: Empty = try await APIClient.shared.upload(
                    "vehicles/\(carId)/photos",
                    photo: photo,
                    fields: target.fields
                )
            } catch {
                failed += 1
                lastError = error.localizedDescription
            }
        }
        return (failed, lastError)
    }

    /// For photos already prepared, like a scanned receipt. Returns how many failed.
    static func upload(prepared photos: [UploadPhoto], carId: String, to target: PhotoTarget) async -> Int {
        await upload(photos, carId: carId, to: target).failed
    }

    /// Saves an edited copy over a gallery photo.
    static func replace(_ photo: CarPhoto, with edited: UploadPhoto, carId: String) async throws {
        let _: Empty = try await APIClient.shared.upload("vehicles/\(carId)/photos/\(photo.id)", method: "PUT", photo: edited)
    }

    static func delete(_ photo: CarPhoto, carId: String) async throws {
        let _: Empty = try await APIClient.shared.request("vehicles/\(carId)/photos/\(photo.id)", method: "DELETE")
    }
}

struct PhotosSection: View {
    let car: CarDetail
    let onChange: () -> Void

    @State private var picked: [PhotosPickerItem] = []
    @State private var uploading: (current: Int, total: Int)?
    @State private var problem: String?

    // The limit counts build photos; photos on records and mods have their own.
    private var buildCount: Int { car.photos.filter { $0.recordId == nil && $0.modId == nil }.count }
    private var room: Int { max(0, car.photoLimit - buildCount) }

    var body: some View {
        Section {
            if !car.photos.isEmpty {
                PhotoGrid(photos: car.photos, carId: car.id, onChange: onChange)
            }
            if let uploading {
                HStack(spacing: 12) {
                    SkeletonBlock(width: 44, height: 44, cornerRadius: 8)
                    Text(uploading.total > 1 ? "Adding \(uploading.current) of \(uploading.total)…" : "Adding photo…")
                        .foregroundStyle(.secondary)
                }
                .busy(true)
            } else if !car.canUpload {
                Label("Confirm your email to add photos. Resend the link from Account.", systemImage: "camera")
                    .foregroundStyle(.secondary)
            } else if room > 0 {
                PhotosPicker(
                    selection: $picked,
                    maxSelectionCount: room,
                    selectionBehavior: .ordered,
                    matching: .images
                ) {
                    Label("Add photos", systemImage: "photo.badge.plus")
                }
            }
        } header: {
            Text("Photos")
        } footer: {
            if car.canUpload {
                Text(room > 0 ? "\(buildCount) of \(car.photoLimit) build photos." : "No room left. Delete a photo to add another.")
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await upload(items) }
        }
        .alert("Photos not added", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func upload(_ items: [PhotosPickerItem]) async {
        guard let prepared = await PhotoEditor.prepare(items) else { return }
        let photos = prepared.photos
        guard !photos.isEmpty else {
            problem = prepared.problem
            return
        }
        uploading = (1, photos.count)
        let result = await CarPhotos.upload(photos, carId: car.id, to: .build) { current in
            uploading = (current, photos.count)
        }
        uploading = nil
        onChange()
        if result.failed > 0 {
            problem = result.failed == photos.count
                ? (result.lastError ?? "Check your connection and try again.")
                : "\(result.failed) of \(photos.count) didn't upload. \(result.lastError ?? "")"
        } else if let skipped = prepared.problem {
            problem = skipped
        }
    }
}

struct PhotoGrid: View {
    let photos: [CarPhoto]
    let carId: String
    var onChange: () -> Void = {}
    @State private var selected: CarPhoto?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 4)], spacing: 4) {
            ForEach(photos) { photo in
                Button {
                    selected = photo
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
                        .clipShape(.rect(cornerRadius: 6))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo")
            }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        .fullScreenCover(item: $selected) { photo in
            PhotoViewer(photos: photos, startingAt: photo, carId: carId, onChange: onChange)
        }
    }
}

private struct PhotoViewer: View {
    let photos: [CarPhoto]
    let carId: String
    let onChange: () -> Void
    @State private var currentId: String
    @State private var confirmingDelete = false
    @State private var saving = false
    @State private var problem: String?
    @State private var problemTitle = "Photo not deleted"
    @Environment(\.dismiss) private var dismiss

    init(photos: [CarPhoto], startingAt photo: CarPhoto, carId: String, onChange: @escaping () -> Void) {
        self.photos = photos
        self.carId = carId
        self.onChange = onChange
        _currentId = State(initialValue: photo.id)
    }

    private var current: CarPhoto? { photos.first { $0.id == currentId } }

    var body: some View {
        NavigationStack {
            PhotoPager(photos: photos.map(PagerPhoto.init), currentId: $currentId)
                .background(.black)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
                if let current {
                    ToolbarItem(placement: .bottomBar) {
                        ShareLink(item: current.url) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                    ToolbarSpacer(placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button("Edit photo", systemImage: "crop.rotate") {
                            Task { await edit(current) }
                        }
                        .disabled(saving)
                        .busy(saving)
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete photo", systemImage: "trash", role: .destructive) {
                            confirmingDelete = true
                        }
                        .confirmationDialog("Delete this photo?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                            Button("Delete photo", role: .destructive) {
                                Task { await delete(current) }
                            }
                        } message: {
                            Text("This can't be undone.")
                        }
                    }
                }
            }
            .alert(problemTitle, isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func delete(_ photo: CarPhoto) async {
        do {
            try await CarPhotos.delete(photo, carId: carId)
            onChange()
            dismiss()
        } catch {
            problemTitle = "Photo not deleted"
            problem = error.localizedDescription
        }
    }

    // Crops or rotates a saved photo and saves it over the original.
    private func edit(_ photo: CarPhoto) async {
        saving = true
        defer { saving = false }
        do {
            guard let edited = try await PhotoEditor.reedit(photo.url) else { return }
            try await CarPhotos.replace(photo, with: edited, carId: carId)
            onChange()
            dismiss()
        } catch {
            problemTitle = "Photo not saved"
            problem = error.localizedDescription
        }
    }
}

// Photos picked in a service or mod form, uploaded once the entry is saved.
struct FormPhotosSection: View {
    let existing: [CarPhoto]
    let carId: String
    let canUpload: Bool
    let room: Int
    @Binding var photos: [UploadPhoto]
    @State private var picked: [PhotosPickerItem] = []
    @State private var problem: String?

    private var left: Int { max(0, room - photos.count) }

    var body: some View {
        Section {
            if !existing.isEmpty {
                PhotoGrid(photos: existing, carId: carId)
            }
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(photos.indices, id: \.self) { index in
                            preview(index)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if !canUpload {
                Text("Confirm your email to add photos.")
                    .foregroundStyle(.secondary)
            } else if left > 0 {
                PhotosPicker(selection: $picked, maxSelectionCount: left, selectionBehavior: .ordered, matching: .images) {
                    Label("Add photos", systemImage: "photo.badge.plus")
                }
            }
        } header: {
            Text("Photos")
                .onChange(of: picked) { _, items in
                    guard !items.isEmpty else { return }
                    picked = []
                    Task { await add(items) }
                }
        } footer: {
            if let problem {
                Text(problem).foregroundStyle(.red)
            } else if !photos.isEmpty {
                Text(photos.count == 1 ? "1 photo is added when you save." : "\(photos.count) photos are added when you save.")
            }
        }
    }

    @ViewBuilder
    private func preview(_ index: Int) -> some View {
        if let image = UIImage(data: photos[index].data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 72, height: 72)
                .clipShape(.rect(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    Button("Remove photo", systemImage: "xmark.circle.fill") {
                        withAnimation { _ = photos.remove(at: index) }
                    }
                    .labelStyle(.iconOnly)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
                    .padding(2)
                }
                .contextMenu {
                    Button("Edit photo", systemImage: "crop.rotate") {
                        Task { await edit(index, image) }
                    }
                    Button("Remove", systemImage: "trash", role: .destructive) {
                        withAnimation { _ = photos.remove(at: index) }
                    }
                }
        }
    }

    private func add(_ items: [PhotosPickerItem]) async {
        problem = nil
        guard let prepared = await PhotoEditor.prepare(items) else { return }
        photos += prepared.photos.prefix(left)
        problem = prepared.problem
    }

    private func edit(_ index: Int, _ image: UIImage) async {
        problem = nil
        do {
            guard let edited = try await PhotoEditor.prepare(image, done: "Save photo"),
                  photos.indices.contains(index) else { return }
            photos[index] = edited
        } catch {
            problem = error.localizedDescription
        }
    }
}
