import SwiftUI

struct ServiceFormView: View {
    let onSaved: () -> Void

    @State private var model: ServiceFormModel
    @State private var confirmingDiscard = false
    @Environment(\.dismiss) private var dismiss

    init(carId: String, currentMileage: Int, reminder: CarReminder?, onSaved: @escaping () -> Void) {
        self.onSaved = onSaved
        _model = State(initialValue: ServiceFormModel(
            carId: carId,
            currentMileage: currentMileage,
            reminder: reminder
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                serviceSection
                detailsSection
                Section("Notes") {
                    TextField("Anything worth remembering", text: $model.notes, axis: .vertical)
                        .lineLimit(3...8)
                }
                partsSection
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Log service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .task { await model.loadTypes() }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
        }
    }

    @ViewBuilder
    private var serviceSection: some View {
        Section {
            if model.types.isEmpty {
                if let error = model.typesError {
                    Button {
                        Task { await model.loadTypes() }
                    } label: {
                        Label("\(error) Tap to try again.", systemImage: "arrow.clockwise")
                    }
                } else {
                    LabeledContent("Service") { ProgressView() }
                }
            } else {
                Picker("Service", selection: $model.category) {
                    if model.category.isEmpty {
                        Text("Choose").tag("")
                    }
                    ForEach(model.types, id: \.value) { type in
                        Text(type.label).tag(type.value)
                    }
                    Text("New service type…").tag(ServiceFormModel.newTypeValue)
                }
            }
            if model.isNewType {
                TextField("Name the new service type", text: $model.newType)
                    .textInputAutocapitalization(.words)
            }
            TextField("Description (optional)", text: $model.title)
        } footer: {
            if let task = model.reminderTask {
                Text("Saving marks “\(task)” done.")
            }
        }
    }

    private var detailsSection: some View {
        Section {
            DatePicker("Date", selection: $model.servicedOn, in: ...Date.now, displayedComponents: .date)
            LabeledContent("Mileage") {
                TextField("Mileage", text: $model.mileage, prompt: Text(model.currentMileage.formatted()))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Cost") {
                TextField("Cost", text: $model.cost, prompt: Text("Parts total"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Shop") {
                TextField("Shop", text: $model.shop, prompt: Text("Did it myself"))
                    .multilineTextAlignment(.trailing)
            }
        } footer: {
            Text("Leave cost blank to use the total of the parts below.")
        }
    }

    private var partsSection: some View {
        Section("Parts") {
            ForEach($model.parts) { $part in
                PartEditor(part: $part)
            }
            .onDelete { model.parts.remove(atOffsets: $0) }
            Button("Add part", systemImage: "plus") {
                withAnimation { model.parts.append(PartDraft()) }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", role: .cancel) {
                if model.hasChanges {
                    confirmingDiscard = true
                } else {
                    dismiss()
                }
            }
            .confirmationDialog(
                "Discard this service?",
                isPresented: $confirmingDiscard,
                titleVisibility: .visible
            ) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            if model.isSaving {
                ProgressView()
            } else {
                Button("Save", role: .confirm) {
                    Task {
                        if await model.save() {
                            onSaved()
                            dismiss()
                        }
                    }
                }
                .disabled(!model.canSave)
            }
        }
    }
}

private struct PartEditor: View {
    @Binding var part: PartDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Part name, like Oil filter", text: $part.name)
            HStack {
                TextField("Qty", text: $part.quantity)
                    .keyboardType(.numberPad)
                    .frame(width: 48)
                Divider()
                TextField("Price each", text: $part.price)
                    .keyboardType(.decimalPad)
            }
            TextField("Store link (optional)", text: $part.url)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !part.url.isEmpty {
                Toggle("Track price", isOn: $part.trackPrice)
            }
        }
        .padding(.vertical, 4)
    }
}
