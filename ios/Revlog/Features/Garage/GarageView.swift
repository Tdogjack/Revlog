import SwiftUI

@Observable
final class GarageModel {
    enum State {
        case loading
        case loaded([GarageCar])
        case failed(String)
    }

    private(set) var state: State = .loading

    var cars: [GarageCar] {
        if case .loaded(let cars) = state { cars } else { [] }
    }

    // Puts the cars in the order they were dragged into. Favorites stay above the rest.
    func move(from source: IndexSet, to destination: Int) async {
        struct Body: Encodable { let order: [String] }
        var reordered = cars
        reordered.move(fromOffsets: source, toOffset: destination)
        state = .loaded(reordered)
        let _: Empty? = try? await APIClient.shared.request("vehicles/order", method: "PUT", body: Body(order: reordered.map(\.id)))
        await load()
    }

    func load() async {
        do {
            state = .loaded(try await APIClient.shared.request("vehicles"))
        } catch is CancellationError {
            return
        } catch {
            // Keep showing the last good list if a refresh fails.
            if case .loaded = state { return }
            state = .failed(error.localizedDescription)
        }
    }
}

struct GarageView: View {
    @State private var model = GarageModel()
    @State private var path = NavigationPath()
    @State private var addingCar = false
    @Environment(Session.self) private var session

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Garage")
                .navigationDestination(for: CarRoute.self) { route in
                    CarDetailView(route: route, path: $path)
                }
                .communityDestinations()
                .toolbar {
                    if model.cars.count > 1 {
                        ToolbarItem(placement: .topBarLeading) { EditButton() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add car", systemImage: "plus") { addingCar = true }
                    }
                }
                .task { await model.load() }
                .refreshable { await model.load() }
                .sheet(isPresented: $addingCar) {
                    CarFormView(canUpload: session.me?.emailVerified ?? false) { id in
                        Task {
                            await model.load()
                            if let id, let car = model.cars.first(where: { $0.id == id }) {
                                path.append(CarRoute(id: id, title: car.nickname ?? car.name))
                            }
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't load your garage", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await model.load() } }
            }
        case .loaded(let cars) where cars.isEmpty:
            ContentUnavailableView {
                Label("No cars yet", systemImage: "car")
            } description: {
                Text("Add your car to track its service, reminders, and build.")
            } actions: {
                Button("Add car") { addingCar = true }
                    .buttonStyle(.borderedProminent)
            }
        case .loaded(let cars):
            List {
                ForEach(cars) { car in
                    NavigationLink(value: CarRoute(id: car.id, title: car.nickname ?? car.name)) {
                        CarRow(car: car)
                    }
                }
                .onMove { source, destination in
                    Task { await model.move(from: source, to: destination) }
                }
            }
        }
    }
}

private struct CarRow: View {
    let car: GarageCar

    var body: some View {
        HStack(spacing: 12) {
            CachedImage(url: car.photoThumbUrl ?? car.photoUrl) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "car.fill").foregroundStyle(.secondary)
            }
            .frame(width: 64, height: 48)
            .background(.quaternary)
            .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(car.nickname ?? car.name)
                    .font(.headline)
                if car.nickname != nil {
                    Text(car.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("\(car.currentMileage.formatted()) mi")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if let urgency = car.urgency, urgency.status != .ok {
                StatusBadge(status: urgency.status)
            }
            if car.favorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(.yellow)
                    .accessibilityLabel("Favorite")
            }
        }
    }
}
