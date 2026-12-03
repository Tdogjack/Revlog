import SwiftUI

struct ServiceFormView: View {
    let onSaved: () -> Void
    let photos: [CarPhoto]
    let canUpload: Bool

    @State private var model: ServiceFormModel
    @State private var scan: ScanFlow<ScannedReceipt>
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    init(
        carId: String,
        currentMileage: Int,
        reminder: CarReminder? = nil,
        record: CarRecord? = nil,
        photos: [CarPhoto] = [],
        canUpload: Bool = false,
        onSaved: @escaping () -> Void
    ) {
        self.onSaved = onSaved
        self.photos = photos
        self.canUpload = canUpload
        let model = ServiceFormModel(
            carId: carId,
            currentMileage: currentMileage,
            reminder: reminder,
            record: record
        )
        _model = State(initialValue: model)
        _scan = State(initialValue: ScanFlow(path: "scans/receipt") { scan, photo in
            model.apply(scan, photo: photo)
        })
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if !model.isEditing {
                    ScanBox(
                        flow: scan,
                        label: "Scan a receipt",
                        intro: "Scan a receipt and the form fills itself in.",
                        canUpload: canUpload
                    )
                }
                serviceSection
                if !model.extras.isEmpty {
                    extrasSection
                }
                detailsSection
                Section("Notes") {
                    TextField("Anything worth remembering", text: $model.notes, axis: .vertical)
                        .lineLimit(3...8)
                }
                partsSection
                FormPhotosSection(
                    existing: photos,
                    carId: model.carId,
                    canUpload: canUpload,
                    room: max(0, 5 - photos.count),
                    picked: $model.newPhotos
                )
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if model.isEditing {
                    Section {
                        Button("Delete service", role: .destructive) {
                            confirmingDelete = true
                        }
                        .frame(maxWidth: .infinity)
                        .confirmationDialog(
                            "Delete this service?",
                            isPresented: $confirmingDelete,
                            titleVisibility: .visible
                        ) {
                            Button("Delete service", role: .destructive) {
                                Task {
                                    if await model.delete() {
                                        onSaved()
                                        dismiss()
                                    }
                                }
                            }
                        } message: {
                            Text("Its parts and photos are deleted too. This can't be undone.")
                        }
                    }
                }
            }
            .navigationTitle(model.isEditing ? "Edit service" : "Log service")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .task { await model.loadTypes() }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
            .scanPresenters(scan)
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
                    LabeledContent("Service") { SkeletonBlock(width: 90).skeleton() }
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

    private var extrasSection: some View {
        Section {
            ForEach(model.extras) { extra in
                Toggle(isOn: Binding(get: { extra.keep }, set: { model.setKeep($0, for: extra.id) })) {
                    Text(extra.service.title)
                        .strikethrough(!extra.keep)
                    Text(extraPrice(extra.service.cost))
                }
            }
        } header: {
            Text("Other services on this receipt")
        } footer: {
            Text("Each one you keep is logged as its own service with the same date, mileage, and shop.")
        }
    }

    private func extraPrice(_ cost: String) -> String {
        guard !cost.isEmpty else { return "No price" }
        return (Decimal(string: cost) ?? 0) > 0 ? Format.money(cost) : "No charge"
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
        PartsSection(title: "Parts", parts: $model.parts, carId: model.carId)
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
                model.isEditing ? "Discard your changes?" : "Discard this service?",
                isPresented: $confirmingDiscard,
                titleVisibility: .visible
            ) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save", role: .confirm) {
                Task {
                    if await model.save() {
                        onSaved()
                        dismiss()
                    }
                }
            }
            .disabled(!model.canSave)
            .busy(model.isSaving)
        }
    }
}
