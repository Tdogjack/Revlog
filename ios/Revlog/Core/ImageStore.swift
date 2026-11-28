import CryptoKit
import UIKit

// Photos come through signed links that change on every API response, so a
// plain URL cache never hits. The link's path names the stored file and stays
// the same, so images are cached by path: in memory, and on disk across launches.
actor ImageStore {
    static let shared = ImageStore()

    private static let maxAge: TimeInterval = 30 * 24 * 60 * 60

    private nonisolated let memory = MemoryCache()
    private let directory = URL.cachesDirectory.appending(path: "images", directoryHint: .isDirectory)
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    nonisolated static func key(for url: URL) -> String {
        (url.host() ?? "") + url.path()
    }

    /// For showing an image on the first frame, with no loading flash.
    nonisolated func cached(_ url: URL) -> UIImage? {
        memory.object(forKey: Self.key(for: url) as NSString)
    }

    func image(for url: URL) async -> UIImage? {
        let key = Self.key(for: url)
        if let hit = memory.object(forKey: key as NSString) { return hit }
        // Two views asking for the same photo share one download.
        if let pending = inFlight[key] { return await pending.value }

        let file = fileURL(for: key)
        let task = Task { await Self.fetch(url, cachedAt: file) }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image {
            memory.setObject(image, forKey: key as NSString, cost: image.memoryCost)
        }
        return image
    }

    /// Run on sign out, so the next person on this phone can't see these photos.
    func removeAll() {
        memory.removeAllObjects()
        for task in inFlight.values { task.cancel() }
        inFlight = [:]
        try? FileManager.default.removeItem(at: directory)
    }

    /// Drops files that haven't been downloaded again in a month.
    func pruneOld() {
        let cutoff = Date.now.addingTimeInterval(-Self.maxAge)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        for file in files {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
            if let modified, modified < cutoff {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func fileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: name)
    }

    @concurrent
    private nonisolated static func fetch(_ url: URL, cachedAt file: URL) async -> UIImage? {
        if let data = try? Data(contentsOf: file), let image = await decode(data) {
            return image
        }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = await decode(data)
        else { return nil }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: file, options: .atomic)
        return image
    }

    // Decodes off the main thread, so scrolling doesn't stall on big photos.
    @concurrent
    private nonisolated static func decode(_ data: Data) async -> UIImage? {
        await UIImage(data: data)?.byPreparingForDisplay()
    }
}

// NSCache is documented as safe to use from any thread, but isn't marked Sendable.
private nonisolated final class MemoryCache: @unchecked Sendable {
    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 100 * 1024 * 1024
        return cache
    }()

    func object(forKey key: NSString) -> UIImage? {
        cache.object(forKey: key)
    }

    func setObject(_ image: UIImage, forKey key: NSString, cost: Int) {
        cache.setObject(image, forKey: key, cost: cost)
    }

    func removeAllObjects() {
        cache.removeAllObjects()
    }
}

private extension UIImage {
    nonisolated var memoryCost: Int {
        guard let cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
