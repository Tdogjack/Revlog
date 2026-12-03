import PhotosUI
import SwiftUI

struct CarRoute: Hashable {
    let id: String
    // Shown while the car loads, from what the garage list already has.
    let title: String
    // The garage card's photo, shown while the rest of the car loads.
    var photo: URL? = nil
    // A form to open once the car loads, like setup's "Log a service".
    var start: CarStart? = nil
}

enum CarStart: Hashable {
    case service, mod, importHistory, build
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

    private(set) var changingPhoto = false
    var problem: String?
    var problemTitle = "Photo not changed"

    func setHeroPhoto(_ item: PhotosPickerItem) async {
        changingPhoto = true
        defer { changingPhoto = false }
        do {
            guard let photo = try await PhotoEditor.prepare(item) else { return }
            let _: Empty = try await APIClient.shared.upload("vehicles/\(carId)/photo", photo: photo)
            await load()
        } catch {
            problemTitle = "Photo not changed"
            problem = error.localizedDescription
        }
    }

    // Crops or rotates the car photo and saves it over the original.
    func editHeroPhoto(_ url: URL) async {
        changingPhoto = true
        defer { changingPhoto = false }
        do {
            guard let photo = try await PhotoEditor.reedit(url) else { return }
            let _: Empty = try await APIClient.shared.upload("vehicles/\(carId)/photo", photo: photo)
            await load()
        } catch {
            problemTitle = "Photo not changed"
            problem = error.localizedDescription
        }
    }

    func removeHeroPhoto() async {
        changingPhoto = true
        defer { changingPhoto = false }
        do {
            let _: Empty = try await APIClient.shared.request("vehicles/\(carId)/photo", method: "DELETE")
            await load()
        } catch {
            problemTitle = "Photo not changed"
            problem = error.localizedDescription
        }
    }

    private(set) var exporting = false

    /// Downloads the service history PDF into a temporary file for sharing.
    func exportPDF(name: String) async -> URL? {
        exporting = true
        defer { exporting = false }
        do {
            let data = try await APIClient.shared.download("vehicles/\(carId)/service/pdf")
            let safe = name.components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }.joined(separator: "-")
            let url = FileManager.default.temporaryDirectory
                .appending(path: "\(safe.isEmpty ? "car" : safe)-service-history.pdf")
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            problem = "The PDF didn't download. Check your connection and try again."
            return nil
        }
    }

    // Mods moved to another list, shown there while the change saves.
    private var movedMods: [String: ModStatus] = [:]

    var mods: [CarMod] {
        (car?.mods ?? []).map { mod in
            guard let status = movedMods[mod.id], status != mod.status else { return mod }
            return mod.with(status: status)
        }
    }

    // Changes only the mod's status, like dragging it to another list on the
    // website. The edit endpoint takes the whole mod, so the rest goes as it is
    // and its parts are left out, which keeps them.
    func moveMod(_ mod: CarMod, to status: ModStatus) async {
        struct Body: Encodable {
            let part, brand, category, status, cost, installedOn, installedMileage, notes: String
        }
        movedMods[mod.id] = status
        defer { movedMods[mod.id] = nil }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/mods/\(mod.id)",
                method: "PUT",
                body: Body(
                    part: mod.part,
                    brand: mod.brand ?? "",
                    category: mod.category ?? "",
                    status: status.rawValue,
                    cost: mod.cost ?? "",
                    installedOn: mod.installedOn ?? "",
                    installedMileage: mod.installedMileage.map(String.init) ?? "",
                    notes: mod.notes ?? ""
                )
            )
            await load()
        } catch {
            problemTitle = "Mod not moved"
            problem = error.localizedDescription
        }
    }

    func markNeverDone(_ reminder: CarReminder) async {
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/reminders/\(reminder.id)/never-done",
                method: "POST",
                body: Empty()
            )
            await load()
        } catch {
            problemTitle = "Reminder not changed"
            problem = error.localizedDescription
        }
    }

    func setFavorite(_ favorite: Bool) async {
        struct Body: Encodable { let favorite: Bool }
        do {
            let _: Empty = try await APIClient.shared.request(
                "vehicles/\(carId)/favorite",
                method: "POST",
                body: Body(favorite: favorite)
            )
            await load()
        } catch {}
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
    case logService(reminder: CarReminder?)
    case editService(CarRecord)
    case addMod
    case editMod(CarMod)
    case reminder(CarReminder?)
    case mileage
    case editReading(MileageReading)
    case editCar
    case build
    case shareMod(CarMod)
    case importHistory

    var id: String {
        switch self {
        case .logService(let reminder): "service-\(reminder?.id ?? "new")"
        case .editService(let record): "record-\(record.id)"
        case .addMod: "mod"
        case .editMod(let mod): "mod-\(mod.id)"
        case .reminder(let reminder): "reminder-\(reminder?.id ?? "new")"
        case .mileage: "mileage"
        case .editReading(let reading): "reading-\(reading.id)"
        case .editCar: "car"
        case .build: "build"
        case .importHistory: "import"
        case .shareMod(let mod): "share-\(mod.id)"
        }
    }
}

