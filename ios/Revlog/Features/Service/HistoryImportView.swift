import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// A record read from an old receipt, PDF, or spreadsheet, for checking before it's saved.
struct HistoryRow: Identifiable {
    let key: Int
    var category: String
    var title: String
    var servicedOn: String
    var mileage: String
    var cost: String
    var shop: String
    var notes: String
    var parts: [ScannedPart]
    var include: Bool
    let duplicate: Bool
    // The scanned photo it came from, attached to the first record kept from it.
    let photo: UploadPhoto?
    let photoKey: UUID?
    var problem: String?

    var id: Int { key }
}

@Observable
final class HistoryImportModel {
    let car: CarDetail
    private(set) var types: [ServiceType] = []
    var rows: [HistoryRow] = []
    private(set) var reading: String?
    private(set) var isSaving = false
    var notice: String?
    var errorMessage: String?

    static let maxPDFBytes = 3_500_000
    static let maxSheetBytes = 2 * 1024 * 1024

    init(car: CarDetail) {
        self.car = car
    }

    var kept: [HistoryRow] { rows.filter(\.include) }

    func loadTypes() async {
        types = (try? await APIClient.shared.request("service-types")) ?? []
    }

    private static func matchKey(_ servicedOn: String, _ title: String) -> String {
        "\(servicedOn)|\(title.trimmed.lowercased())"
    }

    private func add(_ scan: ScannedHistory, photo: UploadPhoto?) {
        notice = scan.unreadable
        var seen = Set(car.records.map { Self.matchKey($0.servicedOn, $0.title) } + rows.map { Self.matchKey($0.servicedOn, $0.title) })
        let photoKey = photo.map { _ in UUID() }
        let start = (rows.map(\.key).max() ?? -1) + 1
        for (index, entry) in scan.entries.enumerated() {
            let match = Self.matchKey(entry.servicedOn, entry.title)
            let duplicate = !entry.servicedOn.isEmpty && seen.contains(match)
            seen.insert(match)
            rows.append(HistoryRow(
                key: start + index, category: entry.category, title: entry.title,
                servicedOn: entry.servicedOn, mileage: entry.mileage, cost: entry.cost,
                shop: entry.shop, notes: entry.notes, parts: entry.parts,
                include: !duplicate, duplicate: duplicate, photo: photo, photoKey: photoKey
            ))
        }
        if scan.entries.isEmpty, scan.unreadable == nil {
            notice = "No services were found in that file."
        }
    }

    func read(_ file: UploadPhoto, kind: String, sheet: Bool, photo: UploadPhoto? = nil) async {
        reading = kind
        errorMessage = nil
        defer { reading = nil }
        do {
            let scan: ScannedHistory = try await APIClient.shared.upload(
                sheet ? "scans/sheet" : "scans/history",
                photo: file,
                field: "file"
            )
            add(scan, photo: photo)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func readFile(_ url: URL, sheet: Bool) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "That file couldn't be opened."
            return
        }
        let limit = sheet ? Self.maxSheetBytes : Self.maxPDFBytes
        if data.count > limit {
            errorMessage = sheet
                ? "That file is over 2 MB. Split it into smaller files and add those."
                : "That PDF is over 3.5 MB. Split it into smaller files and add those."
            return
        }
        let type = UTType(filenameExtension: url.pathExtension)
        let mime = type?.preferredMIMEType ?? (sheet ? "text/csv" : "application/pdf")
        await read(UploadPhoto(data: data, mimeType: mime, fileName: url.lastPathComponent), kind: sheet ? "spreadsheet" : "PDF", sheet: sheet)
    }

