import Foundation
import Observation
import PhotosUI
import SwiftUI

// Field names match readServiceFields in src/lib/service-log.ts.
private nonisolated struct ServiceBody: Encodable {
    let category: String
    let newType: String
    let title: String
    let servicedOn: String
    let mileage: String
    let cost: String
    let shop: String
    let notes: String
    // Logs this as "mark done" on that reminder.
    let reminderId: String?
    // A JSON string of parts. Left out when there are none.
    let parts: String?
    // Other services from a scanned receipt, as a JSON string; each becomes its own record.
    let extraServices: String?
}

// Another service a scanned receipt listed, which can be kept or dropped.
struct ExtraDraft: Identifiable {
    let id = UUID()
    let service: ExtraService
    var keep = true
}

@Observable
final class ServiceFormModel {
    // Matches NEW_TYPE on the server: the choice that names a new service type.
    static let newTypeValue = "__new"

    let currentMileage: Int
    let reminderTask: String?
    let isEditing: Bool

    private(set) var types: [ServiceType] = []
    private(set) var typesError: String?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var category: String
    var newType = ""
    var title: String
    var servicedOn: Date
    var mileage: String
    var cost: String
    var shop: String
    var notes: String
    var parts: [PartDraft]
    var newPhotos: [PhotosPickerItem] = []
    private(set) var extras: [ExtraDraft] = []
    private var scannedPhoto: UploadPhoto?
    private(set) var photoProblem: String?

    let carId: String
    private let recordId: String?
    private let reminderId: String?
    private let initial: Snapshot

    // What the form started with, to tell whether anything changed.
    private struct Snapshot: Equatable {
        var category, title, mileage, cost, shop, notes: String
        var servicedOn: Date
        var partCount: Int
    }

    init(carId: String, currentMileage: Int, reminder: CarReminder? = nil, record: CarRecord? = nil) {
        self.carId = carId
        self.currentMileage = currentMileage
        recordId = record?.id
        isEditing = record != nil
        reminderId = record == nil ? reminder?.id : nil
        reminderTask = record == nil ? reminder?.task : nil

        let start: Snapshot
        if let record {
            start = Snapshot(
                category: record.category,
                title: record.title == record.categoryLabel ? "" : record.title,
                mileage: record.mileage.map(String.init) ?? "",
                cost: record.cost ?? "",
                shop: record.shop ?? "",
                notes: record.notes ?? "",
                servicedOn: Format.localDate(record.servicedOn) ?? .now,
                partCount: record.parts.count
            )
        } else {
            // A reminder with no service type is a custom task, so its name is the best description.
            start = Snapshot(
                category: reminder?.serviceCategory ?? "",
                title: reminder?.serviceCategory == nil ? (reminder?.task ?? "") : "",
                mileage: "", cost: "", shop: "", notes: "",
                servicedOn: .now,
                partCount: 0
            )
        }
        category = start.category
        title = start.title
        mileage = start.mileage
        cost = start.cost
        shop = start.shop
        notes = start.notes
        servicedOn = start.servicedOn
        parts = record?.parts.map(PartDraft.init(saved:)) ?? []
        initial = start
    }

    var isNewType: Bool { category == Self.newTypeValue }

    var canSave: Bool {
        guard !isSaving, !category.isEmpty else { return false }
        return !isNewType || !newType.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasChanges: Bool {
        let now = Snapshot(
            category: category, title: title, mileage: mileage, cost: cost, shop: shop,
            notes: notes, servicedOn: initial.servicedOn, partCount: parts.count
        )
        return now != initial || !newType.isEmpty
            || !Calendar.current.isDate(servicedOn, inSameDayAs: initial.servicedOn)
            || parts.contains { $0.savedId == nil && !$0.isBlank } || !newPhotos.isEmpty
    }

    func loadTypes() async {
        guard types.isEmpty else { return }
        typesError = nil
        do {
            types = try await APIClient.shared.request("service-types")
        } catch is CancellationError {
            return
        } catch {
            typesError = error.localizedDescription
        }
    }

    /// Returns true once the record is saved.
    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let body = ServiceBody(
            category: category,
            newType: isNewType ? newType : "",
            title: title,
            servicedOn: Format.isoDay(servicedOn),
            mileage: mileage,
            cost: cost,
            shop: shop,
            notes: notes,
            reminderId: reminderId,
            parts: PartsPayload.encode(parts, keepEmpty: isEditing),
            extraServices: extraServicesJSON
        )
        do {
            let savedId: String
            if let recordId {
                let _: Empty = try await APIClient.shared.request(
                    "vehicles/\(carId)/service/\(recordId)",
                    method: "PUT",
                    body: body
                )
                savedId = recordId
            } else {
                let created: Created = try await APIClient.shared.request(
                    "vehicles/\(carId)/service",
                    method: "POST",
                    body: body
                )
                savedId = created.id
            }
            // The record is saved by now, so a failed photo doesn't lose it.
            if let scannedPhoto {
                _ = await CarPhotos.upload(prepared: [scannedPhoto], carId: carId, to: .record(savedId))
            }
            if !newPhotos.isEmpty {
                let result = await CarPhotos.upload(newPhotos, carId: carId, to: .record(savedId))
                if result.failed > 0 {
                    photoProblem = "Saved, but \(result.failed) photo\(result.failed == 1 ? "" : "s") didn't upload."
                }
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private var extraServicesJSON: String? {
        let kept = extras.filter(\.keep).map(\.service)
        guard !kept.isEmpty, let data = try? JSONEncoder().encode(kept) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // Keeps what's already typed wherever the photo had nothing, and adds the
    // photo's parts after any already listed.
    func apply(_ scan: ScannedReceipt, photo: UploadPhoto) {
        func value(_ key: String) -> String? {
            guard let found = scan.values[key]?.trimmed, !found.isEmpty else { return nil }
            return found
        }
        if let found = value("category") { category = found }
        if let found = value("title") { title = found }
        if let found = value("servicedOn"), let date = Format.localDate(found) { servicedOn = date }
        if let found = value("mileage") { mileage = found }
        if let found = value("cost") { cost = found }
        if let found = value("shop") { shop = found }
        if let found = value("notes") { notes = found }
        parts.removeAll(where: \.isBlank)
        parts += scan.parts.map(PartDraft.init(scanned:))
        extras = scan.extras.map { ExtraDraft(service: $0) }
        scannedPhoto = photo
    }

    // Dropping an extra service moves its price back onto this record, so the
    // records still add up to the receipt total.
    func setKeep(_ keep: Bool, for id: UUID) {
        guard let index = extras.firstIndex(where: { $0.id == id }), extras[index].keep != keep else { return }
        let change = (Decimal(string: extras[index].service.cost) ?? 0) * (keep ? -1 : 1)
        if let current = Decimal(string: cost.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")) {
            cost = "\(max(0, current + change))"
        }
        extras[index].keep = keep
    }

    /// Returns true once the record is gone.
    func delete() async -> Bool {
        guard let recordId else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/service/\(recordId)",
                method: "DELETE"
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
