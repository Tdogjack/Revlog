import SwiftUI
import WidgetKit

// The odometer of the car at the top of the garage. Medium lists up to three
// cars, each opening its own page.
struct MileageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Mileage", provider: GarageProvider()) { entry in
            MileageView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Mileage")
        .description("Your car's odometer at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct MileageView: View {
    let snapshot: WidgetSnapshot?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.revlogWidgetStyle(photo: family == .systemSmall ? snapshot?.cars.first?.photoFile : nil)
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot, let first = snapshot.cars.first {
            if family == .systemSmall {
                small(first)
            } else {
                medium(Array(snapshot.cars.prefix(3)))
            }
        } else if snapshot == nil {
            WidgetMessage(heading: "Mileage", title: "Sign in to Revlog", detail: "Open the app to see your mileage.")
        } else {
            WidgetMessage(heading: "Mileage", title: "Add a car first", detail: "Open Revlog to add one.")
        }
    }

    private func small(_ car: WidgetSnapshot.Car) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WidgetHeading(text: "Mileage")
            Text(car.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            Spacer(minLength: 0)
            Text(car.mileage.formatted())
                .font(.system(.title, design: .rounded).weight(.bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("miles")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(WidgetLink.car(car.id))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(car.name), \(car.mileage.formatted()) miles")
    }

    private func medium(_ cars: [WidgetSnapshot.Car]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeading(text: "Mileage")
            ForEach(cars) { car in
                Link(destination: WidgetLink.car(car.id)) {
                    HStack(spacing: 10) {
                        CarThumbnail(file: car.photoFile)
                        Text(car.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Text("\(car.mileage.formatted()) mi")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(cars.first.map { WidgetLink.car($0.id) })
    }
}

#Preview(as: .systemSmall) {
    MileageWidget()
} timeline: {
    GarageEntry(date: .now, snapshot: .sample)
    GarageEntry(date: .now, snapshot: nil)
}