    /// Returns true once everything kept is saved.
    func save() async -> Bool {
        struct Row: Encodable {
            let key: Int
            let category, title, servicedOn, mileage, cost, shop, notes: String
            let parts: [ScannedPart]
        }
        struct Body: Encodable { let rows: String }
        struct Saved: Decodable { let saved: [Item]; struct Item: Decodable { let key: Int; let id: String } }

        errorMessage = nil
        if let undated = kept.first(where: { $0.servicedOn.isEmpty }) {
            errorMessage = "Add the date for \(undated.title), or turn it off."
            return false
        }
        let body = kept.map {
            Row(key: $0.key, category: $0.category, title: $0.title, servicedOn: $0.servicedOn,
                mileage: $0.mileage, cost: $0.cost, shop: $0.shop, notes: $0.notes, parts: $0.parts)
        }
        guard let json = try? JSONEncoder().encode(body), let rowsText = String(data: json, encoding: .utf8) else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let result: Saved = try await APIClient.shared.request(
                "vehicles/\(car.id)/service/history",
                method: "POST",
                body: Body(rows: rowsText)
            )
            // Each scanned photo goes on the first record kept from it.
            var attached = Set<UUID>()
            for row in kept {
                guard let photo = row.photo, let key = row.photoKey, !attached.contains(key),
                      let saved = result.saved.first(where: { $0.key == row.key }) else { continue }
                attached.insert(key)
                _ = await CarPhotos.upload(prepared: [photo], carId: car.id, to: .record(saved.id))
            }
            return true
        } catch let error as APIError {
            errorMessage = error.message
            if let key = error.rowKey, let index = rows.firstIndex(where: { $0.key == key }) {
                rows[index].problem = error.message
            }
            return false
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct HistoryImportView: View {
    let onSaved: () -> Void

    @State private var model: HistoryImportModel
    @State private var importing: ImportKind?
    @State private var choosingPhoto = false
    @State private var picked: PhotosPickerItem?
    @State private var askingConsent = false
    @State private var pendingAI: (() -> Void)?
    @State private var aiAllowed = false
    @State private var editing: HistoryRow?
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss

    private enum ImportKind: Identifiable {
        case pdf, sheet
        var id: Self { self }
    }

    init(car: CarDetail, onSaved: @escaping () -> Void) {
        self.onSaved = onSaved
        _model = State(initialValue: HistoryImportModel(car: car))
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    Button { needsAI { choosingPhoto = true } } label: {
                        busyLabel("Scan a photo", systemImage: "camera", kind: "photo")
                    }
                    Button { needsAI { importing = .pdf } } label: {
                        busyLabel("Scan a PDF", systemImage: "doc.text", kind: "PDF")
                    }
                    Button { importing = .sheet } label: {
                        busyLabel("Add a spreadsheet (.csv or .xlsx)", systemImage: "tablecells", kind: "spreadsheet")
                    }
                } footer: {
                    Text("Add old receipts, a service history PDF, or a spreadsheet. You check every record before anything is saved. Photos and PDFs are read by Anthropic's AI.")
                }
                .disabled(model.reading != nil || !model.car.canUpload)

                if let notice = model.notice {
                    Section { Text(notice).foregroundStyle(.secondary) }
                }
                if !model.rows.isEmpty {
                    Section {
                        ForEach($model.rows) { $row in
                            HStack(alignment: .top) {
                                Toggle("Include", isOn: $row.include).labelsHidden()
                                Button {
                                    editing = row
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.title.isEmpty ? label(for: row.category) : row.title)
                                            .foregroundStyle(row.include ? .primary : .secondary)
                                        Text(summary(row)).font(.subheadline).foregroundStyle(.secondary)
                                        if row.duplicate {
                                            Text("Looks like one you've already logged.").font(.caption).foregroundStyle(.orange)
                                        }
                                        if let problem = row.problem {
                                            Text(problem).font(.caption).foregroundStyle(.red)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .foregroundStyle(.primary)
                            }
                        }
                    } header: {
                        Text("Records found")
                    } footer: {
                        Text("Tap a record to fix anything read wrong. Turn off any you don't want.")
                    }
                }
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Import history")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.kept.count == 1 ? "Save 1" : "Save \(model.kept.count)", role: .confirm) {
                        Task {
                            if await model.save() {
                                onSaved()
                                dismiss()
                            }
                        }
                    }
                    .disabled(model.kept.isEmpty)
                    .busy(model.isSaving)
                }
            }
            .task { await model.loadTypes() }
            .interactiveDismissDisabled(!model.rows.isEmpty || model.isSaving)
            .photosPicker(isPresented: $choosingPhoto, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                Task {
                    do {
                        let photo = try await PhotoPrep.load(item)
                        await model.read(photo, kind: "photo", sheet: false, photo: photo)
                    } catch {
                        model.errorMessage = error.localizedDescription
                    }
                }
            }
            .fileImporter(
                isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } }),
                allowedContentTypes: importing == .sheet ? sheetTypes : [.pdf]
            ) { result in
                let sheet = importing == .sheet
                if case .success(let url) = result {
                    Task { await model.readFile(url, sheet: sheet) }
                }
            }
            .sheet(isPresented: $askingConsent, onDismiss: {
                // Open the picker only once the consent sheet is gone.
                if aiAllowed { pendingAI?() }
                pendingAI = nil
            }) {
                AIConsentSheet { aiAllowed = true }
            }
            .sheet(item: $editing) { row in
                HistoryRowEditor(row: row, types: model.types) { updated in
                    if let index = model.rows.firstIndex(where: { $0.key == updated.key }) {
                        model.rows[index] = updated
                    }
                }
            }
        }
    }

    private var sheetTypes: [UTType] {
        [.commaSeparatedText, .tabSeparatedText, UTType(filenameExtension: "xlsx") ?? .spreadsheet]
    }

    private func needsAI(_ then: @escaping () -> Void) {
        if session.me?.aiConsent == true {
            then()
        } else {
            pendingAI = then
            aiAllowed = false
            askingConsent = true
        }
    }

    @ViewBuilder
    private func busyLabel(_ title: String, systemImage: String, kind: String) -> some View {
        Label(model.reading == kind ? "Reading the \(kind)…" : title, systemImage: systemImage)
            .busy(model.reading == kind)
    }

    private func label(for category: String) -> String {
        model.types.first { $0.value == category }?.label ?? category
    }

    private func summary(_ row: HistoryRow) -> String {
        [
            row.servicedOn.isEmpty ? "No date" : Format.day(row.servicedOn),
            Int(row.mileage).map(Format.miles),
            row.cost.isEmpty ? nil : Format.money(row.cost),
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }
}

