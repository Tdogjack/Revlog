import SwiftUI

@main
struct RevlogApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session = Session()
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .preferredColorScheme(appearance.colorScheme)
                .onOpenURL { PushNotifications.shared.open(deepLink: $0) }
                .task(priority: .background) { await ImageStore.shared.pruneOld() }
        }
    }
}

struct RootView: View {
    @Environment(Session.self) private var session

    var body: some View {
        switch session.status {
        case .signedIn:
            MainTabView()
        case .signedOut:
            SignInView()
        }
    }
}

struct MainTabView: View {
    enum TabID { case garage, community, account }

    @Environment(Session.self) private var session
    @State private var selection: TabID = .garage
    private let push = PushNotifications.shared

    var body: some View {
        TabView(selection: $selection) {
            Tab("Garage", systemImage: "car.2", value: .garage) {
                GarageView()
            }
            Tab("Community", systemImage: "person.3", value: .community) {
                CommunityView()
            }
            Tab("Account", systemImage: "person.crop.circle", value: .account) {
                AccountView()
            }
        }
        // Screens check things like a confirmed email, so load the profile up front.
        .task { await session.loadMe() }
        // Apple can change a phone's token, so it's sent again each launch.
        .task { await push.refreshIfAllowed() }
        // A tapped reminder opens the garage, where the car itself opens.
        .onChange(of: push.openCar) { _, car in
            if car != nil { selection = .garage }
        }
    }
}
