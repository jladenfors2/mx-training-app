import SwiftUI

/// Bekräftelse när någon öppnar en delad träning (en `.mxtraining`-fil) från t.ex. Meddelanden.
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

                Section("Åkare") {
                    ForEach(session.riders) { rider in
                        HStack {
                            RiderName(rider: rider, badgeSize: 26)
                            Spacer()
                            let laps = session.runs.filter { $0.riderID == rider.id }.count
                            Text("\(laps) varv")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Banor") {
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
                        Label(alreadySaved ? LocalizedStringKey("Uppdatera träningen") : LocalizedStringKey("Spara i mina träningar"), systemImage: "square.and.arrow.down")
                            .font(.headline)
                    }
                } footer: {
                    Text(alreadySaved
                         ? "Du har redan den här träningen. Den ersätts med de nya tiderna – dina egna bilder behålls."
                         : "Träningen hamnar bland dina tidigare träningar och kan jämföras med dina egna tider.")
                }
            }
            .navigationTitle("Delad träning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
            }
        }
    }
}
