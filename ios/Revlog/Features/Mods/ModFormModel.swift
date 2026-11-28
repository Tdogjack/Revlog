import Foundation
import Observation
import PhotosUI
import SwiftUI

// Field names match readModFields in src/lib/mod-log.ts.
private nonisolated struct ModBody: Encodable {
    let part: String
    let brand: String
    let category: String
    let status: String
    let cost: String
    let installedOn: String
    let installedMileage: String
    let notes: String
    // A JSON string of parts. Left out when there are none.
    let parts: String?
}

@Observable
final class ModFormModel {
    let currentMileage: Int
    let isEditing: Bool

    private(set) var options: ModOptions?
    private(set) var optionsError: String?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var part: String
    var brand: String
    var category: String
    var status: ModStatus
    var cost: String
    var installedOn: Date
    var installedMileage: String
    var notes: String
    var parts: [PartDraft]
    var newPhotos: [PhotosPickerItem] = []
    private var scannedPhoto: UploadPhoto?
    private(set) var photoProblem: String?

    let carId: String
    private let modId: String?
    private let initial: Snapshot

    private struct Snapshot: Equatable {
        var part, brand, category, cost, installedMileage, notes: String
        var status: ModStatus
        var partCount: Int
    }

    init(carId: String, currentMileage: Int, mod: CarMod? = nil) {
        self.carId = carId
        self.currentMileage = currentMileage
        modId = mod?.id
        isEditing = mod != nil
        let start = Snapshot(
            part: mod?.part ?? "",
            brand: mod?.brand ?? "",
            category: mod?.category ?? "",
            cost: mod?.cost ?? "",
            installedMileage: mod?.installedMileage.map(String.init) ?? "",
            notes: mod?.notes ?? "",
            status: mod?.status ?? .installed,
            partCount: mod?.parts.count ?? 0
        )
        part = start.part
        brand = start.brand
        category = start.category
        cost = start.cost
        installedMileage = start.installedMileage
        notes = start.notes
        status = start.status
        installedOn = mod?.installedOn.flatMap { Format.localDate($0) } ?? .now
        parts = mod?.parts.map(PartDraft.init(saved:)) ?? []
        initial = start
    }

    var isPlanned: Bool { status == .planned }

    var canSave: Bool {
        !isSaving && !category.isEmpty && !part.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasChanges: Bool {
        let now = Snapshot(
            part: part, brand: brand, category: initial.category, cost: cost,
            installedMileage: installedMileage, notes: notes, status: status, partCount: parts.count
        )
        return now != initial || (isEditing && category != initial.category)
            || parts.contains { $0.savedId == nil && !$0.isBlank } || !newPhotos.isEmpty
    }

    func loadOptions() async {
        guard options == nil else { return }
        optionsError = nil
        do {
            let loaded: ModOptions = try await APIClient.shared.request("mod-options")
            options = loaded
            // Same starting category as the website and the Expo app.
            if category.isEmpty {
                category = loaded.categories.first { $0.value == "engine" }?.value
                    ?? loaded.categories.first?.value ?? ""
            }
        } catch is CancellationError {
            return
        } catch {
            optionsError = error.localizedDescription
        }
    }

    /// Returns true once the mod is saved.
    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let body = ModBody(
            part: part,
            brand: brand,
            category: category,
            status: status.rawValue,
            cost: cost,
            // The server drops these for planned mods anyway.
            installedOn: isPlanned ? "" : Format.isoDay(installedOn),
            installedMileage: isPlanned ? "" : installedMileage,
            notes: notes,
            parts: PartsPayload.encode(parts, keepEmpty: isEditing)
        )
        do {
            let savedId: String
            if let modId {
                let _: Empty = try await APIClient.shared.request(
                    "vehicles/\(carId)/mods/\(modId)",
                    method: "PUT",
                    body: body
                )
                savedId = modId
            } else {
                let created: Created = try await APIClient.shared.request(
                    "vehicles/\(carId)/mods",
                    method: "POST",
                    body: body
                )
                savedId = created.id
            }
            // The mod is saved by now, so a failed photo doesn't lose it.
            if let scannedPhoto {
                _ = await CarPhotos.upload(prepared: [scannedPhoto], carId: carId, to: .mod(savedId))
            }
            if !newPhotos.isEmpty {
                let result = await CarPhotos.upload(newPhotos, carId: carId, to: .mod(savedId))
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

    // Keeps what's already typed wherever the photo had nothing.
    func apply(_ scan: ScannedMod, photo: UploadPhoto) {
        func value(_ key: String) -> String? {
            guard let found = scan.values[key]?.trimmed, !found.isEmpty else { return nil }
            return found
        }
        if let found = value("part") { part = found }
        if let found = value("brand") { brand = found }
        if let found = value("category") { category = found }
        if let found = value("status"), let picked = ModStatus(rawValue: found) { status = picked }
        if let found = value("cost") { cost = found }
        if let found = value("installedOn"), let date = Format.localDate(found) { installedOn = date }
        if let found = value("installedMileage") { installedMileage = found }
        if let found = value("notes") { notes = found }
        parts.removeAll(where: \.isBlank)
        parts += scan.parts.map(PartDraft.init(scanned:))
        scannedPhoto = photo
    }

    /// Returns true once the mod is gone.
    func delete() async -> Bool {
        guard let modId else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/mods/\(modId)",
                method: "DELETE"
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
