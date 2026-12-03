import SwiftUI

struct ModFormView: View {
    let onSaved: () -> Void
    let photos: [CarPhoto]
    let canUpload: Bool

    @State private var model: ModFormModel
    @State private var scan: ScanFlow<ScannedMod>
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    init(
        carId: String,
        currentMileage: Int,
        mod: CarMod? = nil,
        photos: [CarPhoto] = [],
        canUpload: Bool = false,
        onSaved: @escaping () -> Void
    ) {
        self.onSaved = onSaved
        self.photos = photos
        self.canUpload = canUpload
        let model = ModFormModel(carId: carId, currentMileage: currentMileage, mod: mod)
        _model = State(initialValue: model)
        _scan = State(initialValue: ScanFlow(path: "scans/mod") { scan, photo in
            model.apply(scan, photo: photo)
        })
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if !model.isEditing {
                    ScanBox(
                        flow: scan,
                        label: "Scan an order or listing",
                        intro: "Scan an order email, receipt, or product listing and the form fills itself in.",
                        canUpload: canUpload
                    )
                }
                partSection
                if let options = model.options {
                    statusSection(options)
                } else {
                    optionsPlaceholder
                }
                costSection
                Section("Notes") {
                    TextField(
                        "Part number, where you bought it, install tips",
                        text: $model.notes,
                        axis: .vertical
                    )
                    .lineLimit(3...8)
                }
                PartsSection(title: model.isPlanned ? "Parts wanted" : "Parts used", parts: $model.parts, carId: model.carId)
                FormPhotosSection(
                    existing: photos,
                    carId: model.carId,
                    canUpload: canUpload,
                    room: max(0, 10 - photos.count),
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
                        Button("Delete mod", role: .destructive) {
                            confirmingDelete = true
                        }
                        .frame(maxWidth: .infinity)
                        .confirmationDialog(
                            "Delete this mod?",
                            isPresented: $confirmingDelete,
                            titleVisibility: .visible
                        ) {
                            Button("Delete mod", role: .destructive) {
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
            .navigationTitle(model.isEditing ? "Edit mod" : "Add mod")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .task { await model.loadOptions() }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
            .animation(.default, value: model.isPlanned)
            .scanPresenters(scan)
        }
    }

    private var partSection: some View {
        Section {
            TextField("Part, like Cold air intake", text: $model.part)
                .textInputAutocapitalization(.words)
            TextField("Brand (optional)", text: $model.brand)
                .textInputAutocapitalization(.words)
            if let categories = model.options?.categories {
                Picker("Category", selection: $model.category) {
                    ForEach(categories, id: \.value) { category in
                        Text(category.label).tag(category.value)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var optionsPlaceholder: some View {
        Section {
            if let error = model.optionsError {
                Button {
                    Task { await model.loadOptions() }
                } label: {
                    Label("\(error) Tap to try again.", systemImage: "arrow.clockwise")
                }
            } else {
                LabeledContent("Category") { SkeletonBlock(width: 90).skeleton() }
            }
        }
    }

    @ViewBuilder
    private func statusSection(_ options: ModOptions) -> some View {
        Section {
            Picker("Status", selection: $model.status) {
                ForEach(options.statuses, id: \.value) { status in
                    Text(status.label).tag(status.value)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        if !model.isPlanned {
            Section {
                DatePicker(
                    "Install date",
                    selection: $model.installedOn,
                    in: ...Date.now,
                    displayedComponents: .date
                )
                LabeledContent("Mileage") {
                    TextField(
                        "Mileage at install",
                        text: $model.installedMileage,
                        prompt: Text(model.currentMileage.formatted())
                    )
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private var costSection: some View {
        Section {
            LabeledContent(model.isPlanned ? "Estimated cost" : "Cost") {
                TextField("Cost", text: $model.cost, prompt: Text("Parts total"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
        } footer: {
            Text("Leave cost blank to use the total of the parts below.")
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
                model.isEditing ? "Discard your changes?" : "Discard this mod?",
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
