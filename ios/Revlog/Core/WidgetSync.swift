import CryptoKit
import UIKit
import WidgetKit

// Keeps the home screen widgets in step with the garage.
enum WidgetSync {
    // Big enough for a medium widget on the largest iPhone, small enough for WidgetKit's memory limit.
    private static let photoSize: CGFloat = 600
    private static var savingPhotos: Task<Void, Never>?

    static func update(_ cars: [GarageCar]) {
        // The server already puts favorites first; sorting again keeps that true for the widgets.
        let ordered = cars.filter(\.favorite) + cars.filter { !$0.favorite }
        let photos = ordered.compactMap { car in (car.photoThumbUrl ?? car.photoUrl).map { (car.id, $0) } }
        let names = Dictionary(uniqueKeysWithValues: photos.map { ($0.0, photoName(for: $0.1)) })
        let snapshot = WidgetSnapshot(cars: ordered.map { car in
            WidgetSnapshot.Car(
                id: car.id,
                name: car.nickname ?? car.name,
                mileage: car.currentMileage,
                reminder: car.nextReminder.map { .init(task: $0.task, status: $0.status, due: $0.due) },
                photo: names[car.id]
            )
        })
        if snapshot.save() { WidgetCenter.shared.reloadAllTimelines() }

        savingPhotos?.cancel()
        savingPhotos = Task {
            if await savePhotos(photos.map { ($0.1, names[$0.0]!) }) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    // After signing out, so the widgets don't keep showing the last person's cars.
    static func clear() {
        savingPhotos?.cancel()
        WidgetSnapshot.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // Photo links are signed and change on every response; the path doesn't.
    private static func photoName(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(ImageStore.key(for: url).utf8))
        return digest.map { String(format: "%02x", $0) }.joined() + ".jpg"
    }

    /// Saves the photos the widgets don't have yet and drops the ones no car uses.
    /// Returns true when anything changed.
    private static func savePhotos(_ photos: [(url: URL, name: String)]) async -> Bool {
        guard let directory = WidgetSnapshot.photoDirectory else { return false }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var changed = false
        for photo in photos {
            let file = directory.appending(path: photo.name)
            guard !FileManager.default.fileExists(atPath: file.path()),
                  let image = await ImageStore.shared.image(for: photo.url),
                  !Task.isCancelled,
                  let data = await jpeg(image, fitting: photoSize)
            else { continue }
            try? data.write(to: file, options: .atomic)
            changed = true
        }
        guard !Task.isCancelled else { return changed }
        let keep = Set(photos.map(\.name))
        for file in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        where !keep.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
            changed = true
        }
        return changed
    }

    @concurrent
    private nonisolated static func jpeg(_ image: UIImage, fitting side: CGFloat) async -> Data? {
        let scale = min(1, side / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: 0.8)
    }
}
