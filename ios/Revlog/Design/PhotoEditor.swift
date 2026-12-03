import ImageIO
import PhotosUI
import SwiftUI
import UIKit

// Crop and rotate photos before they're added, like the website's editor
// (src/components/photo-editor.tsx). It opens over whatever is on screen,
// sheets included, and gives back the edited photos, or nil if the person
// cancels. Untouched photos come back as the same UIImage.
enum PhotoEditor {
    // Big enough to crop into and still fill the 1600 px upload, small enough
    // that ten photos at once don't run the phone out of memory.
    nonisolated static let workingEdge: CGFloat = 2400

    struct Prepared {
        var photos: [UploadPhoto]
        var problem: String?
    }

    /// Opens the editor. `aspect` locks the crop to a shape, like 1 for a profile picture.
    static func edit(_ images: [UIImage], done: String? = nil, aspect: CGFloat? = nil) async -> [UIImage]? {
        guard !images.isEmpty else { return [] }
        guard let presenter = await topController() else { return images }
        return await withCheckedContinuation { continuation in
            var finished = false
            let view = PhotoEditorView(images: images, done: done, lockedAspect: aspect) { result in
                guard !finished else { return }
                finished = true
                presenter.dismiss(animated: true)
                continuation.resume(returning: result)
            }
            let host = UIHostingController(rootView: view)
            // Over, not instead of, the screen below, so its views don't
            // disappear and reload their tasks when the editor closes.
            host.modalPresentationStyle = .overFullScreen
            host.view.backgroundColor = .black
            host.overrideUserInterfaceStyle = .dark
            presenter.present(host, animated: true)
        }
    }

