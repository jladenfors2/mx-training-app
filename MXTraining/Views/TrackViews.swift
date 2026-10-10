import PhotosUI
import SwiftUI

/// Meny med "Ta bild" och "Välj bild". Bilden skalas ner och roteras rätt innan den lämnas över.
struct PhotoSourceMenu<Label: View>: View {
    var onImage: (UIImage) -> Void
    @ViewBuilder var label: () -> Label

    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var item: PhotosPickerItem?

    var body: some View {
        Menu {
            if CameraPicker.isAvailable {
                Button("Ta bild", systemImage: "camera") { showCamera = true }
            }
            Button("Välj bild", systemImage: "photo.on.rectangle") { showLibrary = true }
        } label: {
            label()
        }
        .photosPicker(isPresented: $showLibrary, selection: $item, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { onImage($0.preparedForStorage()) }
                .ignoresSafeArea()
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                let data = try? await newItem.loadTransferable(type: Data.self)
                item = nil
                if let data, let image = UIImage(data: data) {
                    onImage(image.preparedForStorage())
                }
            }
        }
    }
}

/// Kvadratisk miniatyr av en bild i minnet eller på disk.
struct TrackThumbnail: View {
    var image: UIImage?
    var fileName: String?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let fileName {
                SessionPhoto(fileName: fileName, thumbnailSize: size)
            } else {
                Image(systemName: "camera")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(Color.brand)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.brand.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}

/// Bild och beskrivning för en bana – sparas direkt.
struct TrackDetailSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let sessionID: UUID
    let trackID: UUID

    private var track: Track? {
        store.session(sessionID)?.tracks.first { $0.id == trackID }
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    if let photo = track?.photoFileName {
                        SessionPhoto(fileName: photo)
                            .frame(height: 240)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .listRowInsets(EdgeInsets())
                    }
                    PhotoSourceMenu { image in
                        store.setTrackPhoto(PhotoStorage.save(image), track: trackID, in: sessionID)
                    } label: {
                        SwiftUI.Label(track?.photoFileName == nil ? LocalizedStringKey("Fota banan") : LocalizedStringKey("Byt bild"), systemImage: "camera")
                    }
                    if track?.photoFileName != nil {
                        Button("Ta bort bild", systemImage: "trash", role: .destructive) {
                            store.setTrackPhoto(nil, track: trackID, in: sessionID)
                        }
                    }
                } header: {
                    Text("Bild")
                }

                Section {
                    TextField("T.ex. stenparti efter bron, rötter i nedförsbacken", text: Binding(
                        get: { track?.notes ?? "" },
                        set: { store.setTrackNotes($0, track: trackID, in: sessionID) }
                    ), axis: .vertical)
                    .lineLimit(3...10)
                } header: {
                    Text("Beskrivning")
                } footer: {
                    Text("Bild och beskrivning kommer med i resultatet och PDF:en.")
                }
            }
            .navigationTitle(track?.name ?? String(localized: "Bana"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klar") { dismiss() }
                }
            }
        }
    }
}
