import SwiftUI
import UIKit

/// One photo in a full-screen pager: the full image, and the small copy to show while it loads.
struct PagerPhoto: Identifiable, Equatable {
    let id: String
    let url: URL
    let thumbUrl: URL?
}

extension PagerPhoto {
    init(_ photo: CarPhoto) { self.init(id: photo.id, url: photo.url, thumbUrl: photo.thumbUrl) }
    init(_ photo: PostPhoto) { self.init(id: photo.id, url: photo.url, thumbUrl: photo.thumbUrl) }
}

// Full-screen photos to swipe through, each one zoomable by pinching or double-tapping.
// A paging ScrollView rather than a page-style TabView: the TabView could stop
// between two photos when a page's image changed mid-swipe.
struct PhotoPager: View {
    let photos: [PagerPhoto]
    @Binding var currentId: String

    @State private var position: String?
    @State private var zoomed = false

    init(photos: [PagerPhoto], currentId: Binding<String>) {
        self.photos = photos
        _currentId = currentId
        _position = State(initialValue: currentId.wrappedValue)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(photos) { photo in
                        ZoomablePhoto(photo: photo, isCurrent: photo.id == currentId, zoomed: $zoomed)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(photo.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $position)
            .scrollIndicators(.hidden)
            // While zoomed in, a drag moves around the photo instead of turning the page.
            .scrollDisabled(zoomed)
            .ignoresSafeArea()

            if photos.count > 1 && !zoomed {
                PageDots(count: photos.count, current: photos.firstIndex { $0.id == currentId } ?? 0)
                    .padding(.bottom, 12)
            }
        }
        .onChange(of: position) { _, id in
            if let id, id != currentId {
                currentId = id
                zoomed = false
            }
        }
        .task(id: currentId) { await loadNeighbours() }
    }

    // Fetch the photos either side, so a swipe lands on the full image rather than the small copy.
    private func loadNeighbours() async {
        guard let index = photos.firstIndex(where: { $0.id == currentId }) else { return }
        for neighbour in [index - 1, index + 1] where photos.indices.contains(neighbour) {
            _ = await ImageStore.shared.image(for: photos[neighbour].url)
        }
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    // Past this many, dots would run off the screen, so it counts instead.
    private let maxDots = 20

    var body: some View {
        Group {
            if count > maxDots {
                Text("\(current + 1) of \(count)")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            } else {
                HStack(spacing: 7) {
                    ForEach(0..<count, id: \.self) { index in
                        Circle()
                            .fill(index == current ? .white : .white.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.black.opacity(0.35), in: .capsule)
        .accessibilityElement()
        .accessibilityLabel("Photo \(current + 1) of \(count)")
    }
}

// Shows the small copy straight away, then swaps in the full image without fading,
// so a photo never dims and brightens again as it loads.
private struct ZoomablePhoto: View {
    let photo: PagerPhoto
    let isCurrent: Bool
    @Binding var zoomed: Bool

    @State private var image: UIImage?
    @State private var isFull: Bool

    init(photo: PagerPhoto, isCurrent: Bool, zoomed: Binding<Bool>) {
        self.photo = photo
        self.isCurrent = isCurrent
        _zoomed = zoomed
        let full = ImageStore.shared.cached(photo.url)
        _image = State(initialValue: full ?? photo.thumbUrl.flatMap { ImageStore.shared.cached($0) })
        _isFull = State(initialValue: full != nil)
    }

    var body: some View {
        Group {
            if let image {
                ZoomingImage(image: image, isCurrent: isCurrent, zoomed: $zoomed)
            } else {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Photo")
        .accessibilityAddTraits(.isImage)
        .task(id: photo.url) {
            guard !isFull else { return }
            if image == nil, let thumbUrl = photo.thumbUrl {
                image = await ImageStore.shared.image(for: thumbUrl)
            }
            if let full = await ImageStore.shared.image(for: photo.url) {
                image = full
                isFull = true
            }
        }
    }
}

private struct ZoomingImage: UIViewRepresentable {
    let image: UIImage
    let isCurrent: Bool
    @Binding var zoomed: Bool

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.delegate = context.coordinator
        view.show(image)
        return view
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        context.coordinator.parent = self
        if view.imageView.image !== image {
            view.show(image)
        }
        // A photo swiped away from goes back to fitting the screen.
        if !isCurrent && view.zoomScale != view.minimumZoomScale {
            view.setZoomScale(view.minimumZoomScale, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomingImage

        init(parent: ZoomingImage) { self.parent = parent }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? ZoomScrollView)?.imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomScrollView)?.centerImage()
            guard parent.isCurrent else { return }
            let isZoomed = scrollView.zoomScale > scrollView.minimumZoomScale + 0.01
            guard parent.zoomed != isZoomed else { return }
            // Zoom can change during a layout pass, so the pager hears about it just after.
            let zoomed = parent.$zoomed
            Task { @MainActor in zoomed.wrappedValue = isZoomed }
        }
    }
}

final class ZoomScrollView: UIScrollView {
    let imageView = UIImageView()

    private var fittedFor: CGSize = .zero
    private let doubleZoom: CGFloat = 2.5

    override init(frame: CGRect) {
        super.init(frame: frame)
        minimumZoomScale = 1
        maximumZoomScale = 5
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        backgroundColor = .clear
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ image: UIImage) {
        let sameShape = imageView.image.map { abs($0.size.width / $0.size.height - image.size.width / image.size.height) < 0.01 } ?? false
        imageView.image = image
        // The small copy and the full image have the same shape, so a swap keeps the zoom and position.
        if !sameShape {
            fittedFor = .zero
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != fittedFor, let image = imageView.image, image.size.width > 0, image.size.height > 0 else { return }
        fittedFor = bounds.size
        setZoomScale(1, animated: false)
        let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
        let fitted = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerImage()
    }

    // Keeps a photo smaller than the screen in the middle instead of the top-left corner.
    func centerImage() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
    }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / doubleZoom, height: bounds.height / doubleZoom)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
