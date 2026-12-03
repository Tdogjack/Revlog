import Foundation

// What /api/v1 sends back. Keep in step with src/lib/api-types.ts.

nonisolated struct Tokens: Codable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Double?

    var expiringSoon: Bool {
        guard let expiresAt else { return false }
        return expiresAt - 60 < Date().timeIntervalSince1970
    }
}

nonisolated struct Me: Codable, Sendable {
    let id: String
    let email: String?
    let username: String?
    // Null without a profile picture, and from older servers.
    var avatarUrl: URL?
    let emailVerified: Bool
    var aiConsent: Bool
    let moderator: Bool
}

nonisolated struct GarageCar: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let nickname: String?
    let currentMileage: Int
    let favorite: Bool
    let photoUrl: URL?
    let photoThumbUrl: URL?
    let urgency: Urgency?
    let nextReminder: NextReminder?

    nonisolated struct Urgency: Codable, Sendable {
        let status: ReminderStatus
        let count: Int
    }

    nonisolated struct NextReminder: Codable, Sendable {
        let task: String
        let status: ReminderStatus
        let due: String
    }
}

nonisolated struct CarDetail: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let year: Int
    let make: String
    let model: String
    let trim: String?
    let nickname: String?
    let vin: String?
    let builtOn: String?
    let currentMileage: Int
    let favorite: Bool
    let photoUrl: URL?
    let reminders: [CarReminder]
    let records: [CarRecord]
    let mods: [CarMod]
    let buildPostId: String?
    let timeline: CarTimeline?
    let photos: [CarPhoto]
    let photoLimit: Int
    let canUpload: Bool
    // Usual intervals by service type, to fill in a new reminder.
    let reminderIntervals: [String: ReminderInterval]?
}

nonisolated struct ReminderInterval: Codable, Sendable {
    let intervalMiles: Int?
    let intervalMonths: Int?
}

nonisolated struct CarReminder: Codable, Identifiable, Sendable {
    let id: String
    let task: String
    let serviceCategory: String?
    let intervalMiles: Int?
    let intervalMonths: Int?
    let status: ReminderStatus
    let due: String
    // Share of the interval gone by, past 1 when overdue. Nil with nothing to
    // count from, and from older servers.
    let used: Double?
    let lastDoneOn: String?
    let lastDoneMileage: Int?
}

nonisolated struct CarRecord: Codable, Identifiable, Sendable {
    let id: String
    let category: String
    let categoryLabel: String
    let title: String
    let servicedOn: String
    let mileage: Int?
    let cost: String?
    let shop: String?
    let notes: String?
    let partCount: Int
    let parts: [CarPart]
}

nonisolated struct CarPart: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let url: URL?
    let quantity: Int
    let price: String?
    let trackPrice: Bool
    let firstPrice: Double?
    let lowestPrice: Double?
    let lastCheckedAt: String?
    let priceError: String?
}

nonisolated enum ModStatus: String, Codable, Sendable {
    case planned
    case installed
    case removed
}

nonisolated struct CarMod: Codable, Identifiable, Sendable {
    let id: String
    let part: String
    let brand: String?
    let category: String?
    let categoryLabel: String
    let status: ModStatus
    let cost: String?
    let installedOn: String?
    let installedMileage: Int?
    let notes: String?
    let parts: [CarPart]

    func with(status: ModStatus) -> CarMod {
        CarMod(
            id: id, part: part, brand: brand, category: category, categoryLabel: categoryLabel,
            status: status, cost: cost, installedOn: installedOn, installedMileage: installedMileage,
            notes: notes, parts: parts
        )
    }
}

nonisolated struct CarPhoto: Codable, Identifiable, Sendable {
    let id: String
    let url: URL
    let thumbUrl: URL?
    let recordId: String?
    let modId: String?
}

nonisolated struct CarTimeline: Codable, Sendable {
    let line: [TimelinePoint]
    let events: [TimelineEntry]
    let start: Double
    let end: Double
    let projection: [TimelinePoint]?
}

// t is milliseconds since 1970, as JavaScript sends it.
nonisolated struct TimelinePoint: Codable, Sendable {
    let t: Double
    let miles: Double

    var date: Date { Date(timeIntervalSince1970: t / 1000) }
}

