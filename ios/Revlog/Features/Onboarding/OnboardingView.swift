import PhotosUI
import SwiftUI

// First-run setup for an empty garage, like the website's /welcome: what
// they're here for, their first car, a photo, and where to start logging.
// Remembered per account on this phone, so finishing or skipping it once is enough.
enum OnboardingRecord {
    private static func key(_ accountId: String) -> String { "onboarded.\(accountId)" }

    static func isDone(_ accountId: String) -> Bool {
        UserDefaults.standard.bool(forKey: key(accountId))
    }

    static func markDone(_ accountId: String) {
        UserDefaults.standard.set(true, forKey: key(accountId))
    }
}

enum OnboardingGoal: String, CaseIterable, Identifiable {
    case maintenance, mods, spending, records, share

    var id: Self { self }

    var title: String {
        switch self {
        case .maintenance: "Keep up with maintenance"
        case .mods: "Track my mods"
        case .spending: "Know what I spend"
        case .records: "Keep a record for resale"
        case .share: "Share my build"
        }
    }

    var hint: String {
        switch self {
        case .maintenance: "Reminders before a service is due"
        case .mods: "Every part, when it went on"
        case .spending: "Parts and service, added up"
        case .records: "A full history for the next owner"
        case .share: "Post it to the Revlog community"
        }
    }

    var systemImage: String {
        switch self {
        case .maintenance: "wrench.and.screwdriver"
        case .mods: "bolt"
        case .spending: "dollarsign.circle"
        case .records: "doc.text"
        case .share: "square.and.arrow.up"
        }
    }

    // What each goal would do first. Sharing leads only when it's the one thing
    // picked: a build reads better once something is logged.
    var starts: [CarStart] {
        switch self {
        case .maintenance: [.service, .importHistory, .mod]
        case .mods, .spending: [.mod, .service, .importHistory]
        case .records: [.importHistory, .service, .mod]
        case .share: [.build]
        }
    }
}

extension CarStart {
    var title: String {
        switch self {
        case .service: "Log a service"
        case .mod: "Log a mod"
        case .importHistory: "Bring in past records"
        case .build: "Post my build"
        }
    }

    var hint: String {
        switch self {
        case .service: "An oil change, brakes, anything done to it"
        case .mod: "A part you've put on, and what it cost"
        case .importHistory: "From a spreadsheet or a stack of receipts"
        case .build: "Share it with the Revlog community"
        }
    }

    var systemImage: String {
        switch self {
        case .service: "wrench.and.screwdriver"
        case .mod: "bolt"
        case .importHistory: "square.and.arrow.down"
        case .build: "square.and.arrow.up"
        }
    }

    // Picks are read in the order they're listed, then the maintenance order fills in the rest.
    static func order(for goals: Set<OnboardingGoal>) -> [CarStart] {
        let picked = OnboardingGoal.allCases.filter(goals.contains)
        let keys = (picked.isEmpty ? [.maintenance] : picked).flatMap(\.starts) + OnboardingGoal.maintenance.starts
        var seen = Set<CarStart>()
        return keys.filter { seen.insert($0).inserted }
    }
}

// The first car once it's saved, for the photo and summary steps.
private struct StarterCar {
    let id: String
    let name: String
    let mileage: Int
    let reminders: Int
    var photoUrl: URL?
}

struct OnboardingView: View {
    // Gets the car to open, with what to start on, or nil to land on the garage.
    let onFinish: (CarRoute?) -> Void

    private enum Step: Int, CaseIterable {
        case hello, goal, car, photo, ready, start
    }