    /// Loads picked photos, opens the editor, and shrinks them for upload.
    /// nil if the person cancels.
    static func prepare(_ items: [PhotosPickerItem], done: String? = nil, aspect: CGFloat? = nil) async -> Prepared? {
        var images: [UIImage] = []
        var problem: String?
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let image = await working(data) {
                images.append(image)
            } else {
                problem = PhotoPrep.Unreadable().localizedDescription
            }
        }
        guard !images.isEmpty else { return Prepared(photos: [], problem: problem) }
        guard let edited = await edit(images, done: done, aspect: aspect) else { return nil }
        var photos: [UploadPhoto] = []
        for image in edited {
            do {
                photos.append(try await shrink(image))
            } catch {
                problem = error.localizedDescription
            }
        }
        return Prepared(photos: photos, problem: problem)
    }

    /// One picked photo. nil if the person cancels.
    static func prepare(_ item: PhotosPickerItem, done: String? = nil, aspect: CGFloat? = nil) async throws -> UploadPhoto? {
        guard let data = try await item.loadTransferable(type: Data.self), let image = await working(data) else {
            throw PhotoPrep.Unreadable()
        }
        return try await prepare(image, done: done, aspect: aspect)
    }

    /// A photo already in hand, like one from the camera. nil if the person cancels.
    static func prepare(_ image: UIImage, done: String? = nil, aspect: CGFloat? = nil) async throws -> UploadPhoto? {
        guard let edited = await edit([image], done: done, aspect: aspect)?.first else { return nil }
        return try await shrink(edited)
    }

    /// Opens a saved photo to edit it again. nil if the person cancels or
    /// leaves it as it was, so nothing needs saving.
    static func reedit(_ url: URL, aspect: CGFloat? = nil) async throws -> UploadPhoto? {
        guard let image = await ImageStore.shared.image(for: url) else {
            throw LoadFailed()
        }
        guard let edited = await edit([image], done: "Save photo", aspect: aspect)?.first,
              edited !== image else { return nil }
        return try await shrink(edited)
    }

    nonisolated struct LoadFailed: LocalizedError {
        var errorDescription: String? { "That photo couldn't be loaded. Try again." }
    }

    @concurrent
    private static func shrink(_ image: UIImage) async throws -> UploadPhoto {
        try PhotoPrep.prepare(image)
    }

    /// Decodes a photo upright and no bigger than `workingEdge`, so the editor
    /// never handles a full 48-megapixel original.
    @concurrent
    static func working(_ data: Data) async -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: workingEdge,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// The same for a photo from the camera, which comes turned by its orientation flag.
    nonisolated static func working(_ image: UIImage) -> UIImage {
        let size = image.size
        let scale = min(1, workingEdge / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    // The screen on top, once any picker that just closed has finished going away.
    private static func topController() async -> UIViewController? {
        for _ in 0..<40 {
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
            var top = scene?.keyWindow?.rootViewController
            var settling = false
            while let next = top?.presentedViewController {
                if next.isBeingDismissed || next.isBeingPresented { settling = true }
                top = next
            }
            if !settling, let top { return top }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }
}

// MARK: - Editing

private struct EditItem {
    let original: UIImage
    var quarterTurns = 0
    var shown: UIImage
    var box = CGRect(x: 0, y: 0, width: 1, height: 1)

    init(_ image: UIImage) {
        original = image
        shown = image
    }

    var edited: Bool {
        quarterTurns % 4 != 0 || box.minX > 0.001 || box.minY > 0.001 || box.width < 0.999 || box.height < 0.999
    }

    func rendered() -> UIImage {
        guard edited, let cg = shown.cgImage else { return original }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let rect = CGRect(x: box.minX * w, y: box.minY * h, width: box.width * w, height: box.height * h)
            .integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard let cropped = cg.cropping(to: rect) else { return shown }
        return UIImage(cgImage: cropped)
    }
}

private enum Corner: CaseIterable {
    case topLeading, topTrailing, bottomLeading, bottomTrailing

    var left: Bool { self == .topLeading || self == .bottomLeading }
    var top: Bool { self == .topLeading || self == .topTrailing }

    var label: String {
        switch self {
        case .topLeading: "top left"
        case .topTrailing: "top right"
        case .bottomLeading: "bottom left"
        case .bottomTrailing: "bottom right"
        }
    }
}

private enum DragMode: Equatable {
    case move
    case corner(Corner)
}

private struct CropShape: Identifiable, Hashable {
    let label: String
    let value: CGFloat?
    var id: String { label }

    static let all = [CropShape(label: "Free", value: nil), CropShape(label: "4:3", value: 4 / 3), CropShape(label: "Square", value: 1)]
}

private let minSide: CGFloat = 0.08

struct PhotoEditorView: View {
    let done: String?
    let lockedAspect: CGFloat?
    let finish: ([UIImage]?) -> Void

    @State private var items: [EditItem]
    @State private var current = 0
    @State private var aspect: CGFloat?
    @State private var dragStart: CGRect?
    @State private var saving = false

    init(images: [UIImage], done: String?, lockedAspect: CGFloat?, finish: @escaping ([UIImage]?) -> Void) {
        self.done = done
        self.lockedAspect = lockedAspect
        self.finish = finish
        _aspect = State(initialValue: lockedAspect)
        _items = State(initialValue: images.map { image in
            var item = EditItem(image)
            item.box = Self.fit(lockedAspect, in: image.size)
            return item
        })
    }

    private var item: EditItem { items[current] }
    private var many: Bool { items.count > 1 }
    private var doneLabel: String { done ?? (many ? "Add \(items.count)" : "Use photo") }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    canvas(in: proxy.size)
                }
                .padding(24)
                controls
                if many { strip }
            }
            .background(.black)
            .navigationTitle(many ? "Edit photos (\(current + 1) of \(items.count))" : "Edit photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { finish(nil) }
                        .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(doneLabel, role: .confirm) { save() }
                        .disabled(saving)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Crop area

    private func canvas(in available: CGSize) -> some View {
        let image = item.shown
        let fitted = Self.fittedSize(image.size, in: available)
        let box = item.box
        let rect = CGRect(
            x: box.minX * fitted.width,
            y: box.minY * fitted.height,
            width: box.width * fitted.width,
            height: box.height * fitted.height
        )
        return ZStack(alignment: .topLeading) {
            Image(uiImage: image)
                .resizable()
                .frame(width: fitted.width, height: fitted.height)
                .accessibilityHidden(true)

            // Dims what gets cut off.
            Path { path in
                path.addRect(CGRect(origin: .zero, size: fitted))
                path.addRect(rect)
            }
            .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            // Thirds, to help line things up.
            Path { path in
                for i in 1...2 {
                    let x = rect.minX + rect.width * CGFloat(i) / 3
                    let y = rect.minY + rect.height * CGFloat(i) / 3
                    path.move(to: CGPoint(x: x, y: rect.minY))
                    path.addLine(to: CGPoint(x: x, y: rect.maxY))
                    path.move(to: CGPoint(x: rect.minX, y: y))
                    path.addLine(to: CGPoint(x: rect.maxX, y: y))
                }
            }
            .stroke(.white.opacity(0.3), lineWidth: 0.5)
            .allowsHitTesting(false)

            Rectangle()
                .strokeBorder(.white.opacity(0.9), lineWidth: 1)
                .contentShape(.rect)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .gesture(drag(.move, size: fitted))
                .accessibilityElement()
                .accessibilityLabel("Crop area")
                .accessibilityHint("Swipe up or down to change its size.")
                .accessibilityAdjustableAction { direction in
                    let step: CGFloat = direction == .increment ? 0.05 : -0.05
                    nudge(.corner(.bottomTrailing), dx: step, dy: step)
                }
                .accessibilityActions {
                    Button("Move left") { nudge(.move, dx: -0.05, dy: 0) }
                    Button("Move right") { nudge(.move, dx: 0.05, dy: 0) }
                    Button("Move up") { nudge(.move, dx: 0, dy: -0.05) }
                    Button("Move down") { nudge(.move, dx: 0, dy: 0.05) }
                }

            ForEach(Corner.allCases, id: \.self) { corner in
                CornerMark(corner: corner)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .position(x: corner.left ? rect.minX : rect.maxX, y: corner.top ? rect.minY : rect.maxY)
                    .gesture(drag(.corner(corner), size: fitted))
                    .accessibilityHidden(true)
            }
        }
        .frame(width: fitted.width, height: fitted.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func drag(_ mode: DragMode, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStart ?? item.box
                if dragStart == nil { dragStart = start }
                let dx = value.translation.width / size.width
                let dy = value.translation.height / size.height
                items[current].box = moved(mode, from: start, dx: dx, dy: dy)
            }
            .onEnded { _ in dragStart = nil }
    }

    private func nudge(_ mode: DragMode, dx: CGFloat, dy: CGFloat) {
        items[current].box = moved(mode, from: item.box, dx: dx, dy: dy)
    }

    // Moves the box, or one corner of it, by (dx, dy) in fractions of the photo.
    private func moved(_ mode: DragMode, from start: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        guard case .corner(let corner) = mode else {
            var box = start
            box.origin.x = clamp(start.minX + dx, 0, 1 - start.width)
            box.origin.y = clamp(start.minY + dy, 0, 1 - start.height)
            return box
        }
        let right = start.maxX, bottom = start.maxY
        var left = corner.left ? clamp(start.minX + dx, 0, right - minSide) : start.minX
        var top = corner.top ? clamp(start.minY + dy, 0, bottom - minSide) : start.minY
        var r = corner.left ? right : clamp(right + dx, left + minSide, 1)
        var b = corner.top ? bottom : clamp(bottom + dy, top + minSide, 1)
        if let aspect {
            // Keep the shape: height follows width, within the photo.
            let size = item.shown.size
            let ratio = aspect * size.height / size.width
            var w = r - left
            var h = w / ratio
            let maxH = corner.top ? bottom : 1 - top
            if h > maxH {
                h = maxH
                w = h * ratio
            }
            if corner.left { left = r - w } else { r = left + w }
            if corner.top { top = b - h } else { b = top + h }
        }
        return CGRect(x: left, y: top, width: r - left, height: b - top)
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 16) {
            Button("Rotate left", systemImage: "rotate.left") { rotate(-1) }
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
            Button("Rotate right", systemImage: "rotate.right") { rotate(1) }
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
            Spacer(minLength: 0)
            if lockedAspect == nil {
                Picker("Crop shape", selection: Binding(
                    get: { CropShape.all.first { $0.value == aspect } ?? CropShape.all[0] },
                    set: { choose($0.value) }
                )) {
                    ForEach(CropShape.all) { shape in
                        Text(shape.label).tag(shape)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            Spacer(minLength: 0)
            Button("Reset") { reset() }
                .disabled(!item.edited)
                .frame(minHeight: 44)
        }
        .font(.body)
        .tint(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var strip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    Button {
                        current = index
                    } label: {
                        Image(uiImage: items[index].shown)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(.rect(cornerRadius: 6))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(index == current ? Color.accentColor : .white.opacity(0.2), lineWidth: 2)
                            }
                            .overlay(alignment: .bottomTrailing) {
                                if items[index].edited {
                                    Circle().fill(Color.accentColor).frame(width: 8, height: 8).padding(4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Photo \(index + 1)\(items[index].edited ? ", edited" : "")")
                    .accessibilityAddTraits(index == current ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }

    private func rotate(_ step: Int) {
        var edit = item
        edit.quarterTurns += step
        edit.shown = Self.rotated(edit.original, quarterTurns: edit.quarterTurns)
        edit.box = Self.fit(aspect, in: edit.shown.size)
        items[current] = edit
    }

    private func choose(_ value: CGFloat?) {
        aspect = value
        items[current].box = Self.fit(value, in: item.shown.size)
    }

    private func reset() {
        aspect = lockedAspect
        var edit = EditItem(item.original)
        edit.box = Self.fit(lockedAspect, in: edit.original.size)
        items[current] = edit
    }

    private func save() {
        saving = true
        finish(items.map { $0.rendered() })
    }

    // MARK: Geometry

    private func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), high)
    }

    private static func fittedSize(_ size: CGSize, in available: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0, available.width > 0, available.height > 0 else { return .zero }
        let scale = min(available.width / size.width, available.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    // The biggest box of this shape that fits, centered.
    private static func fit(_ aspect: CGFloat?, in size: CGSize) -> CGRect {
        guard let aspect, size.width > 0, size.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let imageAspect = size.width / size.height
        if imageAspect > aspect {
            let w = aspect / imageAspect
            return CGRect(x: (1 - w) / 2, y: 0, width: w, height: 1)
        }
        let h = imageAspect / aspect
        return CGRect(x: 0, y: (1 - h) / 2, width: 1, height: h)
    }

    private static func rotated(_ image: UIImage, quarterTurns: Int) -> UIImage {
        let turns = ((quarterTurns % 4) + 4) % 4
        guard turns != 0 else { return image }
        let size = image.size
        let sideways = turns % 2 == 1
        let target = sideways ? CGSize(width: size.height, height: size.width) : size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: target.width / 2, y: target.height / 2)
            cg.rotate(by: CGFloat(turns) * .pi / 2)
            image.draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
}

// The L-shaped mark on each corner of the crop area, like the Photos app.
private struct CornerMark: View {
    let corner: Corner

    var body: some View {
        Path { path in
            let length: CGFloat = 18
            let mid: CGFloat = 22
            let x = mid, y = mid
            let sx: CGFloat = corner.left ? 1 : -1
            let sy: CGFloat = corner.top ? 1 : -1
            path.move(to: CGPoint(x: x + sx * length, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + sy * length))
        }
        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .square))
        .offset(x: corner.left ? -1.5 : 1.5, y: corner.top ? -1.5 : 1.5)
    }
}
