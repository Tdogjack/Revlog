import Foundation
import Observation

// Field names match readVehicleFields in src/lib/vehicles.ts, plus the driving
// answers that pickAnswers reads when a car is added.
private nonisolated struct CarBody: Encodable {
    let year: String
    let make: String
    let model: String
    let trim: String
    let nickname: String
    let vin: String
    let currentMileage: String
    let builtMonth: String
    let builtYear: String
    let driving: String?
    let roads: String?
    let conditions: [String]?
    let caution: String?
}

private nonisolated struct PlanBody: Encodable {
    let year: String
    let make: String
    let model: String
    let driving: String
    let roads: String
    let conditions: [String]
    let caution: String
}

private nonisolated struct VinBody: Encodable {
    let vin: String
}

private nonisolated struct ConfirmBody: Encodable {
    let confirm: String
}

@Observable
final class CarFormModel {
    // Matches the "Not listed" choice: the name gets typed in instead.
    static let notListed = "__not-listed"

    let carId: String?
    let currentName: String

    private(set) var catalog: CarCatalog?
    private(set) var plan: PlanPreview?
    private(set) var isSaving = false
    private(set) var isLookingUp = false
    private(set) var errorMessage: String?
    private(set) var vinNote: String?
    private(set) var vinError: String?

    var year: String
    var make: String
    var model: String
    var trim: String
    var nickname: String
    var vin: String
    var currentMileage: String
    var builtMonth: String
    var builtYear: String
    var makeListed = true
    var modelListed = true
    var answers: DrivingAnswers?
    var photo: UploadPhoto?

    private let initialFields: [String]

    init(car: CarDetail? = nil) {
        carId = car?.id
        currentName = car.map { $0.nickname ?? $0.name } ?? ""
        let built = car?.builtOn?.split(separator: "-").map(String.init) ?? []
        let fields = [
            car.map { String($0.year) } ?? "",
            car?.make ?? "",
            car?.model ?? "",
            car?.trim ?? "",
            car?.nickname ?? "",
            car?.vin ?? "",
            car.map { String($0.currentMileage) } ?? "",
            built.count > 1 ? built[1] : "",
            built.first ?? "",
        ]
        year = fields[0]
        make = fields[1]
        model = fields[2]
        trim = fields[3]
        nickname = fields[4]
        vin = fields[5]
        currentMileage = fields[6]
        builtMonth = fields[7]
        builtYear = fields[8]
        initialFields = fields
    }

    var isNew: Bool { carId == nil }

    // Adding a car picks the make and model from lists; editing keeps plain
    // text, since older cars may not be listed.
    var makes: [CarCatalog.Make]? { isNew ? catalog?.makes : nil }
    var listedMake: CarCatalog.Make? { makes?.first { $0.name == make } }
    var pickedAnswers: DrivingAnswers? { answers ?? catalog?.defaults }

    var carChosen: Bool {
        isNew && !make.trimmed.isEmpty && !model.trimmed.isEmpty
    }

    var canSave: Bool {
        !isSaving && !year.trimmed.isEmpty && !make.trimmed.isEmpty && !model.trimmed.isEmpty
            && !currentMileage.trimmed.isEmpty
    }

    var hasChanges: Bool {
        [year, make, model, trim, nickname, vin, currentMileage, builtMonth, builtYear] != initialFields
            || photo != nil
    }

    // Changes whenever the plan should be fetched again.
    var planKey: String {
        guard carChosen, let answers = pickedAnswers else { return "" }
        return [year, make, model, answers.driving, answers.roads,
                answers.conditions.joined(separator: ","), answers.caution].joined(separator: "|")
    }

    func loadCatalog() async {
        guard isNew, catalog == nil else { return }
        catalog = try? await APIClient.shared.request("car-catalog")
    }

    func pickMake(_ value: String) {
        let listed = value != Self.notListed
        makeListed = listed
        modelListed = listed
        make = listed ? value : ""
        model = ""
    }

    func pickModel(_ value: String) {
        modelListed = value != Self.notListed
        model = modelListed ? value : ""
    }

    func useLists() {
        makeListed = true
        modelListed = true
        make = ""
        model = ""
    }

    // The plan comes from the server, which builds the same one again on save.
    func loadPlan() async {
        guard carChosen, let answers = pickedAnswers else {
            plan = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let body = PlanBody(
            year: year, make: make, model: model, driving: answers.driving,
            roads: answers.roads, conditions: answers.conditions, caution: answers.caution
        )
        do {
            plan = try await APIClient.shared.request("service-plan", method: "POST", body: body)
        } catch is CancellationError {
            return
        } catch {
            plan = nil
        }
    }

    func lookUpVin() async {
        isLookingUp = true
        vinNote = nil
        vinError = nil
        defer { isLookingUp = false }
        do {
            let car: DecodedVin = try await APIClient.shared.request("vin", method: "POST", body: VinBody(vin: vin))
            // Match what the VIN gave onto the lists, or keep it as typed names.
            let foundMake = makes?.first { $0.name.caseInsensitiveCompare(car.make) == .orderedSame }
            let foundModel = foundMake?.models.first { $0.caseInsensitiveCompare(car.model) == .orderedSame }
            makeListed = foundMake != nil
            modelListed = foundModel != nil
            if !car.year.isEmpty { year = car.year }
            if !car.trim.isEmpty { trim = car.trim }
            make = foundMake?.name ?? (car.make.isEmpty ? make : car.make)
            model = foundModel ?? (car.model.isEmpty ? model : car.model)
            let name = [car.year, car.make, car.model, car.trim].filter { !$0.isEmpty }.joined(separator: " ")
            vinNote = "Found a \(name). Check the details below."
        } catch {
            vinError = error.localizedDescription
        }
    }

    /// Returns the car's id once saved.
    func save() async -> String? {
        guard canSave else { return nil }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        // Driving answers only matter when the plan follows the make's schedule.
        let answers = isNew && plan?.source == "make" ? pickedAnswers : nil
        let body = CarBody(
            year: year, make: make, model: model, trim: trim, nickname: nickname, vin: vin,
            currentMileage: currentMileage, builtMonth: builtMonth, builtYear: builtYear,
            driving: answers?.driving, roads: answers?.roads,
            conditions: answers?.conditions, caution: answers?.caution
        )
        do {
            if let carId {
                let _: Empty = try await APIClient.shared.request("vehicles/\(carId)", method: "PUT", body: body)
                return carId
            }
            let created: Created = try await APIClient.shared.request("vehicles", method: "POST", body: body)
            // The car is saved by now, so a failed photo doesn't lose it.
            if let photo {
                do {
                    let _: Empty = try await APIClient.shared.upload("vehicles/\(created.id)/photo", photo: photo)
                } catch {
                    errorMessage = "Car added, but the photo didn't upload. Add it from the car's page."
                }
            }
            return created.id
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Returns true once the car is gone.
    func delete(confirm: String) async -> Bool {
        guard let carId else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)",
                method: "DELETE",
                body: ConfirmBody(confirm: confirm)
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
