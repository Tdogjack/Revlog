import Foundation
import Observation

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

    private(set) var options: ModOptions?
    private(set) var optionsError: String?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var part = ""
    var brand = ""
    var category = ""
    var status: ModStatus = .installed
    var cost = ""
    var installedOn = Date.now
    var installedMileage = ""
    var notes = ""
    var parts: [PartDraft] = []

    private let carId: String

    init(carId: String, currentMileage: Int) {
        self.carId = carId
        self.currentMileage = currentMileage
    }

    var isPlanned: Bool { status == .planned }

    var canSave: Bool {
        !isSaving && !category.isEmpty && !part.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasChanges: Bool {
        !part.isEmpty || !brand.isEmpty || !cost.isEmpty || !installedMileage.isEmpty
            || !notes.isEmpty || status != .installed || parts.contains { !$0.isBlank }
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
            parts: PartsPayload.encode(parts)
        )
        do {
            let _: Created = try await APIClient.shared.request(
                "vehicles/\(carId)/mods",
                method: "POST",
                body: body
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
