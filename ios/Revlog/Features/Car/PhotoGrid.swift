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
    static func upload(_ items: [PhotosPickerItem], carId: String, to target: PhotoTarget,
                       progress: (Int) -> Void = { _ in }) async -> (failed: Int, lastError: String?) {
        var failed = 0
        var lastError: String?
        for (index, item) in items.enumerated() {
            progress(index + 1)
            do {
                let photo = try await PhotoPrep.load(item)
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
        var failed = 0
        for photo in photos {
            do {
                let _: Empty = try await APIClient.shared.upload("vehicles/\(carId)/photos", photo: photo, fields: target.fields)
            } catch {
                failed += 1
            }
        }
        return failed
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
        uploading = (1, items.count)
        let result = await CarPhotos.upload(items, carId: car.id, to: .build) { current in
            uploading = (current, items.count)
        }
        uploading = nil
        onChange()
        if result.failed > 0 {
            problem = result.failed == items.count
                ? (result.lastError ?? "Check your connection and try again.")
                : "\(result.failed) of \(items.count) didn't upload. \(result.lastError ?? "")"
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
    @State private var problem: String?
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
            TabView(selection: $currentId) {
                ForEach(photos) { photo in
                    CachedImage(url: photo.url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        // The grid already loaded the small copy, so show it while the full one arrives.
                        CachedImage(url: photo.thumbUrl) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Color.clear
                        }
                        .busy(true)
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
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
            .alert("Photo not deleted", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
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
    @Binding var picked: [PhotosPickerItem]
    @State private var previews: [Image] = []

    var body: some View {
        Section {
            if !existing.isEmpty {
                PhotoGrid(photos: existing, carId: carId)
            }
            if !previews.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(previews.indices, id: \.self) { index in
                            previews[index]
                                .resizable()
                                .scaledToFill()
                                .frame(width: 72, height: 72)
                                .clipShape(.rect(cornerRadius: 6))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if !canUpload {
                Text("Confirm your email to add photos.")
                    .foregroundStyle(.secondary)
            } else if room > 0 {
                let title = picked.isEmpty ? "Add photos" : "Change new photos"
                PhotosPicker(selection: $picked, maxSelectionCount: room, selectionBehavior: .ordered, matching: .images) {
                    Label(title, systemImage: "photo.badge.plus")
                }
            }
        } header: {
            Text("Photos")
        } footer: {
            if !picked.isEmpty {
                Text(picked.count == 1 ? "1 photo is added when you save." : "\(picked.count) photos are added when you save.")
            }
        }
        .task(id: picked) {
            var next: [Image] = []
            for item in picked {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    next.append(Image(uiImage: image))
                }
            }
            previews = next
        }
    }
}