private struct HistoryRowEditor: View {
    @State var row: HistoryRow
    let types: [ServiceType]
    let onDone: (HistoryRow) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    Picker("Service", selection: $row.category) {
                        ForEach(types, id: \.value) { Text($0.label).tag($0.value) }
                        if !types.contains(where: { $0.value == row.category }) {
                            Text(row.category).tag(row.category)
                        }
                    }
                    TextField("Title", text: $row.title)
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { Format.localDate(row.servicedOn) ?? .now },
                            set: { row.servicedOn = Format.isoDay($0) }
                        ),
                        in: ...Date.now,
                        displayedComponents: .date
                    )
                    LabeledContent("Mileage") {
                        TextField("Mileage", text: $row.mileage, prompt: Text("Optional"))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Cost") {
                        TextField("Cost", text: $row.cost, prompt: Text("Optional"))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Shop") {
                        TextField("Shop", text: $row.shop, prompt: Text("Optional"))
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $row.notes, axis: .vertical).lineLimit(2...6)
                }
                if !row.parts.isEmpty {
                    Section("Parts") {
                        ForEach(row.parts.indices, id: \.self) { index in
                            let part = row.parts[index]
                            LabeledContent(part.quantity == "1" ? part.name : "\(part.quantity)× \(part.name)") {
                                if !part.price.isEmpty { Text(Format.money(part.price)) }
                            }
                        }
                        .onDelete { row.parts.remove(atOffsets: $0) }
                    }
                }
            }
            .navigationTitle("Check record")
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) {
                        row.problem = nil
                        onDone(row)
                        dismiss()
                    }
                }
            }
        }
    }
}
