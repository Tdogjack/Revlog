import PhotosUI
import SwiftUI

struct CarFormView: View {
    // Gets the saved car's id, or nil when the car was deleted.
    let onDone: (String?) -> Void
    let canUpload: Bool

    @State private var model: CarFormModel
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var photoPreview: Image?
    @State private var photoError: String?
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    @State private var deleteConfirmation = ""
    @Environment(\.dismiss) private var dismiss

    private static let months = Calendar.current.monthSymbols.enumerated().map { index, name in
        (value: String(format: "%02d", index + 1), label: name)
    }

    init(car: CarDetail? = nil, canUpload: Bool = false, onDone: @escaping (String?) -> Void) {
        self.onDone = onDone
        self.canUpload = canUpload
        _model = State(initialValue: CarFormModel(car: car))
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if model.isNew {
                    photoSection
                }
                vinSection
                carSection
                builtSection
                if model.isNew, model.plan?.source == "make", let catalog = model.catalog {
                    drivingSection(catalog)
                }
                if let plan = model.plan {
                    PlanSection(plan: plan)
                }
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if !model.isNew {
                    deleteSection
                }
            }
            .navigationTitle(model.isNew ? "Add car" : "Edit car")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .task { await model.loadCatalog() }
            .task(id: model.planKey) { await model.loadPlan() }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
        }
    }

    private var photoSection: some View {
        // PhotosPicker builds its label off the main actor, so it gets a copy.
        let preview = photoPreview
        let hasPhoto = preview != nil
        return Section {
            if canUpload {
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    ZStack {
                        Rectangle().fill(.quaternary)
                        if let preview {
                            preview.resizable().scaledToFill()
                        } else {
                            Label("Add a photo (optional)", systemImage: "camera")
                                .font(.headline)
                        }
                    }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipped()
                }
                .listRowInsets(EdgeInsets())
                .accessibilityLabel(hasPhoto ? "Change the photo" : "Add a photo of the car")
            } else {
                Label("Confirm your email to add photos. Resend the link from Account.", systemImage: "camera")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            if let photoError {
                Text(photoError).foregroundStyle(.red)
            }
        }
    }

    private var vinSection: some View {
        Section {
            TextField("VIN (optional)", text: $model.vin)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
            Button {
                Task { await model.lookUpVin() }
            } label: {
                HStack {
                    Text("Look up VIN")
                    if model.isLookingUp {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(model.vin.trimmed.isEmpty || model.isLookingUp)
        } footer: {
            if let error = model.vinError {
                Text(error).foregroundStyle(.red)
            } else if let note = model.vinNote {
                Text(note)
            } else {
                Text("17 characters, on the driver's side dash or door jamb. Look up fills in the car for you.")
            }
        }
    }

    private var carSection: some View {
        Section {
            LabeledContent("Year") {
                TextField("Year", text: $model.year, prompt: Text("2014"))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            if let makes = model.makes, model.makeListed {
                Picker("Make", selection: Binding(get: { model.make }, set: { model.pickMake($0) })) {
                    if model.make.isEmpty { Text("Choose").tag("") }
                    ForEach(makes, id: \.name) { make in
                        Text(make.name).tag(make.name)
                    }
                    Text("Not listed").tag(CarFormModel.notListed)
                }
                .pickerStyle(.navigationLink)
            } else {
                LabeledContent("Make") {
                    TextField("Make", text: $model.make, prompt: Text("Honda"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                }
            }
            if let make = model.listedMake, model.modelListed {
                Picker("Model", selection: Binding(get: { model.model }, set: { model.pickModel($0) })) {
                    if model.model.isEmpty { Text("Choose").tag("") }
                    ForEach(make.models, id: \.self) { name in
                        Text(name).tag(name)
                    }
                    Text("Not listed").tag(CarFormModel.notListed)
                }
                .pickerStyle(.navigationLink)
            } else if model.makes == nil || !model.makeListed || model.listedMake != nil {
                LabeledContent("Model") {
                    TextField("Model", text: $model.model, prompt: Text("Civic"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                }
            }
            if model.makes != nil, !model.makeListed || !model.modelListed {
                Button("Choose from the list") { model.useLists() }
            }
            LabeledContent("Trim") {
                TextField("Trim", text: $model.trim, prompt: Text("Optional"))
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Nickname") {
                TextField("Nickname", text: $model.nickname, prompt: Text("Optional"))
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Mileage") {
                TextField("Current mileage", text: $model.currentMileage, prompt: Text("Odometer"))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var builtSection: some View {
        Section {
            Picker("Built in", selection: $model.builtMonth) {
                Text("Not set").tag("")
                ForEach(Self.months, id: \.value) { month in
                    Text(month.label).tag(month.value)
                }
            }
            LabeledContent("Build year") {
                TextField("Build year", text: $model.builtYear, prompt: Text("Year"))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
        } footer: {
            Text("The build date is on the door jamb sticker, like MFD 06/19.")
        }
    }

    private func drivingSection(_ catalog: CarCatalog) -> some View {
        let answers = Binding<DrivingAnswers>(
            get: { model.pickedAnswers ?? catalog.defaults },
            set: { model.answers = $0 }
        )
        return Section("How it's driven") {
            Picker("How hard is it driven?", selection: answers.driving) {
                ForEach(catalog.driving, id: \.value) { Text($0.label).tag($0.value) }
            }
            Picker("Where are most of its miles?", selection: answers.roads) {
                ForEach(catalog.roads, id: \.value) { Text($0.label).tag($0.value) }
            }
            ForEach(catalog.conditions, id: \.value) { condition in
                Toggle(isOn: Binding(
                    get: { answers.wrappedValue.conditions.contains(condition.value) },
                    set: { on in
                        var next = answers.wrappedValue
                        next.conditions.removeAll { $0 == condition.value }
                        if on { next.conditions.append(condition.value) }
                        answers.wrappedValue = next
                    }
                )) {
                    Text(condition.label)
                    if let hint = condition.hint { Text(hint) }
                }
            }
            Picker("How careful do you want to be?", selection: answers.caution) {
                ForEach(catalog.caution, id: \.value) { Text($0.label).tag($0.value) }
            }
        }
    }

    private var deleteSection: some View {
        Section {
            Button("Remove this car", role: .destructive) {
                deleteConfirmation = ""
                confirmingDelete = true
            }
            .alert("Remove \(model.currentName)?", isPresented: $confirmingDelete) {
                TextField(model.currentName, text: $deleteConfirmation)
                    .autocorrectionDisabled()
                Button("Remove car", role: .destructive) {
                    Task {
                        if await model.delete(confirm: deleteConfirmation) {
                            onDone(nil)
                            dismiss()
                        }
                    }
                }
                Button("Keep car", role: .cancel) {}
            } message: {
                Text("Permanently deletes it with its service history, mods, reminders, parts, photos, and any community posts about it. Type \(model.currentName) to confirm.")
            }
        } footer: {
            Text("This can't be undone.")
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
                model.isNew ? "Discard this car?" : "Discard your changes?",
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
                Button(model.isNew ? "Add" : "Save", role: .confirm) {
                    Task {
                        if let id = await model.save() {
                            onDone(id)
                            dismiss()
                        }
                    }
                }
                .disabled(!model.canSave)
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        photoError = nil
        do {
            let photo = try await PhotoPrep.load(item)
            model.photo = photo
            photoPreview = UIImage(data: photo.data).map(Image.init(uiImage:))
        } catch {
            photoError = error.localizedDescription
        }
    }
}

// The reminders the car starts with. Updates as the questions are answered.
private struct PlanSection: View {
    let plan: PlanPreview

    var body: some View {
        Section {
            ForEach(plan.items, id: \.service) { item in
                LabeledContent {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.interval)
                        if let usual = item.usual {
                            Text("Usually \(usual)").font(.caption)
                        }
                    }
                } label: {
                    Text(item.task)
                }
            }
        } header: {
            Text("Your service reminders")
        } footer: {
            Text(explanation)
        }
    }

    private var explanation: String {
        guard plan.source == "make", let make = plan.makeName else {
            return "Revlog has no schedule for this car, so these are general intervals for most cars. Change them to match your owner's manual."
        }
        let adjusted = plan.adjustedFor.isEmpty
            ? ""
            : ", adjusted for \(plan.adjustedFor.formatted(.list(type: .and)))"
        return "Based on \(make)'s typical schedule\(adjusted). On the car's page, log when each was last done or mark it never done."
    }
}
