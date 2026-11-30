import SwiftUI

// Shared with the widgets, so a reminder looks the same on the home screen as in the app.
nonisolated enum ReminderStatus: String, Codable, Sendable {
    case ok
    case dueSoon = "due_soon"
    case overdue
    case unknown
}

nonisolated extension ReminderStatus {
    var color: Color {
        switch self {
        case .ok: .green
        case .dueSoon: .due
        case .overdue: .overdue
        case .unknown: .secondary
        }
    }

    var label: String {
        switch self {
        case .ok: "On track"
        case .dueSoon: "Due soon"
        case .overdue: "Overdue"
        case .unknown: "No history"
        }
    }
}
