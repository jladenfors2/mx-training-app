import SwiftUI

/// Rätta namn, datum och ta bort felaktiga tider.
struct EditSessionView: View {
    @Environment(Store.self) private var store
    let sessionID: UUID
    @State private var iconPickerFor: Rider?
    @State private var isWritingNotes = false

    var body: some View {
        if let session = store.session(sessionID) {
            ThemedList {
                Section("Träning") {
                    TextField("Namn", text: binding(\.title, in: session))
                    DatePicker("Datum", selection: binding(\.date, in: session))
                }

                Section {
                    TextField("Beskrivning", text: Binding(
                        get: { store.session(sessionID)?.notes ?? "" },
                        set: { value in store.update(sessionID) { $0.notes = value.isEmpty ? nil : value } }
                    ), axis: .vertical)
                    .lineLimit(2...8)
                    if isWritingNotes {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Apple Intelligence skriver …")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Skriv ny beskrivning", systemImage: "wand.and.stars") {
                        Task { await rewriteNotes(session) }
                    }
                    .font(.subheadline)
                    .disabled(isWritingNotes)
                } header: {
                    Text("Beskrivning av träningen")
                } footer: {
                    Text(AINotes.isAvailable ? LocalizedStringKey("Skrivs automatiskt när träningen avslutas, med hjälp av Apple Intelligence, utifrån platsen, tidigare pass, banrekord och dagens tider.") : LocalizedStringKey("Skrivs automatiskt när träningen avslutas, utifrån platsen, tidigare pass, banrekord och dagens tider."))
                }

                Section("Plats och förhållanden") {
                    TextField("Plats", text: Binding(
                        get: { store.session(sessionID)?.site?.placeName ?? "" },
                        set: { value in updateSite { $0.placeName = value.trimmed.isEmpty ? nil : value } }
                    ))
                    ConditionPicker(selection: Binding(
                        get: { Set(store.session(sessionID)?.conditions ?? []) },
                        set: { value in updateSite { $0.conditions = Condition.sorted(value) } }
                    ))
                }

                Section {
                    ForEach(session.riders.indices, id: \.self) { i in
                        HStack(spacing: 12) {
                            Button {
                                iconPickerFor = session.riders[i]
                            } label: {
                                RiderBadge(icon: session.riders[i].displayIcon, size: 34)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Byt ikon")
                            TextField("Namn", text: binding(\.riders[i].name, in: session))
                        }
                    }
                } header: {
                    Text("Åkare")
                } footer: {
                    Text("Tider jämförs mellan träningar via namnen, så stava likadant varje gång. Svep åt vänster på en tid för att markera den som DNF eller ta bort den.")
                }

                Section("Banor") {
                    ForEach(session.tracks.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Namn", text: binding(\.tracks[i].name, in: session))
                            TextField("Beskrivning av banan", text: Binding(
                                get: { store.session(sessionID)?.tracks[safe: i]?.notes ?? "" },
                                set: { value in store.update(sessionID) { $0.tracks[i].notes = value.isEmpty ? nil : value } }
                            ), axis: .vertical)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1...6)
                            trackPhotoRow(session.tracks[i])
                        }
                        .padding(.vertical, 2)
                    }
                }

                ForEach(session.tracks) { track in
                    Section("Tider – \(track.name)") {
                        ForEach(session.riders) { rider in
                            let runs = session.completedRuns(rider: rider.id, track: track.id)
                            ForEach(Array(runs.enumerated()), id: \.element.id) { index, run in
                                HStack {
                                    RiderName(rider: rider, badgeSize: 20)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("varv \(index + 1)")
                                            .foregroundStyle(.secondary)
                                        if !run.splitTimes.isEmpty {
                                            Text(run.splitTimes.enumerated().map { "\(TimeFormat.split($0 + 1)) \(TimeFormat.lap($1))" }.joined(separator: " · "))
                                                .font(.caption2)
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if run.isDNF {
                                        Text("DNF")
                                            .fontWeight(.semibold)
                                            .foregroundStyle(.red)
                                    } else {
                                        Text(TimeFormat.lap(run.duration))
                                            .monospacedDigit()
                                    }
                                }
                                .swipeActions {
                                    Button("Ta bort", systemImage: "trash", role: .destructive) {
                                        store.deleteRun(run.id, in: sessionID)
                                    }
                                    Button(run.isDNF ? LocalizedStringKey("Fullföljd") : LocalizedStringKey("DNF"), systemImage: run.isDNF ? "flag.checkered" : "xmark.octagon") {
                                        store.setDNF(!run.isDNF, for: run.id, in: sessionID)
                                    }
                                    .tint(run.isDNF ? .green : .orange)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Redigera")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $iconPickerFor) { rider in
                RiderIconPicker(
                    riderName: rider.name,
                    selection: rider.displayIcon,
                    taken: Set(session.riders.filter { $0.id != rider.id }.map(\.displayIcon))
                ) { store.setIcon($0, rider: rider.id, in: sessionID) }
            }
        }
    }

    private func rewriteNotes(_ session: TrainingSession) async {
        isWritingNotes = true
        await store.writeNotes(for: session.id, overwrite: true)
        isWritingNotes = false
    }

    private func trackPhotoRow(_ track: Track) -> some View {
        HStack(spacing: 12) {
            if let photo = track.photoFileName {
                TrackThumbnail(fileName: photo, size: 44)
            }
            PhotoSourceMenu { image in
                store.setTrackPhoto(PhotoStorage.save(image), track: track.id, in: sessionID)
            } label: {
                Label(track.photoFileName == nil ? LocalizedStringKey("Lägg till bild") : LocalizedStringKey("Byt bild"), systemImage: "camera")
                    .font(.subheadline)
            }
            if track.photoFileName != nil {
                Spacer()
                Button("Ta bort", systemImage: "trash", role: .destructive) {
                    store.setTrackPhoto(nil, track: track.id, in: sessionID)
                }
                .labelStyle(.iconOnly)
            }
        }
        .buttonStyle(.borderless)
        .padding(.top, 4)
    }

    private func updateSite(_ change: (inout SiteInfo) -> Void) {
        store.update(sessionID) { session in
            var site = session.site ?? SiteInfo()
            change(&site)
            session.site = site
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<TrainingSession, Value>, in session: TrainingSession) -> Binding<Value> {
        Binding(
            get: { store.session(sessionID)?[keyPath: keyPath] ?? session[keyPath: keyPath] },
            set: { value in store.update(sessionID) { $0[keyPath: keyPath] = value } }
        )
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
