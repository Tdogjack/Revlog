import SwiftUI

struct PhotoGrid: View {
    let photos: [CarPhoto]
    @State private var selected: CarPhoto?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 4)], spacing: 4) {
            ForEach(photos) { photo in
                Button {
                    selected = photo
                } label: {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            CachedImage(url: photo.thumbUrl ?? photo.url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Rectangle().fill(.quaternary)
                            }
                        }
                        .clipShape(.rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo")
            }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        .fullScreenCover(item: $selected) { photo in
            PhotoViewer(photos: photos, startingAt: photo)
        }
    }
}

private struct PhotoViewer: View {
    let photos: [CarPhoto]
    @State private var currentId: String
    @Environment(\.dismiss) private var dismiss

    init(photos: [CarPhoto], startingAt photo: CarPhoto) {
        self.photos = photos
        _currentId = State(initialValue: photo.id)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $currentId) {
                ForEach(photos) { photo in
                    CachedImage(url: photo.url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        // The grid already loaded the small copy, so show it while the full one arrives.
                        CachedImage(url: photo.thumbUrl) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Color.clear
                        }
                        .overlay { ProgressView() }
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
