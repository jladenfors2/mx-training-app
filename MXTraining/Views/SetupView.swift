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
    /// Ikon per åkare, nyckel = `normalizedKey` för namnet.
    @State private var riderIcons: [String: RiderIcon] = [:]
    @State private var iconPickerFor: IconTarget?
    @State private var tracks: [String] = []
    /// Beskrivning per bana, nyckel = `normalizedKey` för namnet.
    @State private var trackNotes: [String: String] = [:]
    /// Bilder per bana – sparas till disk först när träningen startas.
    @State private var trackPhotos: [String: UIImage] = [:]
    @State private var newRider = ""
    @State private var newTrack = ""
    @FocusState private var focus: Field?

    var body: some View {
        NavigationStack {
            ThemedList {
                // Åkarna först – det är det naturliga att börja med.
                ridersSection
                switch phase {
                case .photo: photoPrompt
                case .analyzing: analyzingSection
                case .ready:
                    siteSection
                    titleSection
                    tracksSection
                }
            }
            .navigationTitle("Ny träning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Starta") { start() }
                        .fontWeight(.semibold)
                        .disabled(!canStart)
                }
            }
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
            .sheet(item: $iconPickerFor) { target in
                RiderIconPicker(
                    riderName: target.name,
                    selection: icon(for: target.name),
                    taken: Set(riders.filter { $0 != target.name }.map(icon(for:)))
                ) { riderIcons[target.name.normalizedKey] = $0 }
            }
            .onChange(of: conditions) { updateTitle() }
            .onChange(of: placeName) { updateTitle() }
            .onAppear {
                if tracks.isEmpty { tracks = [store.knownTrackNames.first ?? String(localized: "Bana 1")] }
            }
        }
    }

    // MARK: - Steg 1: bild

    private var photoPrompt: some View {
        Section {
            VStack(spacing: 14) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.brand)
                Text("Börja med att fota platsen")
                    .font(.title3.bold())
                Text("Appen läser av position och väder och tolkar bilden – blött eller torrt, skog, sand, dag eller kväll – och föreslår en titel.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        HStack {
                            Image(systemName: "camera.fill")
                            Text("Ta bild")
                        }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }

                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Välj bild", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)

                Button("Hoppa över bilden") {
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
                Text("Läser av plats, väder och bild…")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }
    }

    // MARK: - Steg 2: förhållanden och titel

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
                TextField("Plats", text: $placeName)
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
            Button(photo == nil ? LocalizedStringKey("Lägg till bild") : LocalizedStringKey("Ta om bilden"), systemImage: "camera") {
                phase = .photo
            }
            .font(.subheadline)
        } header: {
            Text("Plats och förhållanden")
        } footer: {
            Text(analysis?.latitude == nil
                 ? "Positionen kunde inte läsas av. Välj förhållanden själv."
                 : "Förslagen bygger på bilden, vädret och klockslaget. Tryck för att ändra.")
        }
    }

    private var titleSection: some View {
        Section("Titel") {
            TextField("Titel", text: Binding(
                get: { title },
                set: { title = $0; titleEdited = true }
            ), axis: .vertical)
            if titleEdited {
                Button("Skapa titel automatiskt igen", systemImage: "wand.and.stars") {
                    titleEdited = false
                    updateTitle()
                }
                .font(.subheadline)
            }
        }
    }

    // MARK: - Åkare och banor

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
                    .accessibilityLabel("Byt ikon för \(name)")
                    Text(name)
                }
            }
            .onDelete { riders.remove(atOffsets: $0) }
            HStack {
                TextField("Lägg till åkare", text: $newRider)
                    .focused($focus, equals: .rider)
                    .submitLabel(.next)
                    .onSubmit { addRider(newRider); focus = .rider }
                Button("Lägg till", systemImage: "plus.circle.fill") { addRider(newRider) }
                    .labelStyle(.iconOnly)
                    .disabled(newRider.trimmed.isEmpty)
            }
            SuggestionChips(names: riderSuggestions) { addRider($0) }
        } header: {
            Text("Åkare (\(riders.count))")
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
                    .accessibilityLabel("Fota \(name)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name)
                        TextField("Beskrivning av banan (valfritt)", text: Binding(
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
                TextField("Lägg till bana", text: $newTrack)
                    .focused($focus, equals: .track)
                    .submitLabel(.next)
                    .onSubmit { addTrack(newTrack); focus = .track }
                Button("Lägg till", systemImage: "plus.circle.fill") { addTrack(newTrack) }
                    .labelStyle(.iconOnly)
                    .disabled(newTrack.trimmed.isEmpty)
            }
            SuggestionChips(names: trackSuggestions) { addTrack($0) }
        } header: {
            Text("Banor (\(tracks.count))")
        } footer: {
            if let nearbySession {
                Text("Du har kört här förut (\(nearbySession.date.formatted(date: .abbreviated, time: .omitted))) – banorna och deras beskrivningar från då är ifyllda så att tiderna kan jämföras.")
            } else {
                Text("Tryck på kameran för att fota banan. Använd samma namn på banor och åkare som förra gången så kan tiderna jämföras. Du kan lägga till fler under träningen.")
            }
        }
    }

    // MARK: - Logik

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

    private var canStart: Bool {
        phase == .ready
            && (!riders.isEmpty || !newRider.trimmed.isEmpty)
            && (!tracks.isEmpty || !newTrack.trimmed.isEmpty)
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

/// Snabbval av namn från tidigare träningar.
private struct SuggestionChips: View {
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
