import Foundation

// What the app leaves in the App Group for the home screen widgets: just
// enough of the garage to draw them. The widgets never see the sign-in token.
// No snapshot at all means nobody is signed in.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    nonisolated struct Car: Codable, Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let mileage: Int
        let reminder: Reminder?
        // A file in photoDirectory, named after the stored photo so a new photo gets a new name.
        let photo: String?

        /// Nil until the app has saved the file.
        var photoFile: URL? {
            guard let photo, let file = WidgetSnapshot.photoDirectory?.appending(path: photo),
                  FileManager.default.fileExists(atPath: file.path())
            else { return nil }
            return file
        }
    }

    nonisolated struct Reminder: Codable, Equatable, Sendable {
        let task: String
        let status: ReminderStatus
        let due: String
    }

    // In garage order, favorites first.
    let cars: [Car]

    /// One car per row, the most urgent reminder first, ties kept in garage order.
    var reminders: [(car: Car, reminder: Reminder)] {
        cars.enumerated()
            .compactMap { index, car in car.reminder.map { (index, car, $0) } }
            .sorted { ($0.2.status.rank, $0.0) < ($1.2.status.rank, $1.0) }
            .map { ($0.1, $0.2) }
    }

    static let appGroup = "group.me.revlog.app"

    // Small copies of the car photos, since a widget can't download them itself.
    static var photoDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appending(path: "WidgetPhotos", directoryHint: .isDirectory)
    }
    private static let key = "widgetSnapshot"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Returns false when the snapshot already held this, so nothing needs redrawing.
    @discardableResult
    func save() -> Bool {
        guard self != Self.load(), let data = try? JSONEncoder().encode(self) else { return false }
        Self.defaults?.set(data, forKey: Self.key)
        return true
    }

    static func clear() {
        defaults?.removeObject(forKey: key)
        if let photoDirectory { try? FileManager.default.removeItem(at: photoDirectory) }
    }
}

// Widget deep links: revlog://car/<id> opens that car.
nonisolated enum WidgetLink {
    static func car(_ id: String) -> URL {
        URL(string: "revlog://car/\(id)")!
    }
}

private nonisolated extension ReminderStatus {
    var rank: Int {
        switch self {
        case .overdue: 0
        case .dueSoon: 1
        case .ok: 2
        case .unknown: 3
        }
    }
}
