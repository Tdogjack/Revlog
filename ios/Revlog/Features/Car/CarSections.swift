import SwiftUI

struct EmptyRow: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct RemindersSection: View {
    let reminders: [CarReminder]
    let onLog: (CarReminder) -> Void
    let onEdit: (CarReminder) -> Void
    let onAdd: () -> Void
    var onNeverDone: (CarReminder) -> Void = { _ in }

    var body: some View {
        Section("Reminders") {
            if reminders.isEmpty {
                EmptyRow(
                    title: "No reminders yet",
                    message: "Add one to know when the next service is due."
                )
            } else {
                ForEach(reminders) { reminder in
                    VStack(alignment: .leading, spacing: 10) {
                        ReminderRow(reminder: reminder) {
                            if reminder.status != .unknown {
                                Button("Done") { onLog(reminder) }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .buttonBorderShape(.capsule)
                                    .fixedSize()
                                    .accessibilityLabel("Done, log \(reminder.task)")
                            }
                        }
                        .contentShape(.rect)
                        .onTapGesture { onEdit(reminder) }
                        .accessibilityAction(named: "Edit reminder") { onEdit(reminder) }
                        if reminder.status == .unknown {
                            neverLoggedActions(for: reminder)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Done", systemImage: "checkmark") { onLog(reminder) }
                            .tint(.green)
                    }
                    .contextMenu {
                        Button("Done", systemImage: "checkmark.circle") { onLog(reminder) }
                        Button("Edit reminder", systemImage: "pencil") { onEdit(reminder) }
                    }
                }
            }
            Button("Add reminder", systemImage: "plus", action: onAdd)
        }
    }

    // One that's never been logged asks whether to log it or mark it never
    // done, like the website.
    private func neverLoggedActions(for reminder: CarReminder) -> some View {
        HStack(spacing: 8) {
            Button("Log service") { onLog(reminder) }
                .buttonStyle(.borderedProminent)
            Button("Never done") { onNeverDone(reminder) }
                .buttonStyle(.bordered)
        }
        .controlSize(.small)
        .buttonBorderShape(.capsule)
    }
}

struct ReminderRow<Accessory: View>: View {
    let reminder: CarReminder
    // Shown after the status badge, like the reminders tab's Done button.
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.task)
                Text(reminder.due)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let lastDone {
                    Text(lastDone)
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 8) {
                StatusBadge(status: reminder.status)
                accessory
            }
        }
    }

    private var lastDone: String? {
        guard let lastDoneOn = reminder.lastDoneOn else { return nil }
        let mileage = reminder.lastDoneMileage.map { " at \(Format.miles($0))" } ?? ""
        return "Last done \(Format.day(lastDoneOn))\(mileage)"
    }
}

extension ReminderRow where Accessory == EmptyView {
    init(reminder: CarReminder) {
        self.init(reminder: reminder) { EmptyView() }
    }
}

struct BuildSection: View {
    let mods: [CarMod]
    var onShare: (CarMod) -> Void = { _ in }
    let onEdit: (CarMod) -> Void

    private var installed: [CarMod] { mods.filter { $0.status == .installed } }
    private var planned: [CarMod] { mods.filter { $0.status == .planned } }

    var body: some View {
        Section("Build") {
            if mods.isEmpty {
                EmptyRow(
                    title: "No mods yet",
                    message: "Add parts you've installed, or plan your next build."
                )
            } else {
                HStack {
                    BuildStat(value: "\(installed.count)", label: "Installed")
                    BuildStat(value: Format.dollars(Format.sum(installed.map(\.cost))), label: "Spent")
                    BuildStat(value: Format.dollars(Format.sum(planned.map(\.cost))), label: "Planned")
                }
                .padding(.vertical, 4)
                ForEach(mods) { mod in
                    Button { onEdit(mod) } label: {
                        ModRow(mod: mod)
                    }
                    .foregroundStyle(.primary)
                    .contextMenu {
                        Button("Edit mod", systemImage: "pencil") { onEdit(mod) }
                        Button("Share to community", systemImage: "square.and.arrow.up") { onShare(mod) }
                    }
                }
            }
        }
    }
}

private struct BuildStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct ModRow: View {
    let mod: CarMod

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(mod.brand.map { "\($0) \(mod.part)" } ?? mod.part)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Pill(text: mod.status.label, color: mod.status.color)
                if let cost = mod.cost {
                    Text(Format.money(cost))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var detail: String {
        [mod.categoryLabel, mod.installedOn.map(Format.day)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

struct ServiceLogSection: View {
    let records: [CarRecord]
    var photos: [CarPhoto] = []
    var carId = ""
    let onEdit: (CarRecord) -> Void

    var body: some View {
        Section {
            if records.isEmpty {
                EmptyRow(
                    title: "No services logged",
                    message: "Log one and its reminder counts from that date and mileage."
                )
            } else {
                ForEach(records) { record in
                    RecordRow(record: record, photos: photos.filter { $0.recordId == record.id }, carId: carId) {
                        onEdit(record)
                    }
                        .swipeActions {
                            Button("Edit", systemImage: "pencil") { onEdit(record) }
                        }
                        .contextMenu {
                            Button("Edit service", systemImage: "pencil") { onEdit(record) }
                        }
                }
            }
        } header: {
            Text("Service log")
        } footer: {
            if !records.isEmpty {
                Text(summary)
            }
        }
    }

    private var summary: String {
        let count = records.count == 1 ? "1 record" : "\(records.count) records"
        let spent = Format.sum(records.map(\.cost))
        return spent > 0 ? "\(count), \(Format.money("\(spent)")) spent" : count
    }
}

private struct RecordRow: View {
    let record: CarRecord
    let photos: [CarPhoto]
    let carId: String
    let onEdit: () -> Void

    private var hasDetails: Bool {
        record.shop != nil || record.notes != nil || !record.parts.isEmpty || !photos.isEmpty
    }

    var body: some View {
        if hasDetails {
            DisclosureGroup {
                details
            } label: {
                summary
            }
        } else {
            Button(action: onEdit) { summary }
                .foregroundStyle(.primary)
        }
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let cost = record.cost {
                Text(Format.money(cost)).monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var details: some View {
        if let shop = record.shop {
            LabeledContent("Shop", value: shop)
        }
        if let notes = record.notes {
            Text(notes)
                .font(.subheadline)
                .textSelection(.enabled)
        }
        ForEach(record.parts) { part in
            LabeledContent {
                if let price = part.price { Text(Format.money(price)).monospacedDigit() }
            } label: {
                if let url = part.url {
                    Link(partName(part), destination: url)
                } else {
                    Text(partName(part))
                }
            }
        }
        if !photos.isEmpty {
            PhotoGrid(photos: photos, carId: carId)
        }
        Button("Edit service", systemImage: "pencil", action: onEdit)
    }

    private var subtitle: String {
        [Format.day(record.servicedOn), record.mileage.map(Format.miles)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private func partName(_ part: CarPart) -> String {
        part.quantity > 1 ? "\(part.quantity)× \(part.name)" : part.name
    }
}
