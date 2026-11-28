import SwiftUI

struct CommunityView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Community is on the way",
                systemImage: "person.3",
                description: Text("Posts and builds from other owners will show up here.")
            )
            .navigationTitle("Community")
        }
    }
}
