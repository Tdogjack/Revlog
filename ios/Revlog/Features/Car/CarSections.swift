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
                if reminder.status != .unknown, reminder.used != nil {
                    SegmentGauge(reminder: reminder)
                        .frame(maxWidth: 160)
                        .padding(.vertical, 4)
                }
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

// The car's build like the website's Build tab: how far the plan has come,
// then a list per status. Drag a mod onto another list to change its status;
// its menu and swipe actions do the same without dragging.
struct BuildSection: View {
    let mods: [CarMod]
    var onShare: (CarMod) -> Void = { _ in }
    var onMove: (CarMod, ModStatus) -> Void = { _, _ in }
    let onEdit: (CarMod) -> Void

    private var installed: [CarMod] { mods.filter { $0.status == .installed } }
    private var planned: [CarMod] { mods.filter { $0.status == .planned } }
    private var removed: [CarMod] { mods.filter { $0.status == .removed } }

    var body: some View {
        if mods.isEmpty {
            Section("Build") {
                EmptyRow(
                    title: "No mods yet",
                    message: "Add parts you've installed, or plan your next build."
                )
            }
        } else {
            if !installed.isEmpty || !planned.isEmpty {
                BuildProgress(installed: installed, planned: planned)
            }
            group(.installed, mods: installed, empty: "Nothing installed yet.")
            group(.planned, mods: planned, empty: "No plans yet. Add the next part you want.")
            if !removed.isEmpty {
                group(.removed, mods: removed, empty: "")
            }
        }
    }

    private func group(_ status: ModStatus, mods list: [CarMod], empty: String) -> some View {
        ModGroup(
            status: status,
            mods: list,
            empty: empty,
            accept: { ids in move(ids, to: status) },
            row: row
        )
    }

    private func row(_ mod: CarMod) -> some View {
        Button { onEdit(mod) } label: {
            ModRow(mod: mod)
        }
        .foregroundStyle(.primary)
        .draggable(ModDrag.payload(for: mod)) {
            ModRow(mod: mod)
                .padding()
                .frame(width: 300)
                .background(Color.panel, in: .rect(cornerRadius: 12))
        }
        .swipeActions(edge: .leading) {
            if let next = mod.status.quickMove {
                Button(next.moveLabel, systemImage: next.moveSymbol) { onMove(mod, next) }
                    .tint(next.color)
            }
        }
        .contextMenu {
            Button("Edit mod", systemImage: "pencil") { onEdit(mod) }
            Section("Move to") {
                ForEach([ModStatus.installed, .planned, .removed].filter { $0 != mod.status }, id: \.self) { status in
                    Button(status.label, systemImage: status.moveSymbol) { onMove(mod, status) }
                }
            }
            if mod.status == .installed {
                Button("Share to community", systemImage: "square.and.arrow.up") { onShare(mod) }
            }
        }
    }

    private func move(_ payloads: [String], to status: ModStatus) {
        for id in payloads.compactMap(ModDrag.modId) {
            guard let mod = mods.first(where: { $0.id == id }), mod.status != status else { continue }
            onMove(mod, status)
        }
    }
}

// What a dragged mod carries: its id, marked so text dropped from elsewhere
// isn't taken for a mod.
private enum ModDrag {
    static let prefix = "revlog-mod:"

    static func payload(for mod: CarMod) -> String { prefix + mod.id }

    static func modId(_ payload: String) -> String? {
        payload.hasPrefix(prefix) ? String(payload.dropFirst(prefix.count)) : nil
    }
}

// One status list. A mod dropped between its rows, or on its empty row, moves here.
private struct ModGroup<Row: View>: View {
    let status: ModStatus
    let mods: [CarMod]
    let empty: String
    let accept: ([String]) -> Void
    @ViewBuilder let row: (CarMod) -> Row
    @State private var targeted = false

    var body: some View {
        Section {
            if mods.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(empty)
                    Text("Or drag a mod here from the other list.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .contentShape(.rect)
                .dropDestination(for: String.self) { items, _ in
                    accept(items)
                    return items.contains { ModDrag.modId($0) != nil }
                } isTargeted: { targeted = $0 }
                .listRowBackground(
                    targeted ? AnyView(Color.accentColor.opacity(0.15)) : AnyView(Color.panel)
                )
            } else {
                ForEach(mods) { mod in row(mod) }
                    .dropDestination(for: String.self) { items, _ in accept(items) }
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text(status.label)
                Text("\(mods.count)").foregroundStyle(.tertiary)
                Spacer()
                let cost = Format.sum(mods.map(\.cost))
                if cost > 0 {
                    Text(Format.dollars(cost)).monospacedDigit()
                }
            }
        }
    }
}

