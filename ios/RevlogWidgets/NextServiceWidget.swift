import SwiftUI
import WidgetKit

// The most urgent service across the garage. Small shows one, medium up to
// three, one per car. Tapping opens that car.
struct NextServiceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextService", provider: GarageProvider()) { entry in
            NextServiceView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Next Service")
        .description("What's due next across your garage.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NextServiceView: View {
    let snapshot: WidgetSnapshot?
    @Environment(\.widgetFamily) private var family

    private var items: [(car: WidgetSnapshot.Car, reminder: WidgetSnapshot.Reminder)] {
        snapshot?.reminders ?? []
    }

    var body: some View {
        content.revlogWidgetStyle(photo: family == .systemSmall ? items.first?.car.photoFile : nil)
    }

    @ViewBuilder
    private var content: some View {
        if let first = items.first {
            if family == .systemSmall {
                small(first)
            } else {
                medium(Array(items.prefix(3)))
            }
        } else if snapshot == nil {
            WidgetMessage(heading: "Next service", title: "Sign in to Revlog", detail: "Open the app to see what's due.")
        } else {
            WidgetMessage(heading: "Next service", title: "No reminders yet", detail: "Add one from a car's page.")
        }
    }

    private func small(_ item: (car: WidgetSnapshot.Car, reminder: WidgetSnapshot.Reminder)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeading(text: item.reminder.status.label, color: item.reminder.status.color)
            Text(item.reminder.task)
                .font(.headline)
                .lineLimit(2)
            Spacer(minLength: 0)
            // The heading already carries the status color; white reads better over a photo.
            Text(item.reminder.due)
                .font(.footnote.weight(.semibold))
                .lineLimit(2)
            Text(item.car.name)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(WidgetLink.car(item.car.id))
        .accessibilityElement(children: .combine)
    }

    private func medium(_ items: [(car: WidgetSnapshot.Car, reminder: WidgetSnapshot.Reminder)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: "Next service")
            ForEach(items, id: \.car.id) { item in
                Link(destination: WidgetLink.car(item.car.id)) {
                    HStack(spacing: 10) {
                        CarThumbnail(file: item.car.photoFile)
                            .overlay(alignment: .topTrailing) {
                                Circle()
                                    .fill(item.reminder.status.color)
                                    .stroke(.black, lineWidth: 1.5)
                                    .frame(width: 10, height: 10)
                                    .offset(x: 3, y: -3)
                            }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.reminder.task)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(item.car.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(item.reminder.due)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(item.reminder.status.color)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(items.first.map { WidgetLink.car($0.car.id) })
    }
}

#Preview(as: .systemMedium) {
    NextServiceWidget()
} timeline: {
    GarageEntry(date: .now, snapshot: .sample)
    GarageEntry(date: .now, snapshot: WidgetSnapshot(cars: []))
}