    @Environment(Session.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.hello
    @State private var forward = true
    @State private var goals = Set<OnboardingGoal>()
    @State private var car: StarterCar?
    @State private var photo: Image?
    @State private var addingCar = false
    @State private var loadingCar = false
    @State private var carError: String?
    @State private var confirmingSkip = false

    private var canUpload: Bool { session.me?.emailVerified ?? false }

    // Before the car is saved, stepping back is free. After, the car exists,
    // so going back to its step would add a second one.
    private var back: Step? {
        switch step {
        case .goal: .hello
        case .car: .goal
        case .start: .ready
        default: nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch step {
                case .hello: hello
                case .goal: goalStep
                case .car: carStep
                case .photo: photoStep
                case .ready: readyStep
                case .start: startStep
                }
            }
            .id(step)
            .transition(stepTransition)
        }
        .background(Color.page)
        .sensoryFeedback(.selection, trigger: step)
        .sheet(isPresented: $addingCar) {
            CarFormView(canUpload: canUpload) { id in
                if let id { Task { await carSaved(id) } }
            }
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        withAnimation(.snappy) { step = next }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Group {
                if let back {
                    Button("Back", systemImage: "chevron.left") { go(back) }
                        .labelStyle(.iconOnly)
                        .font(.title3.weight(.semibold))
                } else {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 44, height: 44)

            progress

            Group {
                if car == nil {
                    Button("Skip") { confirmingSkip = true }
                        .foregroundStyle(.secondary)
                        .confirmationDialog("Skip setup?", isPresented: $confirmingSkip, titleVisibility: .visible) {
                            Button("Skip setup") { skip() }
                            Button("Keep going", role: .cancel) {}
                        } message: {
                            Text("You can add your car from the garage anytime.")
                        }
                }
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    // Six segments, lit as each step is reached.
    private var progress: some View {
        HStack(spacing: 4) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule()
                    .fill(s.rawValue <= step.rawValue ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(height: 5)
            }
        }
        .animation(.easeOut(duration: 0.3), value: step)
        .accessibilityElement()
        .accessibilityLabel("Setup progress")
        .accessibilityValue("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    // MARK: - Steps

    private var hello: some View {
        StepLayout(
            title: "Your car's whole history, in one place",
            message: "Log every service and mod as it happens. Revlog keeps the timeline and tells you what's due next."
        ) {
            SampleBuildCard()
                .accessibilityHidden(true)
        } actions: {
            PrimaryButton("Set up my garage") { go(.goal) }
        }
    }

    private var goalStep: some View {
        StepLayout(
            title: "What do you want to use Revlog for?",
            message: "Pick as many as you like. We'll suggest where to start."
        ) {
            VStack(spacing: 12) {
                ForEach(OnboardingGoal.allCases) { goal in
                    GoalRow(goal: goal, isOn: goals.contains(goal)) {
                        if goals.contains(goal) { goals.remove(goal) } else { goals.insert(goal) }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: goals)
        } actions: {
            PrimaryButton("Continue") { go(.car) }
        }
    }

    private var carStep: some View {
        StepLayout(
            title: "Which car is first?",
            message: "Add its year, make, model, and mileage. Revlog sets up its service reminders from the usual schedule. You can add the rest of your garage later."
        ) {
            VStack(spacing: 16) {
                Image(systemName: "car.side")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(.tint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .background(Color.panel, in: .rect(cornerRadius: 24))
                    .accessibilityHidden(true)
                if let carError {
                    Label(carError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }
        } actions: {
            PrimaryButton(loadingCar ? "Saving…" : "Add my car", disabled: loadingCar) {
                carError = nil
                addingCar = true
            }
        }
    }

    @ViewBuilder
    private var photoStep: some View {
        if let car {
            PhotoStep(car: car, canUpload: canUpload) { image in
                photo = image
                go(.ready)
            }
        }
    }

    @ViewBuilder
    private var readyStep: some View {
        if let car {
            StepLayout(
                title: "Your garage is ready",
                message: car.reminders > 0
                    ? "We set up \(car.reminders) service reminders from the usual schedule. Adjust them anytime from the car's reminders."
                    : "Everything you log from here builds this car's timeline."
            ) {
                CarFrame(car: car, photo: photo)
            } actions: {
                PrimaryButton("Log my first entry") { go(.start) }
            }
        }
    }

    @ViewBuilder
    private var startStep: some View {
        if let car {
            let starts = CarStart.order(for: goals)
            let first = starts[0]
            StepLayout(
                title: "Where do you want to start?",
                message: canUpload
                    ? "Logging something with a receipt? Both forms can read a photo of it and fill in the details."
                    : "Start with whatever's freshest. You can fill in older history anytime."
            ) {
                VStack(spacing: 12) {
                    ForEach(starts.dropFirst(), id: \.self) { start in
                        Button { finish(car, start: start) } label: {
                            OptionRow(systemImage: start.systemImage, title: start.title, hint: start.hint) {
                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            } actions: {
                VStack(spacing: 4) {
                    PrimaryButton(first.title) { finish(car, start: first) }
                    Button("Go to my garage") { finish(car, start: nil) }
                        .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: - Actions

    private func carSaved(_ id: String) async {
        loadingCar = true
        defer { loadingCar = false }
        if let accountId = session.me?.id { OnboardingRecord.markDone(accountId) }
        do {
            let detail: CarDetail = try await APIClient.shared.request("vehicles/\(id)")
            car = StarterCar(
                id: detail.id,
                name: detail.nickname ?? detail.name,
                mileage: detail.currentMileage,
                reminders: detail.reminders.count,
                photoUrl: detail.photoUrl
            )
            // A photo picked in the car form already covers the next step.
            go(detail.photoUrl == nil ? .photo : .ready)
        } catch {
            // The car is saved either way, so the garage can take it from here.
            carError = "Your car was added, but it couldn't be loaded. You'll find it in your garage."
            onFinish(CarRoute(id: id, title: "Car"))
        }
    }

    private func skip() {
        if let accountId = session.me?.id { OnboardingRecord.markDone(accountId) }
        onFinish(nil)
    }

    private func finish(_ car: StarterCar, start: CarStart?) {
        onFinish(CarRoute(id: car.id, title: car.name, start: start))
    }
}

// MARK: - Layout

// A step's heading and content scroll; its buttons stay pinned to the bottom.
private struct StepLayout<Content: View, Actions: View>: View {
    let title: String
    let message: String
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            actions
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(Color.page)
        }
    }
}

private struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    init(_ title: String, disabled: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(disabled)
    }
}

// An icon tile, a title and hint, and something trailing, on a panel.
private struct OptionRow<Trailing: View>: View {
    let systemImage: String
    let title: String
    let hint: String
    var highlighted = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(width: 44, height: 44)
                .background(.quaternary, in: .rect(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(hint).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 68)
        .background(Color.panel, in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)
        }
        .contentShape(.rect(cornerRadius: 16))
    }
}

private struct GoalRow: View {
    let goal: OnboardingGoal
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            OptionRow(systemImage: goal.systemImage, title: goal.title, hint: goal.hint, highlighted: isOn) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Cards

// A sample of what a logged car looks like, so a new owner sees what they're building.
private struct SampleBuildCard: View {
    private struct Entry: Identifiable {
        let label: String
        let meta: String
        let isMod: Bool
        var id: String { label }
    }

    private let entries = [
        Entry(label: "Oil and filter change", meta: "47,900 mi", isMod: false),
        Entry(label: "Cold air intake", meta: "$329", isMod: true),
        Entry(label: "Front brake pads", meta: "45,120 mi", isMod: false),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("2019 Honda Civic Si")
                .font(.title3.bold())
            Divider()
            HStack(alignment: .top) {
                stat("Odometer", value: "48,210", unit: "mi")
                stat("Reminders", value: "6")
                stat("Spent", value: "$3,480")
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                ForEach(entries) { entry in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(entry.isMod ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.blue))
                            .frame(width: 8, height: 8)
                        Text(entry.label)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(entry.meta)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(20)
        .background(Color.panel, in: .rect(cornerRadius: 24))
    }

    private func stat(_ label: String, value: String, unit: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.title3.weight(.semibold).monospacedDigit())
                if let unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// The saved car: its photo (or a placeholder), name, reminders, and odometer.
private struct CarFrame: View {
    let car: StarterCar
    let photo: Image?

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if let photo {
                        photo.resizable().scaledToFill()
                    } else if let url = car.photoUrl {
                        CachedImage(url: url) { $0.resizable().scaledToFill() } placeholder: {
                            Rectangle().fill(.quaternary)
                        }
                    } else {
                        Rectangle().fill(.quaternary).overlay {
                            Image(systemName: "car.side")
                                .font(.system(size: 48, weight: .light))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .clipped()
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(car.name).font(.title3.bold())
                    Text(car.reminders > 0 ? "\(car.reminders) service reminders set up" : "Ready for its first entry")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(car.mileage.formatted()).font(.title3.weight(.semibold).monospacedDigit())
                    Text("mi").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .background(Color.panel)
        .clipShape(.rect(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Photo

private struct PhotoStep: View {
    let car: StarterCar
    let canUpload: Bool
    let onDone: (Image?) -> Void

    @State private var item: PhotosPickerItem?
    @State private var picked: UploadPhoto?
    @State private var preview: Image?
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        StepLayout(title: "Add a photo of it", message: "It leads your car's page and the build you share.") {
            VStack(alignment: .leading, spacing: 12) {
                CarFrame(car: car, photo: preview)
                if !canUpload {
                    Label("Confirm your email to add photos. Resend the link from Account.", systemImage: "envelope")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
        } actions: {
            VStack(spacing: 8) {
                if !canUpload {
                    PrimaryButton("Continue") { onDone(nil) }
                } else if picked != nil {
                    PrimaryButton(saving ? "Uploading…" : "Use this photo", disabled: saving) {
                        Task { await save() }
                    }
                    if !saving {
                        PhotosPicker("Choose a different photo", selection: $item, matching: .images)
                            .frame(minHeight: 44)
                    }
                } else {
                    PhotosPicker(selection: $item, matching: .images) {
                        Label("Choose a photo", systemImage: "camera")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                if canUpload, !saving {
                    Button("Skip for now") { onDone(nil) }
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                }
            }
        }
        .onChange(of: item) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        error = nil
        do {
            guard let photo = try await PhotoEditor.prepare(item, done: "Use photo") else { return }
            picked = photo
            preview = UIImage(data: photo.data).map(Image.init(uiImage:))
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard let picked else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let _: Empty = try await APIClient.shared.upload("vehicles/\(car.id)/photo", photo: picked)
            onDone(preview)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
