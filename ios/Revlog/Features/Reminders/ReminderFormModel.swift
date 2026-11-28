import Foundation
import Observation

// Field names match readReminderFields in src/lib/reminder-forms.ts.
private nonisolated struct ReminderBody: Encodable {
    let category: String
    let newType: String
    let task: String
    let intervalMiles: String
    let intervalMonths: String
    let lastDoneOn: String
    let lastDoneMileage: String
    let today: String
}

@Observable
final class ReminderFormModel {
    let reminder: CarReminder?

    private(set) var types: [ServiceType] = []
    private(set) var typesError: String?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var category: String {
        didSet { fillInterval(for: category) }
    }
    var newType = ""
    var task: String
    var intervalMiles: String
    var intervalMonths: String
    var addLastDone = false
    var lastDoneOn = Date.now
    var lastDoneMileage = ""

    private let carId: String
    private let intervals: [String: ReminderInterval]

    init(carId: String, reminder: CarReminder?, intervals: [String: ReminderInterval]) {
        self.carId = carId
        self.reminder = reminder
        self.intervals = intervals
        category = reminder?.serviceCategory ?? ""
        task = reminder?.task ?? ""
        intervalMiles = reminder?.intervalMiles.map(String.init) ?? ""
        intervalMonths = reminder?.intervalMonths.map(String.init) ?? ""
    }

    var isEditing: Bool { reminder != nil }
    var isNewType: Bool { category == ServiceFormModel.newTypeValue }

    var canSave: Bool {
        guard !isSaving, !category.isEmpty else { return false }
        return !isNewType || !newType.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var hasChanges: Bool {
        category != (reminder?.serviceCategory ?? "") || !newType.isEmpty
            || task != (reminder?.task ?? "")
            || intervalMiles != (reminder?.intervalMiles.map(String.init) ?? "")
            || intervalMonths != (reminder?.intervalMonths.map(String.init) ?? "")
            || addLastDone
    }

    // Common intervals fill in when a service is picked; other types keep what's typed.
    private func fillInterval(for category: String) {
        guard let usual = intervals[category] else { return }
        intervalMiles = usual.intervalMiles.map(String.init) ?? ""
        intervalMonths = usual.intervalMonths.map(String.init) ?? ""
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

    func save() async -> Bool {
        guard canSave else { return false }
        let body = ReminderBody(
            category: category,
            newType: isNewType ? newType : "",
            task: task,
            intervalMiles: intervalMiles,
            intervalMonths: intervalMonths,
            lastDoneOn: addLastDone ? Format.isoDay(lastDoneOn) : "",
            lastDoneMileage: addLastDone ? lastDoneMileage : "",
            today: Format.isoDay(.now)
        )
        let path = "vehicles/\(carId)/reminders"
        return await run {
            if let reminder {
                let _: Empty = try await APIClient.shared.request("\(path)/\(reminder.id)", method: "PUT", body: body)
            } else {
                let _: Empty = try await APIClient.shared.request(path, method: "POST", body: body)
            }
        }
    }

    func delete() async -> Bool {
        guard let reminder else { return false }
        return await run {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/reminders/\(reminder.id)",
                method: "DELETE"
            )
        }
    }

    func markNeverDone() async -> Bool {
        guard let reminder else { return false }
        return await run {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/reminders/\(reminder.id)/never-done",
                method: "POST",
                body: Empty()
            )
        }
    }

    private func run(_ work: () async throws -> Void) async -> Bool {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await work()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
