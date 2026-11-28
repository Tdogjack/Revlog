import SwiftUI

@main
struct RevlogApp: App {
    @State private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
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
    @Environment(Session.self) private var session

    var body: some View {
        TabView {
            Tab("Garage", systemImage: "car.2") {
                GarageView()
            }
            Tab("Community", systemImage: "person.3") {
                CommunityView()
            }
            Tab("Account", systemImage: "person.crop.circle") {
                AccountView()
            }
        }
        // Screens check things like a confirmed email, so load the profile up front.
        .task { await session.loadMe() }
    }
}