nonisolated struct TimelineEntry: Codable, Identifiable, Sendable {
    let key: String
    let kind: String
    let label: String
    let t: Double
    let miles: Double
    let estimated: Bool
    let overdue: Bool?
    // A website path to what the entry is about, like "/car/<id>/service/<recordId>".
    let href: String?

    var id: String { key }

    // What the entry opens: ("service" | "mods" | "reminders", item id).
    var target: (kind: String, id: String)? {
        guard let parts = href?.split(separator: "/"), parts.count >= 4 else { return nil }
        return (String(parts[parts.count - 2]), String(parts[parts.count - 1]))
    }
    var date: Date { Date(timeIntervalSince1970: t / 1000) }
}

nonisolated struct ServiceType: Codable, Hashable, Sendable {
    let value: String
    let label: String
}

// What a create call sends back.
nonisolated struct Created: Decodable, Sendable {
    let id: String
}

nonisolated struct ModOptions: Codable, Sendable {
    let categories: [Choice]
    let statuses: [StatusChoice]

    nonisolated struct Choice: Codable, Hashable, Sendable {
        let value: String
        let label: String
    }

    nonisolated struct StatusChoice: Codable, Hashable, Sendable {
        let value: ModStatus
        let label: String
    }
}

nonisolated struct Choice: Codable, Hashable, Sendable {
    let value: String
    let label: String
    let hint: String?
}

// What the add-car form picks from.
nonisolated struct CarCatalog: Codable, Sendable {
    let makes: [Make]
    let driving: [Choice]
    let roads: [Choice]
    let conditions: [Choice]
    let caution: [Choice]
    let defaults: DrivingAnswers

    nonisolated struct Make: Codable, Hashable, Sendable {
        let name: String
        let models: [String]
    }
}

nonisolated struct DrivingAnswers: Codable, Equatable, Sendable {
    var driving: String
    var roads: String
    var conditions: [String]
    var caution: String
}

// The reminders a new car would start with.
nonisolated struct PlanPreview: Codable, Sendable {
    let source: String
    let makeName: String?
    let adjustedFor: [String]
    let items: [Item]

    nonisolated struct Item: Codable, Hashable, Sendable {
        let service: String
        let task: String
        let interval: String
        let usual: String?
    }
}

nonisolated struct DecodedVin: Codable, Sendable {
    let year: String
    let make: String
    let model: String
    let trim: String
}

nonisolated struct EmailSettings: Codable, Sendable {
    var reminderEmails: Bool
    var reminderPercent: Int?
    var pushReminders: Bool
}

// What a test email or notification answers.
nonisolated struct Notice: Decodable, Sendable {
    let message: String
}

nonisolated struct Costs: Codable, Sendable {
    let total: Double
    let lastYear: Double
    let serviceTotal: Double
    let modsTotal: Double
    let months: [Month]
    let perCar: [CarCost]
    let topCategories: [Category]

    nonisolated struct Month: Codable, Identifiable, Sendable {
        let month: String
        let label: String
        let service: Double
        let mods: Double
        var id: String { month }
    }

    nonisolated struct CarCost: Codable, Identifiable, Sendable {
        let id: String
        let name: String
        let service: Double
        let mods: Double
    }

    nonisolated struct Category: Codable, Sendable {
        let label: String
        let amount: Double
    }
}

// What a scan reads from a photo, for the person to check before saving.
nonisolated struct ScannedPart: Codable, Sendable {
    let name: String
    let url: String
    let quantity: String
    let price: String
    let trackPrice: Bool
}

nonisolated struct ExtraService: Codable, Sendable {
    let category: String
    let title: String
    let cost: String
}

nonisolated struct ScannedReceipt: Codable, Sendable {
    let values: [String: String]
    let parts: [ScannedPart]
    let extras: [ExtraService]
}

nonisolated struct ScannedMod: Codable, Sendable {
    let values: [String: String]
    let parts: [ScannedPart]
}

nonisolated struct DraftRecord: Codable, Sendable {
    let category: String
    let title: String
    let servicedOn: String
    let mileage: String
    let cost: String
    let shop: String
    let notes: String
    let parts: [ScannedPart]
}

nonisolated struct ScannedHistory: Codable, Sendable {
    let entries: [DraftRecord]
    let unreadable: String?
}
