import SwiftUI

/// Confirmation when someone opens a shared session (an `.mxtraining` file) from e.g. Messages.
struct ImportView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    let session: TrainingSession
    var onImported: (UUID) -> Void

    private var alreadySaved: Bool { store.session(session.id) != nil }

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.title)
                            .font(.headline)
                        Text(session.date.formatted(date: .complete, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let place = session.site?.placeName {
                            Label(place, systemImage: "mappin.and.ellipse")
                                .font(.subheadline)
                        }
                        if !session.conditions.isEmpty {
                            ConditionBadges(conditions: session.conditions)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Riders") {
                    ForEach(session.riders) { rider in
                        HStack {
                            RiderName(rider: rider, badgeSize: 26)
                            Spacer()
                            let laps = session.runs.filter { $0.riderID == rider.id }.count
                            Text("\(laps) laps")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Tracks") {
                    ForEach(session.tracks) { track in
                        HStack {
                            Text(track.name)
                            Spacer()
                            if let fastest = session.fastestPerTrack.first(where: { $0.track.id == track.id }) {
                                Text("\(fastest.rider.name) \(TimeFormat.lap(fastest.time))")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        let id = store.importSession(session)
                        dismiss()
                        onImported(id)
                    } label: {
                        Label(alreadySaved ? LocalizedStringKey("Update session") : LocalizedStringKey("Save to my sessions"), systemImage: "square.and.arrow.down")
                            .font(.headline)
                    }
                } footer: {
                    Text(alreadySaved
                         ? "You already have this session. It will be replaced with the new times – your own photos are kept."
                         : "The session is added to your previous sessions and can be compared with your own times.")
                }
            }
            .navigationTitle("Shared session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