struct CarDetailView: View {
    let route: CarRoute
    // The navigation path this screen was pushed on, so it can open posts.
    @Binding var path: NavigationPath
    @State private var model: CarDetailModel
    @State private var sheet: CarSheet?
    @State private var savedCount = 0
    @State private var pickingHero = false
    @State private var heroItem: PhotosPickerItem?
    @State private var sharedPDF: SharedFile?
    @State private var tab: CarTab = .overview
    @State private var startOpened = false
    // A row tapped on the overview, scrolled into view once its tab shows.
    @State private var focus: String?
    @State private var confirmingPhotoRemoval = false
    @Environment(\.dismiss) private var dismiss

    init(route: CarRoute, path: Binding<NavigationPath> = .constant(NavigationPath())) {
        self.route = route
        _path = path
        _model = State(initialValue: CarDetailModel(carId: route.id))
    }

    var body: some View {
        content
            // A widget or notification can open the car before the garage has its name.
            .navigationTitle(model.car.map { $0.nickname ?? $0.name } ?? route.title)
            .themedScreen()
            .navigationBarTitleDisplayMode(.inline)
            // The car's own sections take the bottom, so the app's tabs step aside.
            .toolbarVisibility(.hidden, for: .tabBar)
            .toolbar {
                if let car = model.car {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Add", systemImage: "plus") {
                            Button("Log service", systemImage: "wrench.and.screwdriver") {
                                sheet = .logService(reminder: nil)
                            }
                            Button("Add mod", systemImage: "bolt") { sheet = .addMod }
                            Button("Add reminder", systemImage: "bell") { sheet = .reminder(nil) }
                            Button("Update mileage", systemImage: "gauge.with.dots.needle.67percent") {
                                sheet = .mileage
                            }
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        moreMenu(car)
                    }
                }
            }
            .task {
                await model.load()
                openStart()
            }
            .refreshable { await model.load() }
            .sheet(item: $sheet) { sheet in
                if let car = model.car {
                    form(for: sheet, car: car)
                }
            }
            .sensoryFeedback(.success, trigger: savedCount)
            .confirmationDialog("Remove the car photo?", isPresented: $confirmingPhotoRemoval, titleVisibility: .visible) {
                Button("Remove car photo", role: .destructive) {
                    Task { await model.removeHeroPhoto() }
                }
            } message: {
                Text("The garage shows a blank card until you add another.")
            }
            .photosPicker(isPresented: $pickingHero, selection: $heroItem, matching: .images)
            .sheet(item: $sharedPDF) { file in
                ShareSheet(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: heroItem) { _, item in
                guard let item else { return }
                heroItem = nil
                Task { await model.setHeroPhoto(item) }
            }
            .alert(model.problemTitle, isPresented: Binding(
                get: { model.problem != nil },
                set: { if !$0 { model.problem = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.problem ?? "")
            }
    }

    private func openStart() {
        guard let start = route.start, !startOpened, model.car != nil else { return }
        startOpened = true
        switch start {
        case .service: sheet = .logService(reminder: nil)
        case .mod: sheet = .addMod
        case .importHistory: sheet = .importHistory
        case .build: sheet = .build
        }
    }

    // Opens what a mileage graph entry is about.
    private func open(_ entry: TimelineEntry, car: CarDetail) {
        guard let target = entry.target else { return }
        switch target.kind {
        case "service":
            if let record = car.records.first(where: { $0.id == target.id }) { sheet = .editService(record) }
        case "mods":
            if let mod = car.mods.first(where: { $0.id == target.id }) { sheet = .editMod(mod) }
        case "reminders":
            if let reminder = car.reminders.first(where: { $0.id == target.id }) { sheet = .reminder(reminder) }
        case "mileage":
            if let reading = MileageReading(entry) { sheet = .editReading(reading) }
        default:
            break
        }
    }

    private func moreMenu(_ car: CarDetail) -> some View {
        Menu("More", systemImage: "ellipsis") {
            Section {
                Button(car.favorite ? "Unfavorite" : "Favorite", systemImage: car.favorite ? "star.slash" : "star") {
                    Task { await model.setFavorite(!car.favorite) }
                }
                Button("Edit car", systemImage: "pencil") { sheet = .editCar }
            }
            Section("Car photo") {
                if car.canUpload {
                    Button(car.photoUrl == nil ? "Add car photo" : "Change car photo", systemImage: "photo") {
                        pickingHero = true
                    }
                }
                if car.canUpload, let url = car.photoUrl {
                    Button("Edit car photo", systemImage: "crop.rotate") {
                        Task { await model.editHeroPhoto(url) }
                    }
                }
                if car.photoUrl != nil {
                    Button("Remove car photo", systemImage: "photo.badge.minus", role: .destructive) {
                        confirmingPhotoRemoval = true
                    }
                }
            }
            Section("Service history") {
                Button("Import history", systemImage: "square.and.arrow.down") { sheet = .importHistory }
                Button("Export PDF", systemImage: "doc.richtext") {
                    Task {
                        if let url = await model.exportPDF(name: car.nickname ?? car.name) {
                            sharedPDF = SharedFile(url: url)
                        }
                    }
                }
                .disabled(model.exporting)
            }
            Section("Community") {
                if let buildPostId = car.buildPostId {
                    Button("View public build", systemImage: "person.3") {
                        path.append(PostRoute.post(buildPostId))
                    }
                    Button("Edit public build", systemImage: "square.and.pencil") { sheet = .build }
                } else {
                    Button("Post your build", systemImage: "square.and.arrow.up") { sheet = .build }
                }
            }
        }
    }

    @ViewBuilder
    private func form(for sheet: CarSheet, car: CarDetail) -> some View {
        let miles = car.currentMileage
        switch sheet {
        case .logService(let reminder):
            ServiceFormView(
                carId: car.id, currentMileage: miles, reminder: reminder,
                canUpload: car.canUpload, onSaved: didSave
            )
        case .editService(let record):
            ServiceFormView(
                carId: car.id, currentMileage: miles, record: record,
                photos: car.photos.filter { $0.recordId == record.id },
                canUpload: car.canUpload, onSaved: didSave
            )
        case .addMod:
            ModFormView(carId: car.id, currentMileage: miles, canUpload: car.canUpload, onSaved: didSave)
        case .editMod(let mod):
            ModFormView(
                carId: car.id, currentMileage: miles, mod: mod,
                photos: car.photos.filter { $0.modId == mod.id },
                canUpload: car.canUpload, onSaved: didSave
            )
        case .reminder(let reminder):
            ReminderFormView(
                carId: car.id,
                reminder: reminder,
                intervals: car.reminderIntervals ?? [:],
                onSaved: didSave
            )
        case .mileage:
            MileageFormView(carId: car.id, currentMileage: miles, onSaved: didSave)
        case .editReading(let reading):
            MileageFormView(carId: car.id, currentMileage: miles, reading: reading, onSaved: didSave)
        case .importHistory:
            HistoryImportView(car: car, onSaved: didSave)
        case .build:
            BuildPostView(vehicleId: car.id) { postId in
                didSave()
                path.append(PostRoute.post(postId))
            }
        case .shareMod(let mod):
            PostComposerView(vehicleId: car.id, modId: mod.id) { postId in
                path.append(PostRoute.post(postId))
            }
        case .editCar:
            CarFormView(car: car) { id in
                if id == nil {
                    dismiss()
                } else {
                    didSave()
                }
            }
        }
    }

    // Switches to the tab that lists a row and brings that row into view,
    // without opening it: editing is a tap away there.
    private func show(_ id: String, on target: CarTab) {
        focus = id
        tab = target
    }

    private func didSave() {
        savedCount += 1
        Task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            CarDetailSkeleton(photo: route.photo)
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't load this car", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await model.load() } }
            }
        case .loaded(let car):
            ScrollViewReader { proxy in
                ThemedList {
                    switch tab {
                    case .overview:
                        CarHeader(car: car, preview: route.photo, changingPhoto: model.changingPhoto) { sheet = .mileage }
                        // What's due comes before the numbers, so an overdue badge
                        // in the garage leads straight to the overdue work.
                        UpNextSection(
                            reminders: car.reminders,
                            onEdit: { show($0.id, on: .reminders) },
                            onAdd: { sheet = .reminder(nil) },
                            onSeeAll: { tab = .reminders }
                        )
                        CostStatsSection(car: car) { tab = $0 }
                        if let timeline = car.timeline, timeline.line.count > 1 {
                            MileageSection(timeline: timeline) { open($0, car: car) }
                        } else {
                            Section("Mileage") {
                                Text("Update the odometer or log a service with its mileage to start the graph.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        RecentActivitySection(
                            car: car,
                            onRecord: { show($0.id, on: .service) },
                            onMod: { show($0.id, on: .build) },
                            onSeeAll: { tab = .service }
                        )
                    case .build:
                        BuildSection(
                            mods: model.mods,
                            onShare: { sheet = .shareMod($0) },
                            onMove: { mod, status in
                                Task { await model.moveMod(mod, to: status) }
                            }
                        ) { sheet = .editMod($0) }
                        Section {
                            Button("Add mod", systemImage: "plus") { sheet = .addMod }
                            if let buildPostId = car.buildPostId {
                                Button("View public build", systemImage: "globe") { path.append(PostRoute.post(buildPostId)) }
                            } else {
                                Button("Post your build", systemImage: "square.and.arrow.up") { sheet = .build }
                            }
                        }
                    case .service:
                        Section {
                            Button("Log service", systemImage: "plus") { sheet = .logService(reminder: nil) }
                            Button("Import history", systemImage: "square.and.arrow.down") { sheet = .importHistory }
                        }
                        ServiceLogSection(records: car.records, reminders: car.reminders, photos: car.photos, carId: car.id) {
                            sheet = .editService($0)
                        }
                    case .reminders:
                        RemindersSection(
                            reminders: car.reminders,
                            onLog: { sheet = .logService(reminder: $0) },
                            onEdit: { sheet = .reminder($0) },
                            onAdd: { sheet = .reminder(nil) },
                            onNeverDone: { reminder in Task { await model.markNeverDone(reminder) } }
                        )
                    case .photos:
                        PhotosSection(car: car) { Task { await model.load() } }
                    }
                }
                // Each section opens at its top, not at the last section's scroll spot.
                .id(tab)
                .safeAreaBar(edge: .bottom) {
                    SectionBar(tab: $tab)
                }
                // The new tab's list needs a moment to lay out before it can scroll.
                .task(id: tab) {
                    guard let id = focus else { return }
                    focus = nil
                    try? await Task.sleep(for: .milliseconds(150))
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
    }
}

// The car's sections as a segmented control. When the five labels don't fit
// (a narrow phone or large text), it becomes a menu showing the current one.
private struct SectionBar: View {
    @Binding var tab: CarTab
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width: CGFloat = 0

    // Below this "Reminders" truncates. The segments size to the widest label,
    // so ViewThatFits picks the menu even where they'd fit; measured instead.
    private static let segmentsMinWidth: CGFloat = 360

    var body: some View {
        Group {
            // Segment labels stay one size, so large text gets the menu instead.
            if dynamicTypeSize.isAccessibilitySize || (width > 0 && width < Self.segmentsMinWidth) {
                menu
            } else {
                segments
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var segments: some View {
        Picker("Section", selection: $tab) {
            ForEach(CarTab.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
    }

    private var menu: some View {
        Menu {
            Picker("Section", selection: $tab) {
                ForEach(CarTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack {
                Text(tab.rawValue)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityLabel("Section")
        .accessibilityValue(tab.rawValue)
    }
}

private struct CarHeader: View {
    let car: CarDetail
    // The garage's smaller copy, shown until the full photo arrives.
    var preview: URL?
    let changingPhoto: Bool
    let onUpdateMileage: () -> Void

    var body: some View {
        Section {
            if let url = car.photoUrl {
                Color.clear
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        CachedImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            if let preview {
                                CachedImage(url: preview) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Rectangle().fill(.quaternary)
                                }
                            } else {
                                Rectangle().fill(.quaternary)
                            }
                        }
                        // A filled photo spills past its frame; keep it from catching taps below.
                        .allowsHitTesting(false)
                    }
                    .clipped()
                    .overlay {
                        if changingPhoto { Rectangle().fill(.ultraThinMaterial).skeleton() }
                    }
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
            Button("Update mileage", systemImage: "gauge.with.dots.needle.67percent", action: onUpdateMileage)
        }
    }

    private var facts: [String] {
        [car.vin.map { "VIN \($0)" }, builtText].compactMap { $0 }
    }

    private var builtText: String? {
        car.builtOn.flatMap(Format.monthYear).map { "Built \($0)" }
    }
}

// The car page's header photo, name and first sections while it loads.
private struct CarDetailSkeleton: View {
    var photo: URL?

    var body: some View {
        ThemedList {
            Section {
                if let photo {
                    // Already cached from the garage card, so it's there at once.
                    Color.clear
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .overlay {
                            CachedImage(url: photo) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Rectangle().fill(.quaternary).skeleton()
                            }
                        }
                        .clipped()
                        .listRowInsets(EdgeInsets())
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                        .skeleton()
                }
                VStack(alignment: .leading, spacing: 8) {
                    SkeletonBlock(width: 200, height: 22)
                    SkeletonBlock(width: 140)
                    SkeletonBlock(width: 90, height: 16)
                }
                .padding(.vertical, 4)
                .skeleton()
                SkeletonBlock(width: 150).skeleton()
            }
            SkeletonSections(sections: 2, rows: 2, leading: .square)
        }
        .scrollDisabled(true)
    }
}
