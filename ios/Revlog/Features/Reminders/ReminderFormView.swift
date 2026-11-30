import SwiftUI

struct ReminderFormView: View {
    let onSaved: () -> Void

    @State private var model: ReminderFormModel
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    init(
        carId: String,
        reminder: CarReminder? = nil,
        intervals: [String: ReminderInterval] = [:],
        onSaved: @escaping () -> Void
    ) {
        self.onSaved = onSaved
        _model = State(initialValue: ReminderFormModel(carId: carId, reminder: reminder, intervals: intervals))
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                serviceSection
                intervalSection
                lastDoneSection
                Section {
                    TextField("Name (optional)", text: $model.task, prompt: Text("Uses the service name"))
                } header: {
                    Text("Name")
                }
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if let reminder = model.reminder {
                    actionsSection(reminder)
                }
            }
            .navigationTitle(model.isEditing ? "Edit reminder" : "New reminder")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .task { await model.loadTypes() }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
            .animation(.default, value: model.addLastDone)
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
        }
    }

    private var intervalSection: some View {
        Section {
            LabeledContent("Every") {
                HStack(spacing: 4) {
                    TextField("Miles", text: $model.intervalMiles, prompt: Text("5,000"))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                    Text("mi").foregroundStyle(.secondary)
                }
            }
            LabeledContent("Or every") {
                HStack(spacing: 4) {
                    TextField("Months", text: $model.intervalMonths, prompt: Text("6"))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                    Text("months").foregroundStyle(.secondary)
                }
            }
        } footer: {
            Text("Whichever comes first makes it due. Common intervals fill in when you pick a service. Check your owner's manual and adjust them.")
        }
    }

    @ViewBuilder
    private var lastDoneSection: some View {
        if let reminder = model.reminder {
            Section {
                if let lastDoneOn = reminder.lastDoneOn {
                    LabeledContent("Last done", value: Format.day(lastDoneOn))
                    if let miles = reminder.lastDoneMileage {
                        LabeledContent("At", value: Format.miles(miles))
                    }
                } else {
                    LabeledContent("Last done", value: "Not logged")
                }
            } footer: {
                Text("Last done comes from your service log. To change it, log or edit the service.")
            }
        } else {
            Section {
                Toggle("Add when it was last done", isOn: $model.addLastDone)
                if model.addLastDone {
                    DatePicker("Last done", selection: $model.lastDoneOn, in: ...Date.now, displayedComponents: .date)
                    LabeledContent("Mileage then") {
                        TextField("Mileage then", text: $model.lastDoneMileage, prompt: Text("Optional"))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
            } footer: {
                Text(model.addLastDone
                    ? "This adds the service to your log."
                    : "Skip this if you've already logged it, or if it's never been done.")
            }
        }
    }

    private func actionsSection(_ reminder: CarReminder) -> some View {
        Section {
            if reminder.status == .unknown {
                Button("Mark as never done") {
                    Task { await finish(model.markNeverDone()) }
                }
            }
            Button("Delete reminder", role: .destructive) {
                confirmingDelete = true
            }
            .confirmationDialog(
                "Delete this reminder?",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("Delete reminder", role: .destructive) {
                    Task { await finish(model.delete()) }
                }
            } message: {
                Text("Service history stays. This can't be undone.")
            }
        }
    }

    private func finish(_ done: Bool) {
        guard done else { return }
        onSaved()
        dismiss()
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
                model.isEditing ? "Discard your changes?" : "Discard this reminder?",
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
                    Task { await finish(model.save()) }
                }
                .disabled(!model.canSave)
            }
        }
    }
}
