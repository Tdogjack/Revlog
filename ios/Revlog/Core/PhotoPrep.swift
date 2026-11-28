import PhotosUI
import SwiftUI
import UIKit

// Turns a picked photo into one the server takes: JPEG, at most 1600 px on the
// long edge and under 1 MB (src/lib/photos.ts).
enum PhotoPrep {
    private nonisolated static let maxEdge: CGFloat = 1600
    private nonisolated static let maxBytes = 1024 * 1024
    private nonisolated static let qualities: [CGFloat] = [0.8, 0.65, 0.5, 0.35]

    nonisolated struct TooLarge: LocalizedError {
        var errorDescription: String? { "That photo is too large. Try a smaller one." }
    }

    nonisolated struct Unreadable: LocalizedError {
        var errorDescription: String? { "That photo couldn't be read. Try another one." }
    }

    static func load(_ item: PhotosPickerItem) async throws -> UploadPhoto {
        guard let data = try await item.loadTransferable(type: Data.self) else { throw Unreadable() }
        return try await prepare(data)
    }

    @concurrent
    static func prepare(_ data: Data) async throws -> UploadPhoto {
        guard let image = UIImage(data: data) else { throw Unreadable() }
        return try prepare(image)
    }

    nonisolated static func prepare(_ image: UIImage) throws -> UploadPhoto {
        let scaled = resized(image)
        for quality in qualities {
            if let jpeg = scaled.jpegData(compressionQuality: quality), jpeg.count <= maxBytes {
                return UploadPhoto(data: jpeg, mimeType: "image/jpeg", fileName: "photo.jpg")
            }
        }
        throw TooLarge()
    }

    private nonisolated static func resized(_ image: UIImage) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxEdge else { return image }
        let scale = maxEdge / longest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
