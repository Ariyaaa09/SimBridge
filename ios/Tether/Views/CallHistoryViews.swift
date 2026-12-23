import Perception
import SwiftUI
import TetherCore

/// The words of the call history, as Phone puts them.
enum CallText {
    static func isMissed(_ type: Int) -> Bool { type == 3 || type == 5 }

    static func kind(_ type: Int) -> LocalizedStringKey {
        switch type {
        case 2: "Outgoing Call"
        case 3: "Missed Call"
        case 4: "Voicemail"
        case 5: "Declined Call"
        case 6: "Blocked Call"
        default: "Incoming Call"
        }
    }

    /// "36 seconds", "2 minutes"; a call of one's own that nobody answered is "Canceled".
    static func length(_ e: CallEntry) -> String? {
        if e.dur > 0 { return spoken(e.dur) }
        return e.type == 2 ? String(localized: "Canceled") : nil
    }

    static func spoken(_ seconds: Int) -> String {
        let whole = seconds < 60 ? seconds : seconds / 60 * 60   // as Phone: under a minute in seconds, then whole minutes
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(whole).formatted(.units(allowed: units, width: .wide).locale(Fa.locale))
    }

    /// "Today · 8:44 PM", "8/29/26 · 12:04 AM"
    static func when(_ ms: Int64) -> String {
        let d = Date(millis: ms)
        return day(d) + "\u{2009}·\u{2009}" + d.formatted(Fa.style(date: .omitted, time: .shortened))
    }

    /// Today, Yesterday, the weekday within a week, then the date.
    static func day(_ d: Date) -> String {
        let cal = Fa.calendar
        if cal.isDateInToday(d) { return String(localized: "Today") }
        if cal.isDateInYesterday(d) { return String(localized: "Yesterday") }
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day, days < 7 {
            return d.formatted(Fa.dateTime.weekday(.wide))
        }
        return d.formatted(Fa.dateTime.year(.twoDigits).month(.defaultDigits).day(.defaultDigits))
    }
}

/// One call on a card: what it was and how long, and when.
struct CallLine: View {
    let call: CallEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(CallText.kind(call.type)).foregroundStyle(CallText.isMissed(call.type) ? Color.red : .white)
                if let length = CallText.length(call) { Text(length).foregroundStyle(.white.opacity(0.5)) }
            }
            Spacer(minLength: 8)
            Text(CallText.when(call.date)).multilineTextAlignment(.trailing)
        }
        .cardLine()
        .accessibilityElement(children: .combine)
    }
}

/// The last call with somebody on their card, and the way to all of them.
struct CallHistoryBox: View {
    let title: String
    let calls: [CallEntry]
    let picture: PersonPicture?

    var body: some View {
        if let last = calls.first {
            Section {
                NavigationLink {
                    CallHistoryView(numbers: Array(Set(calls.map(\.num))), title: title, picture: picture)
                } label: {
                    HStack {
                        Text("Call History")
                        Spacer()
                        if #available(iOS 17, *) { Image(systemName: "chevron.forward").font(.system(size: 17, weight: .semibold)) }
                    }
                }
                .ownChevron()
                .cardLine()
                .accessibilityIdentifier("contact.history")
                CallLine(call: last).accessibilityIdentifier("contact.lastCall")
            }
            .listRowBackground(Color.box(on: picture))
        }
    }
}

/// Every call with somebody that the Android phone still lists.
struct CallHistoryView: View {
    @Environment(\.appModel) private var model
    let numbers: [String]
    let title: String
    let picture: PersonPicture?

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        List {
            Section {
                ForEach(model.history(numbers)) { CallLine(call: $0) }
            } header: {
                Text(title).font(.v(.title3).weight(.bold)).foregroundStyle(.white).textCase(nil)
            }
            .listRowBackground(Color.box(on: picture))
        }
        .accessibilityIdentifier("history.list")
        .cardLook(picture, dim: true)
        .navigationTitle("Call History")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private extension View {
    /// The line between two rows of a card ends where the text does, on both sides.
    func cardLine() -> some View {
        listRowSeparatorTint(.white.opacity(0.18)).alignmentGuide(.listRowSeparatorTrailing) { $0.width }
    }
}
