import SwiftUI

struct CarRoute: Hashable {
    let id: String
    // Shown while the car loads, from what the garage list already has.
    let title: String
}

@Observable
final class CarDetailModel {
    enum State {
        case loading
        case loaded(CarDetail)
        case failed(String)
    }

    private(set) var state: State = .loading
    private let carId: String

    var car: CarDetail? {
        if case .loaded(let car) = state { car } else { nil }
    }

    init(carId: String) {
        self.carId = carId
    }

    func load() async {
        do {
            state = .loaded(try await APIClient.shared.request("vehicles/\(carId)"))
        } catch is CancellationError {
            return
        } catch {
            if case .loaded = state { return }
            state = .failed(error.localizedDescription)
        }
    }
}

// Which form the car's sheet is showing.
private enum CarSheet: Identifiable {
    case logService(currentMileage: Int, reminder: CarReminder?)
    case addMod(currentMileage: Int)

    var id: String {
        switch self {
        case .logService(_, let reminder): "service-\(reminder?.id ?? "new")"
        case .addMod: "mod"
        }
    }
}

struct CarDetailView: View {
    let route: CarRoute
    @State private var model: CarDetailModel
    @State private var sheet: CarSheet?
    @State private var savedCount = 0

    init(route: CarRoute) {
        self.route = route
        _model = State(initialValue: CarDetailModel(carId: route.id))
    }

    var body: some View {
        content
            .navigationTitle(route.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let car = model.car {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Add", systemImage: "plus") {
                            Button("Log service", systemImage: "wrench.and.screwdriver") {
                                logService(for: car)
                            }
                            Button("Add mod", systemImage: "bolt") {
                                sheet = .addMod(currentMileage: car.currentMileage)
                            }
                        }
                    }
                }
            }
            .task { await model.load() }
            .refreshable { await model.load() }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .logService(let currentMileage, let reminder):
                    ServiceFormView(carId: route.id, currentMileage: currentMileage, reminder: reminder) {
                        didSave()
                    }
                case .addMod(let currentMileage):
                    ModFormView(carId: route.id, currentMileage: currentMileage) {
                        didSave()
                    }
                }
            }
            .sensoryFeedback(.success, trigger: savedCount)
    }

    private func logService(for car: CarDetail, reminder: CarReminder? = nil) {
        sheet = .logService(currentMileage: car.currentMileage, reminder: reminder)
    }

    private func didSave() {
        savedCount += 1
        Task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't load this car", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await model.load() } }
            }
        case .loaded(let car):
            List {
                CarHeader(car: car)
                if let timeline = car.timeline, timeline.line.count > 1 {
                    Section("Mileage") {
                        MileageChart(timeline: timeline)
                    }
                }
                RemindersSection(reminders: car.reminders) { reminder in
                    logService(for: car, reminder: reminder)
                }
                BuildSection(mods: car.mods)
                ServiceLogSection(records: car.records)
                if !car.photos.isEmpty {
                    Section("Photos") {
                        PhotoGrid(photos: car.photos)
                    }
                }
            }
        }
    }
}

private struct CarHeader: View {
    let car: CarDetail

    var body: some View {
        Section {
            if let url = car.photoUrl {
                Color.clear
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        CachedImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Rectangle().fill(.quaternary)
                        }
                    }
                    .clipped()
                    .listRowInsets(EdgeInsets())
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(car.nickname ?? car.name)
                    .font(.title2.bold())
                if car.nickname != nil {
                    Text(car.name).foregroundStyle(.secondary)
                }
                Text(Format.miles(car.currentMileage))
                    .font(.headline.monospacedDigit())
                if !facts.isEmpty {
                    Text(facts.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var facts: [String] {
        [car.vin.map { "VIN \($0)" }, builtText].compactMap { $0 }
    }

    private var builtText: String? {
        car.builtOn.flatMap(Format.monthYear).map { "Built \($0)" }
    }
}
