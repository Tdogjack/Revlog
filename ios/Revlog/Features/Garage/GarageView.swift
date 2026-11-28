import SwiftUI

@Observable
final class GarageModel {
    enum State {
        case loading
        case loaded([GarageCar])
        case failed(String)
    }

    private(set) var state: State = .loading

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

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Garage")
                .navigationDestination(for: CarRoute.self) { route in
                    CarDetailView(route: route)
                }
                .task { await model.load() }
                .refreshable { await model.load() }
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
            ContentUnavailableView(
                "No cars yet",
                systemImage: "car",
                description: Text("Cars you add show up here.")
            )
        case .loaded(let cars):
            List(cars) { car in
                NavigationLink(value: CarRoute(id: car.id, title: car.nickname ?? car.name)) {
                    CarRow(car: car)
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
