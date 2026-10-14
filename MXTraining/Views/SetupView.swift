import PhotosUI
import SwiftUI

struct SetupView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var onStart: (UUID) -> Void

    private enum Phase { case photo, analyzing, ready }
    private enum Field { case rider, track }

    @State private var phase = Phase.photo
    @State private var photo: UIImage?
    @State private var analysis: SiteAnalysis?
    @State private var conditions: Set<Condition> = []
    @State private var placeName = ""
    @State private var title = ""
    @State private var titleEdited = false
    @State private var nearbySession: TrainingSession?
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?

    @State private var riders: [String] = []
    /// Icon per rider, key = the name's `normalizedKey`.
    @State private var riderIcons: [String: RiderIcon] = [:]
    @State private var iconPickerFor: IconTarget?
    @State private var tracks: [String] = []
    /// Description per track, key = the name's `normalizedKey`.
    @State private var trackNotes: [String: String] = [:]
    /// Photos per track – written to disk only when the session starts.
    @State private var trackPhotos: [String: UIImage] = [:]
    @State private var newRider = ""
    @State private var newTrack = ""
    /// Step 2: riders are added after the place, conditions and tracks.
    @State private var showRiders = false
    @FocusState private var focus: Field?

    var body: some View {
        NavigationStack {
            ThemedList {
                switch phase {
                case .photo: photoPrompt
                case .analyzing: analyzingSection
                case .ready:
                    siteSection
                    titleSection
                    tracksSection
                }
            }
            .navigationTitle("New session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") {
                        addTrack(newTrack)
                        showRiders = true
                    }
                    .fontWeight(.semibold)
                    .disabled(!canContinue)
                }
            }
            .navigationDestination(isPresented: $showRiders) { ridersPage }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    Task { await analyze(image) }
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    photoItem = nil
                    if let data, let image = UIImage(data: data) {
                        await analyze(image)
                    }
                }
            }
            .onChange(of: conditions) { updateTitle() }
            .onChange(of: placeName) { updateTitle() }
            .onAppear {
                if tracks.isEmpty { tracks = [store.knownTrackNames.first ?? String(localized: "Track 1")] }
            }
        }
    }

    // MARK: - Step 1: photo

    private var photoPrompt: some View {
        Section {
            VStack(spacing: 14) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.brand)
                Text("Start by taking a photo of the place")
                    .font(.title3.bold())
                Text("The app reads your location and the weather and interprets the photo – wet or dry, forest, sand, day or evening – and suggests a title.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        HStack {
                            Image(systemName: "camera.fill")
                            Text("Take photo")
                        }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }

                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose photo", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)

                Button("Skip the photo") {
                    Task { await analyze(nil) }
                }
                .font(.subheadline)
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private var analyzingSection: some View {
        Section {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 200)
                    .clipped()
                    .listRowInsets(EdgeInsets())
            }
            HStack(spacing: 12) {
                ProgressView()
                Text("Reading location, weather and photo…")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }
    }

    // MARK: - Step 2: conditions and title

    private var siteSection: some View {
        Section {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 200)
                    .clipped()
                    .listRowInsets(EdgeInsets())
            }
            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(Color.brand)
                TextField("Place", text: $placeName)
            }
            if let weather = analysis?.weather {
                VStack(alignment: .leading, spacing: 2) {
                    Label(weather.summary, systemImage: weather.isRaining ? "cloud.rain" : "thermometer.medium")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    WeatherAttribution()
                }
            }
            ConditionPicker(selection: $conditions)
            Button(photo == nil ? LocalizedStringKey("Add photo") : LocalizedStringKey("Retake photo"), systemImage: "camera") {
                phase = .photo
            }
            .font(.subheadline)
        } header: {
            Text("Place and conditions")
        } footer: {
            Text(analysis?.latitude == nil
                 ? "The location couldn't be read. Choose the conditions yourself."
                 : "The suggestions are based on the photo, the weather and the time of day. Tap to change.")
        }
    }

    private var titleSection: some View {
        Section("Title") {
            TextField("Title", text: Binding(
                get: { title },
                set: { title = $0; titleEdited = true }
            ), axis: .vertical)
            if titleEdited {
                Button("Create title automatically again", systemImage: "wand.and.stars") {
                    titleEdited = false
                    updateTitle()
                }
                .font(.subheadline)
            }
        }
    }

    // MARK: - Step 3: riders

    private var ridersPage: some View {
        ThemedList { ridersSection }
            .navigationTitle("Riders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { start() }
                        .fontWeight(.semibold)
                        .disabled(!canStart)
                }
            }
            .sheet(item: $iconPickerFor) { target in
                RiderIconPicker(
                    riderName: target.name,
                    selection: icon(for: target.name),
                    taken: Set(riders.filter { $0 != target.name }.map(icon(for:)))
                ) { riderIcons[target.name.normalizedKey] = $0 }
            }
    }

    // MARK: - Riders and tracks

    private var ridersSection: some View {
        Section {
            ForEach(riders, id: \.self) { name in
                HStack(spacing: 12) {
                    Button {
                        iconPickerFor = IconTarget(name: name)
                    } label: {
                        RiderBadge(icon: icon(for: name), size: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change icon for \(name)")
                    Text(name)
                }
            }
            .onDelete { riders.remove(atOffsets: $0) }
            HStack {
                TextField("Add rider", text: $newRider)
                    .focused($focus, equals: .rider)
                    .submitLabel(.next)
                    .onSubmit { addRider(newRider); focus = .rider }
                Button("Add", systemImage: "plus.circle.fill") { addRider(newRider) }
                    .labelStyle(.iconOnly)
                    .disabled(newRider.trimmed.isEmpty)
            }
            SuggestionChips(names: riderSuggestions) { addRider($0) }
        } header: {
            Text("Riders (\(riders.count))")
        } footer: {
            Text("Tap the icon to change it. Use the same names as last time so the times can be compared. You can add more riders during the session.")
        }
    }

    private var tracksSection: some View {
        Section {
            ForEach(tracks, id: \.self) { name in
                HStack(alignment: .top, spacing: 12) {
                    PhotoSourceMenu { image in
                        trackPhotos[name.normalizedKey] = image
                    } label: {
                        TrackThumbnail(image: trackPhotos[name.normalizedKey], size: 48)
                    }
                    .accessibilityLabel("Take a photo of \(name)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name)
                        TextField("Track description (optional)", text: Binding(
                            get: { trackNotes[name.normalizedKey] ?? "" },
                            set: { trackNotes[name.normalizedKey] = $0 }
                        ), axis: .vertical)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1...4)
                    }
                }
                .padding(.vertical, 2)
            }
            .onDelete { tracks.remove(atOffsets: $0) }
            HStack {
                TextField("Add track", text: $newTrack)
                    .focused($focus, equals: .track)
                    .submitLabel(.next)
                    .onSubmit { addTrack(newTrack); focus = .track }
                Button("Add", systemImage: "plus.circle.fill") { addTrack(newTrack) }
                    .labelStyle(.iconOnly)
                    .disabled(newTrack.trimmed.isEmpty)
            }
            SuggestionChips(names: trackSuggestions) { addTrack($0) }
        } header: {
            Text("Tracks (\(tracks.count))")
        } footer: {
            if let nearbySession {
                Text("You have ridden here before (\(nearbySession.date.formatted(date: .abbreviated, time: .omitted))) – the tracks and their descriptions from then are filled in so the times can be compared.")
            } else {
                Text("Tap the camera to take a photo of the track. Use the same track names as last time so the times can be compared. You can add more during the session.")
            }
        }
    }

    // MARK: - Logic

    private func analyze(_ image: UIImage?) async {
        let isFirstAnalysis = analysis == nil
        let prepared = image?.preparedForStorage()
        photo = prepared
        phase = .analyzing

        let result = await SiteAnalyzer.analyze(image: prepared)
        analysis = result
        conditions = result.conditions
        if placeName.trimmed.isEmpty { placeName = result.placeName ?? "" }

        if isFirstAnalysis, let lat = result.latitude, let lon = result.longitude,
           let nearby = store.nearestSession(latitude: lat, longitude: lon) {
            nearbySession = nearby
            tracks = nearby.tracks.map(\.name)
            for track in nearby.tracks {
                if let notes = track.trimmedNotes { trackNotes[track.name.normalizedKey] = notes }
            }
        }

        updateTitle()
        phase = .ready
    }

    private func updateTitle() {
        guard !titleEdited else { return }
        title = TitleBuilder.make(conditions: conditions, placeName: placeName, date: .now)
    }

    /// The place step is done and there is at least one track.
    private var canContinue: Bool {
        phase == .ready && (!tracks.isEmpty || !newTrack.trimmed.isEmpty)
    }

    private var canStart: Bool {
        canContinue && (!riders.isEmpty || !newRider.trimmed.isEmpty)
    }

    private func start() {
        addRider(newRider)
        addTrack(newTrack)
        let site = SiteInfo(
            conditions: Condition.sorted(conditions),
            placeName: placeName.trimmed.isEmpty ? nil : placeName.trimmed,
            latitude: analysis?.latitude,
            longitude: analysis?.longitude,
            weather: analysis?.weather,
            photoFileName: photo.flatMap(PhotoStorage.save)
        )
        let savedTrackPhotos = trackPhotos
            .filter { key, _ in tracks.contains { $0.normalizedKey == key } }
            .compactMapValues(PhotoStorage.save)
        let id = store.startSession(
            title: title,
            riderNames: riders,
            trackNames: tracks,
            riderIcons: Dictionary(uniqueKeysWithValues: riders.map { ($0.normalizedKey, icon(for: $0)) }),
            trackNotes: trackNotes,
            trackPhotos: savedTrackPhotos,
            site: site
        )
        onStart(id)
    }

    private func icon(for name: String) -> RiderIcon {
        riderIcons[name.normalizedKey] ?? .fallback(for: name)
    }

    private var riderSuggestions: [String] {
        let added = Set(riders.map(\.normalizedKey))
        return store.knownRiderNames.filter { !added.contains($0.normalizedKey) }
    }

    private var trackSuggestions: [String] {
        let added = Set(tracks.map(\.normalizedKey))
        return store.knownTrackNames.filter { !added.contains($0.normalizedKey) }
    }

    private func addRider(_ name: String) {
        let name = name.trimmed
        newRider = ""
        guard !name.isEmpty, !riders.contains(where: { $0.normalizedKey == name.normalizedKey }) else { return }
        riderIcons[name.normalizedKey] = store.suggestedIcon(for: name, avoiding: Set(riders.map(icon(for:))))
        riders.append(name)
    }

    private func addTrack(_ name: String) {
        let name = name.trimmed
        newTrack = ""
        guard !name.isEmpty, !tracks.contains(where: { $0.normalizedKey == name.normalizedKey }) else { return }
        tracks.append(name)
    }
}

/// Quick picks of names from earlier sessions.
struct SuggestionChips: View {
    let names: [String]
    let onSelect: (String) -> Void

    var body: some View {
        if !names.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        Button {
                            onSelect(name)
                        } label: {
                            Label(name, systemImage: "plus")
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.brand.opacity(0.15)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct IconTarget: Identifiable {
    let name: String
    var id: String { name }
}
