import Perception
import SwiftUI
import TetherCore

/// Calls › filter › Call Recordings, or those with somebody (from their card).
struct RecordingsView: View {
    @Environment(\.appModel) private var model
    @ObservedObject private var store = CallRecordings.shared
    /// nil: everybody's.
    var numbers: [String]?

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let items = numbers.map(store.of) ?? store.done
        List {
            ForEach(items) { r in RecordingRow(recording: r) }
                .onDelete { at in
                    if let id = RecordingPlayer.shared.id, at.contains(where: { items[$0].id == id }) { RecordingPlayer.shared.stop() }
                    store.delete(Set(at.map { items[$0].id }))
                }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("recordings.list")
        .overlay {
            if items.isEmpty {
                EmptyStateView("No Recordings", systemImage: "waveform", description: Text("In a call, tap More, then Record Call. Recordings stay on this iPhone."))
            }
        }
        .navigationTitle("Call Recordings").navigationBarTitleDisplayMode(.inline)
        .onDisappear { RecordingPlayer.shared.stop() }
    }
}

private struct RecordingRow: View {
    @Environment(\.appModel) private var model
    @ObservedObject private var player = RecordingPlayer.shared
    let recording: CallRecording

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let r = recording, mine = player.id == r.id
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button { player.toggle(r) } label: {
                    Image(systemName: mine && player.playing ? "pause.fill" : "play.fill").font(.system(size: 17))
                        .foregroundStyle(Color.accentColor).frame(width: 40, height: 40).background(Color(.systemGray6), in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(mine && player.playing ? Text("Pause") : Text("Play"))
                .accessibilityIdentifier("recording.play.\(r.id)")
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.name(for: r.number) ?? r.name ?? model.displayName(r.number)).font(.v(.body).weight(.semibold)).lineLimit(1)
                    Text(CallText.when(Int64(r.date.timeIntervalSince1970 * 1000))).font(.v(.subheadline)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(Fa.duration(Int(r.seconds.rounded()))).font(.v(.subheadline)).foregroundStyle(.secondary).monospacedDigit()
                ShareLink(item: CallRecordings.shared.url(r)) { Image(systemName: "square.and.arrow.up").font(.system(size: 17)) }
                    .buttonStyle(.borderless)
            }
            if mine {
                HStack(spacing: 10) {
                    Text(Fa.duration(Int(player.at))).monospacedDigit()
                    Slider(value: Binding(get: { min(player.at, player.length) }, set: { player.seek($0) }), in: 0...max(0.1, player.length))
                    Text(Fa.duration(Int(player.length.rounded()))).monospacedDigit()
                }
                .font(.v(.caption)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// On somebody's card, under the call history: their recorded calls, if there are any.
struct RecordingsBox: View {
    @ObservedObject private var store = CallRecordings.shared
    let numbers: [String]
    let picture: PersonPicture?

    var body: some View {
        let n = store.of(numbers).count
        if n > 0 {
            Section {
                NavigationLink { RecordingsView(numbers: numbers) } label: {
                    HStack {
                        Text("Call Recordings")
                        Spacer()
                        Text(Fa.number(n)).foregroundStyle(.white.opacity(0.5))
                        if #available(iOS 17, *) { Image(systemName: "chevron.forward").font(.system(size: 17, weight: .semibold)) }
                    }
                }
                .ownChevron()
                .accessibilityIdentifier("contact.recordings")
            }
            .listRowBackground(Color.box(on: picture))
        }
    }
}

/// In the call, under the name: a red dot and how long it has been recording.
struct RecordingBadge: View {
    @ObservedObject private var store = CallRecordings.shared
    let call: UUID

    var body: some View {
        if let now = store.current, now.call == call {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                HStack(spacing: 7) {
                    Circle().fill(Color.red).frame(width: 9, height: 9)
                    Text("Recording \(Fa.duration(max(0, Int(ctx.date.timeIntervalSince(now.recording.date)))))").monospacedDigit()
                }
                .font(.v(.footnote).weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.white.opacity(0.13), in: Capsule())
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("incall.recording")
        }
    }
}
