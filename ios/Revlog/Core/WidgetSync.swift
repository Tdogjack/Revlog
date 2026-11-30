import WidgetKit

// Keeps the home screen widgets in step with the garage.
enum WidgetSync {
    static func update(_ cars: [GarageCar]) {
        // The server already puts favorites first; sorting again keeps that true for the widgets.
        let ordered = cars.filter(\.favorite) + cars.filter { !$0.favorite }
        let snapshot = WidgetSnapshot(cars: ordered.map { car in
            WidgetSnapshot.Car(
                id: car.id,
                name: car.nickname ?? car.name,
                mileage: car.currentMileage,
                reminder: car.nextReminder.map { .init(task: $0.task, status: $0.status, due: $0.due) }
            )
        })
        if snapshot.save() { WidgetCenter.shared.reloadAllTimelines() }
    }

    // After signing out, so the widgets don't keep showing the last person's cars.
    static func clear() {
        WidgetSnapshot.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
