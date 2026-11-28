import Foundation
import Observation

struct PartDraft: Identifiable {
    let id = UUID()
    var name = ""
    var quantity = "1"
    // Per item; the server multiplies by quantity for the total.
    var price = ""
    var url = ""
    var trackPrice = false

    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
            && url.trimmingCharacters(in: .whitespaces).isEmpty
            && price.trimmingCharacters(in: .whitespaces).isEmpty
    }

    fileprivate var body: PartBody {
        PartBody(name: name, url: url, quantity: quantity, price: price, trackPrice: trackPrice && !url.isEmpty)
    }
}

private nonisolated struct PartBody: Encodable {
    let name: String
    let url: String
    let quantity: String
    let price: String
    let trackPrice: Bool
}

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
}

@Observable
final class ServiceFormModel {
    // Matches NEW_TYPE on the server: the choice that names a new service type.
    static let newTypeValue = "__new"

    let currentMileage: Int
    let reminderTask: String?

    private(set) var types: [ServiceType] = []
    private(set) var typesError: String?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var category: String
    var newType = ""
    var title: String
    var servicedOn = Date.now
    var mileage = ""
    var cost = ""
    var shop = ""
    var notes = ""
    var parts: [PartDraft] = []

    private let carId: String
    private let reminderId: String?
    private let initialCategory: String
    private let initialTitle: String

    init(carId: String, currentMileage: Int, reminder: CarReminder?) {
        self.carId = carId
        self.currentMileage = currentMileage
        reminderId = reminder?.id
        reminderTask = reminder?.task
        let startCategory = reminder?.serviceCategory ?? ""
        // A reminder with no service type is a custom task, so its name is the best description.
        let startTitle = reminder?.serviceCategory == nil ? (reminder?.task ?? "") : ""
        category = startCategory
        title = startTitle
        initialCategory = startCategory
        initialTitle = startTitle
    }

    var isNewType: Bool { category == Self.newTypeValue }

    var canSave: Bool {
        guard !isSaving, !category.isEmpty else { return false }
        return !isNewType || !newType.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasChanges: Bool {
        category != initialCategory || title != initialTitle || !newType.isEmpty
            || !mileage.isEmpty || !cost.isEmpty || !shop.isEmpty || !notes.isEmpty
            || parts.contains { !$0.isBlank }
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

        let filled = parts.filter { !$0.isBlank }.map(\.body)
        let partsJSON = filled.isEmpty
            ? nil
            : (try? JSONEncoder().encode(filled)).flatMap { String(data: $0, encoding: .utf8) }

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
            parts: partsJSON
        )
        do {
            let _: Created = try await APIClient.shared.request(
                "vehicles/\(carId)/service",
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