// How far the plan has come: mods in versus planned, and money in versus the
// whole plan's cost, like the website.
private struct BuildProgress: View {
    let installed: [CarMod]
    let planned: [CarMod]

    private var count: Int { installed.count + planned.count }
    private var spent: Decimal { Format.sum(installed.map(\.cost)) }
    private var total: Decimal { spent + Format.sum(planned.map(\.cost)) }

    var body: some View {
        Section {
            meter(
                title: "Build plan",
                value: "\(installed.count)",
                of: "of \(count) in",
                used: Double(installed.count) / Double(count),
                label: "\(installed.count) of \(count) mods installed"
            )
            if total > 0 {
                meter(
                    title: "Invested",
                    value: Format.dollars(spent),
                    of: "of \(Format.dollars(total))",
                    used: NSDecimalNumber(decimal: spent / total).doubleValue,
                    label: "\(Format.dollars(spent)) of \(Format.dollars(total)) spent"
                )
            }
        }
    }

    private func meter(title: String, value: String, of total: String, used: Double, label: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(value).font(.title2.bold().monospacedDigit())
                Text(total).font(.subheadline).foregroundStyle(.secondary)
            }
            SegmentGauge(used: used, height: 10)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(label)")
    }
}

private extension ModStatus {
    // Where a swipe sends a mod: planned ones get installed, installed ones go back to planned.
    var quickMove: ModStatus? {
        switch self {
        case .planned: .installed
        case .installed: .planned
        case .removed: .planned
        }
    }

    var moveLabel: String {
        switch self {
        case .installed: "Installed"
        case .planned: "Plan"
        case .removed: "Removed"
        }
    }

    var moveSymbol: String {
        switch self {
        case .installed: "checkmark.circle"
        case .planned: "list.bullet.clipboard"
        case .removed: "minus.circle"
        }
    }
}

private struct ModRow: View {
    let mod: CarMod

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(mod.brand.map { "\($0) \(mod.part)" } ?? mod.part)
                    .strikethrough(mod.status == .removed)
                    .foregroundStyle(mod.status == .removed ? .secondary : .primary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let cost = mod.cost {
                Text(Format.money(cost))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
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
    var reminders: [CarReminder] = []
    var photos: [CarPhoto] = []
    var carId = ""
    let onEdit: (CarRecord) -> Void

    // A reminder counts from the newest record of its type, so that record
    // carries its countdown, like the website. Reminders come most urgent
    // first, so the first to claim a record wins.
    private var countdowns: [String: CarReminder] {
        var claimed: [String: CarReminder] = [:]
        for reminder in reminders where reminder.status != .unknown && reminder.used != nil {
            guard let category = reminder.serviceCategory,
                  let latest = records
                    .filter({ $0.category == category })
                    .max(by: { $0.servicedOn < $1.servicedOn }),
                  claimed[latest.id] == nil
            else { continue }
            claimed[latest.id] = reminder
        }
        return claimed
    }

    var body: some View {
        Section {
            if records.isEmpty {
                EmptyRow(
                    title: "No services logged",
                    message: "Log one and its reminder counts from that date and mileage."
                )
            } else {
                let countdowns = countdowns
                ForEach(records) { record in
                    RecordRow(
                        record: record,
                        countdown: countdowns[record.id],
                        photos: photos.filter { $0.recordId == record.id },
                        carId: carId
                    ) {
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
    // The reminder this record restarted, with how far along it is now.
    let countdown: CarReminder?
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
                if let countdown {
                    CountdownBar(reminder: countdown)
                        .padding(.top, 6)
                }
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

// How much of a reminder's interval has gone by since the record that
// restarted it, under the record like the website's countdown.
private struct CountdownBar: View {
    let reminder: CarReminder

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SegmentGauge(reminder: reminder)
                .frame(maxWidth: 160)
            Text("\(reminder.task): \(reminder.due.prefix(1).lowercased() + reminder.due.dropFirst())")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
