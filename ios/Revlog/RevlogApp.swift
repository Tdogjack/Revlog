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
    }
}
