import SwiftUI

private nonisolated struct MileageBody: Encodable {
    let currentMileage: String
    // The owner's local date, so the reading lands on the right day.
    let readOn: String
}

struct MileageFormView: View {
    let carId: String
    let currentMileage: Int
    let onSaved: () -> Void

    @State private var miles: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(carId: String, currentMileage: Int, onSaved: @escaping () -> Void) {
        self.carId = carId
        self.currentMileage = currentMileage
        self.onSaved = onSaved
        _miles = State(initialValue: String(currentMileage))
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
                } header: {
                    Text("Odometer")
                } footer: {
                    Text("Last reading \(Format.miles(currentMileage))")
                }
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Update mileage")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", role: .confirm) { Task { await save() } }
                            .disabled(miles.isEmpty)
                    }
                }
            }
            .onAppear { focused = true }
            .interactiveDismissDisabled(isSaving)
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        guard !miles.isEmpty else {
            errorMessage = "Enter the mileage shown on the odometer."
            return
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/mileage",
                method: "POST",
                body: MileageBody(currentMileage: miles, readOn: Format.isoDay(.now))
            )
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
