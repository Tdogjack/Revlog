import SwiftUI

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
