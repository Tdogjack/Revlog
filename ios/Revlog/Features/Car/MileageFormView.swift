import SwiftUI

private nonisolated struct MileageBody: Encodable {
    let currentMileage: String
    // The owner's local date, so the reading lands on the right day.
    let readOn: String
}

private nonisolated struct ReadingBody: Encodable {
    let mileage: String
    let readOn: String
}

// An odometer reading already on the graph, to correct or delete.
struct MileageReading: Hashable {
    let id: String
    let readOn: String
    let miles: Int

    init?(_ entry: TimelineEntry) {
        guard entry.kind == "reading", let target = entry.target, target.kind == "mileage" else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        id = target.id
        readOn = Format.isoDay(entry.date, calendar: utc)
        miles = Int(entry.miles)
    }
}

struct MileageFormView: View {
    let carId: String
    let currentMileage: Int
    let reading: MileageReading?
    let onSaved: () -> Void

    @State private var miles: String
    @State private var readOn: Date
    @State private var isSaving = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(carId: String, currentMileage: Int, reading: MileageReading? = nil, onSaved: @escaping () -> Void) {
        self.carId = carId
        self.currentMileage = currentMileage
        self.reading = reading
        self.onSaved = onSaved
        _miles = State(initialValue: String(reading?.miles ?? currentMileage))
        _readOn = State(initialValue: reading.flatMap { Format.localDate($0.readOn) } ?? .now)
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        TextField("Odometer", text: $miles)
                            .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                            .keyboardType(.numberPad)
                            .focused($focused)
                            .onChange(of: miles) { _, next in
                                let digits = String(next.filter(\.isNumber).prefix(7))
                                if digits != next { miles = digits }
                                errorMessage = nil
                            }
                        Text("mi")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    // The field isn't a Text, so the divider would otherwise start under "mi".
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    if reading != nil {
                        DatePicker("Date", selection: $readOn, in: ...Date.now, displayedComponents: .date)
                            .onChange(of: readOn) { errorMessage = nil }
                    }
                } header: {
                    Text("Odometer")
                } footer: {
                    if reading == nil {
                        Text("Last reading \(Format.miles(currentMileage))")
                    }
                }
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if reading != nil {
                    Section {
                        Button("Delete reading", role: .destructive) {
                            confirmingDelete = true
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(isSaving)
                        .confirmationDialog(
                            "Delete this reading?",
                            isPresented: $confirmingDelete,
                            titleVisibility: .visible
                        ) {
                            Button("Delete reading", role: .destructive) {
                                Task { await delete() }
                            }
                        } message: {
                            Text("If it's the newest reading, the odometer goes back to the one before it.")
                        }
                    }
                }
            }
            .navigationTitle(reading == nil ? "Update mileage" : "Edit reading")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { Task { await save() } }
                        .disabled(miles.isEmpty)
                        .busy(isSaving)
                }
            }
            .onAppear { if reading == nil { focused = true } }
            .interactiveDismissDisabled(isSaving)
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        guard !miles.isEmpty else {
            errorMessage = "Enter the mileage shown on the odometer."
            return
        }
        await run {
            if let reading {
                let _: Empty = try await APIClient.shared.request(
                    "vehicles/\(carId)/mileage/\(reading.id)",
                    method: "PUT",
                    body: ReadingBody(mileage: miles, readOn: Format.isoDay(readOn))
                )
            } else {
                let _: Empty = try await APIClient.shared.request(
                    "vehicles/\(carId)/mileage",
                    method: "POST",
                    body: MileageBody(currentMileage: miles, readOn: Format.isoDay(.now))
                )
            }
        }
    }

    private func delete() async {
        guard let reading else { return }
        await run {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/mileage/\(reading.id)",
                method: "DELETE"
            )
        }
    }

    private func run(_ call: () async throws -> Void) async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await call()
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
