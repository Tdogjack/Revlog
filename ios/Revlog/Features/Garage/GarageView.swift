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
            let cars: [GarageCar] = try await APIClient.shared.request("vehicles")
            state = .loaded(cars)
            WidgetSync.update(cars)
        } catch is CancellationError {
            return
        } catch {
            // Keep showing the last good list if a refresh fails.
            if case .loaded = state { return }
            state = .failed(error.localizedDescription)
        }
    }
}

private enum GarageRoute: Hashable {
    case costs
}

struct GarageView: View {
    @State private var model = GarageModel()
    @State private var path = NavigationPath()
    @State private var addingCar = false
    @State private var onboarding = false
    @Environment(Session.self) private var session

    // Like the website, an empty garage starts with setup until it's finished or skipped.
    private var needsOnboarding: Bool {
        guard case .loaded(let cars) = model.state, cars.isEmpty, let me = session.me else { return false }
        return !OnboardingRecord.isDone(me.id)
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Garage")
                .themedScreen()
                .navigationDestination(for: CarRoute.self) { route in
                    CarDetailView(route: route, path: $path)
                }
                .navigationDestination(for: GarageRoute.self) { _ in CostsView() }
                .communityDestinations()
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if !model.cars.isEmpty {
                            Button("Costs", systemImage: "dollarsign.circle") { path.append(GarageRoute.costs) }
                        }
                        Button("Add car", systemImage: "plus") { addingCar = true }
                    }
                }
                .refreshable { await model.load() }
                .onChange(of: PushNotifications.shared.openCar, initial: true) { _, car in
                    guard let car else { return }
                    PushNotifications.shared.openCar = nil
                    path = NavigationPath()
                    if !car.isEmpty {
                        let name = model.cars.first { $0.id == car }.map { $0.nickname ?? $0.name } ?? "Car"
                        let photo = model.cars.first { $0.id == car }.flatMap { $0.photoThumbUrl ?? $0.photoUrl }
                        path.append(CarRoute(id: car, title: name, photo: photo))
                    }
                }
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
        // On the stack rather than the list, so opening a car straight away from a
        // widget or notification doesn't cancel the first load.
        .task { await model.load() }
        .onChange(of: needsOnboarding, initial: true) { _, needed in
            if needed { onboarding = true }
        }
        .fullScreenCover(isPresented: $onboarding) {
            OnboardingView { route in
                onboarding = false
                Task {
                    await model.load()
                    if let route { path.append(route) }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            GarageSkeleton()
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
            ThemedList(rows: .page) {
                Section {
                    ForEach(cars) { car in
                        Button {
                            path.append(CarRoute(id: car.id, title: car.nickname ?? car.name, photo: car.photoThumbUrl ?? car.photoUrl))
                        } label: {
                            CarCard(car: car)
                        }
                        .buttonStyle(.plain)
                        // Dragging needs sight, so VoiceOver gets the same moves as actions.
                        .accessibilityActions {
                            if let index = cars.firstIndex(where: { $0.id == car.id }) {
                                if index > 0 {
                                    Button("Move up") {
                                        Task { await model.move(from: IndexSet(integer: index), to: index - 1) }
                                    }
                                }
                                if index < cars.count - 1 {
                                    Button("Move down") {
                                        Task { await model.move(from: IndexSet(integer: index), to: index + 2) }
                                    }
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                    // Press and hold a card to drag it.
                    .onMove { source, destination in
                        Task { await model.move(from: source, to: destination) }
                    }
                } footer: {
                    if cars.count > 1 {
                        Text("Press and hold a car to drag it into a new spot. Favorites stay at the top.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                            .padding(.bottom, 24)
                    }
                }
                // A plain list draws a hairline under the section, which showed behind the tab bar.
                .listSectionSeparator(.hidden)
            }
            .listStyle(.plain)
        }
    }
}

// A car as a photo card, like the Expo app: the photo fills the card, with the
// name and odometer over a dark fade at the bottom.
private struct CarCard: View {
    let car: GarageCar

    // Only work that's due earns a badge; "not logged" waits on the car page.
    private var attention: GarageCar.Urgency? {
        guard let urgency = car.urgency, urgency.status == .overdue || urgency.status == .dueSoon else { return nil }
        return urgency
    }

    private var hasPhoto: Bool { car.photoUrl != nil }

    var body: some View {
        // The card is 4:3, but grows taller when large text needs the room.
        ZStack(alignment: .bottomLeading) {
            Color.clear.aspectRatio(4 / 3, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    if let attention { UrgencyPill(urgency: attention) }
                    Spacer()
                    if car.favorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(hasPhoto ? Color.amber : Color.accentColor)
                            .shadow(radius: 3)
                            .accessibilityLabel("Favorite")
                    }
                }
                .padding(14)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(car.nickname ?? car.name)
                        .font(.title.bold())
                        .lineLimit(2)
                    if car.nickname != nil {
                        Text(car.name)
                            .font(.subheadline)
                            .opacity(0.85)
                            .lineLimit(2)
                    }
                    OdometerView(miles: car.currentMileage)
                        .padding(.top, 2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(hasPhoto ? Color.white : Color.primary)
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                if hasPhoto {
                    CachedImage(url: car.photoThumbUrl ?? car.photoUrl) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Rectangle().fill(.quaternary)
                    }
                    LinearGradient(
                        stops: [.init(color: .black.opacity(0), location: 0.35), .init(color: .black.opacity(0.85), location: 1)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .overlay {
                            Image(systemName: "camera")
                                .font(.title)
                                .foregroundStyle(.tertiary)
                        }
                }
            }
        }
        .clipShape(.rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

private struct UrgencyPill: View {
    let urgency: GarageCar.Urgency

    var body: some View {
        let label = urgency.status.label
        Text(urgency.count > 0 ? "\(urgency.count) \(label.lowercased())" : label)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(urgency.status.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: .capsule)
            .environment(\.colorScheme, .dark)
    }
}

// Six number wheels, the last one lit, like a car's odometer.
struct OdometerView: View {
    let miles: Int

    var body: some View {
        OdometerWheels(miles: miles)
            // Six wheels past this size no longer fit across a card. Capped out
            // here so the wheels' scaled sizes see the cap too.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(miles.formatted()) miles")
    }
}

private struct OdometerWheels: View {
    let miles: Int
    // The wheels grow with the text inside them.
    @ScaledMetric(relativeTo: .title3) private var wheelWidth = 26
    @ScaledMetric(relativeTo: .title3) private var wheelHeight = 34

    var body: some View {
        let digits = Array(String(max(0, miles)).leftPad(to: 6))
        let firstReal = digits.firstIndex { $0 != "0" } ?? digits.count - 1
        HStack(spacing: 4) {
            ForEach(digits.indices, id: \.self) { index in
                let last = index == digits.count - 1
                Text(String(digits[index]))
                    .font(.system(.title3, design: .monospaced).weight(.medium))
                    .foregroundStyle(last ? Color.black : Color.white.opacity(index < firstReal ? 0.4 : 1))
                    .frame(width: wheelWidth, height: wheelHeight)
                    .background(
                        last ? AnyShapeStyle(Color.amber) : AnyShapeStyle(Color.white.opacity(0.14)),
                        in: .rect(cornerRadius: 6)
                    )
            }
            Text("mi")
                .font(.title3)
                .padding(.leading, 4)
        }
    }
}

private extension String {
    func leftPad(to length: Int) -> String {
        count >= length ? self : String(repeating: "0", count: length - count) + self
    }
}

// Two car cards in the garage's shape while the list loads.
private struct GarageSkeleton: View {
    var body: some View {
        ThemedList(rows: .page) {
            ForEach(0..<2, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.quaternary)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBlock(width: 180, height: 24)
                            SkeletonBlock(width: 110, height: 16)
                        }
                        .padding(16)
                    }
                    .skeleton()
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollDisabled(true)
    }
}
