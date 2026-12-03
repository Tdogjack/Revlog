import SwiftUI

// The car screen's tabs, like the website's car pages.
enum CarTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case build = "Build"
    case service = "Service"
    case reminders = "Reminders"
    case photos = "Photos"

    var id: Self { self }
}

// A section header with a link to the tab that has the rest.
struct SectionLink: View {
    let title: String
    let link: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Button(action: action) {
                HStack(spacing: 2) {
                    Text(link)
                    Image(systemName: "chevron.right").imageScale(.small)
                }
                .font(.subheadline)
            }
            .textCase(nil)
        }
    }
}

// What the car has cost so far.
struct CostStatsSection: View {
    let car: CarDetail
    let onOpen: (CarTab) -> Void

    private var installed: [CarMod] { car.mods.filter { $0.status == .installed } }

    var body: some View {
        Section {
            HStack(spacing: 0) {
                stat(
                    label: "Spent on service",
                    value: Format.dollars(Format.sum(car.records.map(\.cost))),
                    note: car.records.count == 1 ? "1 record" : "\(car.records.count) records",
                    tab: .service
                )
                Divider()
                stat(
                    label: "Invested in the build",
                    value: Format.dollars(Format.sum(installed.map(\.cost))),
                    note: installed.count == 1 ? "1 mod installed" : "\(installed.count) mods installed",
                    tab: .build
                )
            }
            .padding(.vertical, 4)
        }
    }

    private func stat(label: String, value: String, note: String, tab: CarTab) -> some View {
        Button { onOpen(tab) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.subheadline).foregroundStyle(.secondary)
                Text(value).font(.title2.bold().monospacedDigit()).foregroundStyle(.primary)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label), \(value), \(note)")
    }
}

// The next few reminders, most urgent first.
struct UpNextSection: View {
    let reminders: [CarReminder]
    let onEdit: (CarReminder) -> Void
    let onAdd: () -> Void
    let onSeeAll: () -> Void

    var body: some View {
        Section {
            if reminders.isEmpty {
                Button(action: onAdd) {
                    EmptyRow(title: "No reminders yet", message: "Add one for oil changes, rotations, or anything on a schedule.")
                }
                .foregroundStyle(.primary)
            }
            ForEach(reminders.prefix(4)) { reminder in
                Button { onEdit(reminder) } label: { ReminderRow(reminder: reminder) }
                    .foregroundStyle(.primary)
            }
        } header: {
            SectionLink(title: "Up next", link: "All reminders", action: onSeeAll)
        }
    }
}

// Services and installed mods together, newest first.
struct RecentActivitySection: View {
    let car: CarDetail
    let onRecord: (CarRecord) -> Void
    let onMod: (CarMod) -> Void
    let onSeeAll: () -> Void

    private enum Item: Identifiable {
        case record(CarRecord)
        case mod(CarMod)

        var id: String {
            switch self {
            case .record(let r): "s-\(r.id)"
            case .mod(let m): "m-\(m.id)"
            }
        }

        var date: String {
            switch self {
            case .record(let r): r.servicedOn
            case .mod(let m): m.installedOn ?? ""
            }
        }
    }

    private var items: [Item] {
        let records = car.records.map(Item.record)
        // A planned mod can carry a date before it's on the car; it isn't activity yet.
        let mods = car.mods.filter { $0.status != .planned && $0.installedOn != nil }.map(Item.mod)
        return (records + mods).sorted { $0.date > $1.date }.prefix(5).map { $0 }
    }

    var body: some View {
        Section {
            if items.isEmpty {
                EmptyRow(title: "Nothing logged yet", message: "Log a service or add a mod from the + menu.")
            }
            ForEach(items) { item in
                switch item {
                case .record(let record):
                    row(title: record.title, detail: record.categoryLabel, date: record.servicedOn, symbol: "wrench.and.screwdriver") {
                        onRecord(record)
                    }
                case .mod(let mod):
                    row(
                        title: mod.brand.map { "\($0) \(mod.part)" } ?? mod.part,
                        detail: "Mod, \(mod.categoryLabel)",
                        date: mod.installedOn ?? "",
                        symbol: "bolt"
                    ) {
                        onMod(mod)
                    }
                }
            }
        } header: {
            SectionLink(title: "Recent activity", link: "Service history", action: onSeeAll)
        }
    }

    private func row(title: String, detail: String, date: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .foregroundStyle(.tint)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if detail != title {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(Format.day(date)).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.primary)
    }
}
