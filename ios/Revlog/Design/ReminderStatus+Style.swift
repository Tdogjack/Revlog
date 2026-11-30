import SwiftUI

extension ReminderStatus {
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

extension ModStatus {
    var color: Color {
        switch self {
        case .installed: .green
        case .planned: .blue
        case .removed: .secondary
        }
    }

    var label: String {
        switch self {
        case .installed: "Installed"
        case .planned: "Planned"
        case .removed: "Removed"
        }
    }
}

struct Pill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: .capsule)
    }
}

struct StatusBadge: View {
    let status: ReminderStatus

    var body: some View {
        Pill(text: status.label, color: status.color)
    }
}
