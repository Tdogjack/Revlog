import SwiftUI
import WidgetKit

@main
struct RevlogWidgets: WidgetBundle {
    var body: some Widget {
        MileageWidget()
        NextServiceWidget()
    }
}

nonisolated struct GarageEntry: TimelineEntry {
    let date: Date
    // Nil when nobody is signed in to the app.
    let snapshot: WidgetSnapshot?
}

// Both widgets draw from the snapshot the app writes. The app asks for a
// redraw whenever the garage changes, so there's nothing to poll for.
nonisolated struct GarageProvider: TimelineProvider {
    func placeholder(in context: Context) -> GarageEntry {
        GarageEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (GarageEntry) -> Void) {
        completion(GarageEntry(date: .now, snapshot: context.isPreview ? WidgetSnapshot.load() ?? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GarageEntry>) -> Void) {
        completion(Timeline(entries: [GarageEntry(date: .now, snapshot: WidgetSnapshot.load())], policy: .never))
    }
}

nonisolated extension WidgetSnapshot {
    // For the widget gallery and while the real data loads.
    static let sample = WidgetSnapshot(cars: [
        Car(id: "sample-1", name: "Weekend Miata", mileage: 84_210,
            reminder: Reminder(task: "Oil change", status: .dueSoon, due: "In 300 mi")),
        Car(id: "sample-2", name: "Daily Civic", mileage: 112_904,
            reminder: Reminder(task: "Tire rotation", status: .overdue, due: "500 mi overdue")),
        Car(id: "sample-3", name: "Tacoma", mileage: 41_377,
            reminder: Reminder(task: "Brake fluid", status: .ok, due: "In 8 months")),
    ])
}

extension View {
    // Asphalt and amber, like the app icon and the old Expo widgets, in light mode too.
    func revlogWidgetStyle() -> some View {
        environment(\.colorScheme, .dark)
            .containerBackground(Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255), for: .widget)
    }
}

// The title line at the top of each widget.
struct WidgetHeading: View {
    let text: String
    var color = Color("AccentColor")

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

// Shown before sign-in, with no cars, or with nothing due.
struct WidgetMessage: View {
    let heading: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeading(text: heading)
            Spacer(minLength: 0)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
