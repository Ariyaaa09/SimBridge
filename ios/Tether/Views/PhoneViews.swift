import AudioToolbox
import Perception
import SwiftUI
import TetherCore

struct RecentsView: View {
    @Environment(\.appModel) private var model
    @State private var missedOnly = false
    @State private var search = ""
    @State private var blocking: String?
    @State private var clearing = false
    @State private var searching = false
    /// The caller whose card is open (kept while the card slides away).
    @State private var card = ""
    @State private var showsCard = false

    @State private var selected = Set<Int64>()
    @State private var editMode: EditMode = .inactive
    @State private var editingFavourites = false
    @State private var showsRecordings = false

    /// Calls back on the SIM the call used (as Phone does); an entry without one goes by Link › SIM for calls.
    private func callBack(_ e: CallEntry) {
        if let sub = e.sub { model.dial(e.num, sub: sub) } else { model.call(e.num) }
    }

    private func message(_ num: String) {
        Router.shared.tab = .messages
        if let t = model.thread(for: num) { Router.shared.openThread = t } else { Router.shared.compose(to: num) }
    }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            List(selection: editMode.isEditing ? $selected : nil) {
                // One plain list, newest first, as in Phone; calls in a row from one number are one line with a count.
                let rows = days.flatMap(\.rows)
                if !editMode.isEditing && !missedOnly && search.isEmpty && !searching && model.favourites.contains(where: { !$0.phones.isEmpty }) {
                    FavouriteCards(open: { card = $0; showsCard = true }, edit: { editingFavourites = true })
                        .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
                    Text("Recents").font(.v(.title2).weight(.bold))
                        .padding(.top, 14)
                        .listRowSeparator(.hidden)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("recents.title")
                }
                ForEach(rows) { g in
                    row(g).tag(g.id).listRowSeparator(g.id == rows.first?.id ? .hidden : .automatic, edges: .top)
                }
            }
            .environment(\.editMode, $editMode)
            .listStyle(.plain)
            .accessibilityIdentifier("recents.list")
            .scrollDismissesKeyboard(.immediately)
            .refreshable { model.requestSync() }
            .onAppear { model.markRecentsSeen() }
            #if DEBUG
            .onAppear {   // screenshots
                if ProcessInfo.processInfo.arguments.contains("-TetherDemoCard"), let e = model.data.recents.first {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { card = e.num; showsCard = true }
                }
            }
            #endif
            // Seen only while the user can see it: a call missed in the background keeps its badge.
            .onChangeCompat(of: model.data.recents.first?.id) { _ in if Router.shared.tab == .recents && model.appActive { model.markRecentsSeen() } }
            .onChangeCompat(of: model.appActive) { on in if on && Router.shared.tab == .recents { model.markRecentsSeen() } }
            .searchOnDemand($search, shown: $searching, prompt: "Search name or number")
            .overlay {
                if !search.isEmpty && entries.isEmpty { EmptyStateView(searchText: search) }
            }
            .overlay {
                if model.data.recents.isEmpty { EmptyStateView("No recent calls", systemImage: "clock") }
            }
            .navigationTitle("Calls")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showsCard) { CallerCard(number: card, fromCalls: true) }
            .navigationDestination(isPresented: $showsRecordings) { RecordingsView() }
            .sheet(isPresented: $editingFavourites) { EditFavouritesView().environment(\.appModel, AppModel.shared) }
            .confirmationDialog(blocking.map { model.displayName($0) } ?? "",
                                isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
                if let n = blocking { Button("Block Contact", role: .destructive) { model.setBlocked(n, true) } }
            } message: {
                Text("You will not receive phone calls or messages from people on the block list.")
            }
            .confirmationDialog("Clear All Recents", isPresented: $clearing, titleVisibility: .hidden) {
                Button("Clear All Recents", role: .destructive) { model.clearRecents() }
            } message: {
                Text("The call history will be deleted from your Android phone and all your devices.")
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if editMode.isEditing {
                        Button("Delete (\(Fa.number(selected.count)))", role: .destructive) {
                            let ids = days.flatMap(\.rows).filter { selected.contains($0.id) }.flatMap(\.ids)
                            model.deleteRecents(ids); selected = []; editMode = .inactive
                        }
                        .disabled(selected.isEmpty || !model.linkState.isConnected)
                    } else {
                        Menu {
                            Button { withAnimation { editMode = .active; selected = [] } } label: { Label("Select", systemImage: "checkmark.circle") }
                                .disabled(model.data.recents.isEmpty)
                            Button { editingFavourites = true } label: { Label("Edit Favourites", systemImage: "star") }
                                .accessibilityIdentifier("recents.editFavourites")
                            Button(role: .destructive) { clearing = true } label: { Label("Clear All Recents", systemImage: "trash") }
                                .disabled(!model.linkState.isConnected || model.data.recents.isEmpty)
                        } label: { Text("Edit").fontWeight(.medium) }
                        .tint(.primary)
                        .accessibilityIdentifier("recents.edit")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if editMode.isEditing {
                        Button { withAnimation { editMode = .inactive; selected = [] } } label: { Text("Done").fontWeight(.semibold) }
                    } else {
                        Menu {
                            Button { searching = true } label: { Label("Search", systemImage: "magnifyingglass") }
                            Picker("Filter", selection: $missedOnly) {
                                Label("All", systemImage: "phone").tag(false)
                                Label("Missed", systemImage: "phone.arrow.down.left").tag(true)
                            }
                            Button { showsRecordings = true } label: { Label("Call Recordings", systemImage: "waveform") }
                                .accessibilityIdentifier("recents.recordings")
                        } label: { Image(systemName: "line.3.horizontal.decrease").accessibilityLabel(Text("Filter")) }
                        .tint(.primary)
                        .accessibilityIdentifier("recents.filter")
                    }
                }
            }
        }
    }


    private func row(_ g: RecentGroup) -> some View {
        let e = g.first
        return Group {
                HStack(spacing: 9) {
                    Avatar(name: e.name ?? model.name(for: e.num) ?? "", photo: model.photo(for: e.num), size: 41)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.name ?? model.displayName(e.num))
                            .font(.v(.body).weight(.semibold)).lineLimit(1)
                            .foregroundStyle(e.type == 3 || e.type == 5 ? .red : .primary)
                        HStack(spacing: 4) {
                            Image(systemName: icon(e.type)).imageScale(.small)
                            Text((model.simName(e.sub) ?? String(localized: "Mobile")) + (g.count > 1 ? " (\(Fa.number(g.count)))" : "")).lineLimit(1)
                        }
                        .font(.v(.callout)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(recentTime(e.date)).font(.v(.callout)).foregroundStyle(.secondary)
                    if !editMode.isEditing {
                        Button { model.dial(e.num, sub: e.sub) } label: {
                            Image(systemName: "phone.fill").font(.system(size: 18)).foregroundStyle(Color.accentColor)
                                .frame(width: 40, height: 40).background(Color(.systemGray6), in: Circle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Call"))
                        .accessibilityIdentifier("recent.call.\(e.id)")
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 51 }
                .contentShape(Rectangle())
                // In Select mode a tap selects the line (the List's own selection) instead of opening the caller.
                .gesture(TapGesture().onEnded { card = e.num; showsCard = true }, including: editMode.isEditing ? .subviews : .all)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    // Like Phone: a swipe deletes the entry at once (from the Android phone and every device).
                    Button(role: .destructive) { model.deleteRecents(g.ids) } label: { Label("Delete", systemImage: "trash") }
                    Button { message(e.num) } label: { Label("Message", systemImage: "message") }.tint(.teal)
                }
                .contextMenu {
                    Button { model.dial(e.num, sub: e.sub) } label: { Label("Call", systemImage: "phone") }
                    Button { message(e.num) } label: { Label("Message", systemImage: "message") }
                    Button { UIPasteboard.general.string = e.num } label: { Label("Copy", systemImage: "doc.on.doc") }
                    if model.isBlocked(e.num) {
                        Button { model.setBlocked(e.num, false) } label: { Label("Unblock this Caller", systemImage: "hand.raised.slash") }
                    } else {
                        Button(role: .destructive) { blocking = e.num } label: { Label("Block this Caller", systemImage: "hand.raised") }
                    }
                    Button(role: .destructive) { model.deleteRecents(g.ids) } label: { Label("Delete from Recents", systemImage: "trash") }
                }
                    }
    }

    /// One line of Recents: a call, or several in a row from one number in the same direction.
    struct RecentGroup: Identifiable {
        var first: CallEntry
        var ids: [Int64]
        var count: Int { ids.count }
        var id: Int64 { first.id }
    }

    private struct Day { let title: String; let rows: [RecentGroup] }

    private var days: [Day] {
        let cal = Fa.calendar
        var out: [Day] = []
        var current: (key: DateComponents, title: String, rows: [RecentGroup])?
        for e in entries {
            let d = Date(millis: e.date)
            let key = cal.dateComponents([.year, .month, .day], from: d)
            if current?.key != key {
                if let c = current { out.append(Day(title: c.title, rows: c.rows)) }
                current = (key, dayTitle(d), [])
            }
            let missed = e.type == 3 || e.type == 5
            if var last = current!.rows.last, last.first.num == e.num,
               (last.first.type == 3 || last.first.type == 5) == missed, last.first.type == e.type || missed {
                last.ids.append(e.id); current!.rows[current!.rows.count - 1] = last
            } else {
                current!.rows.append(RecentGroup(first: e, ids: [e.id]))
            }
        }
        if let c = current { out.append(Day(title: c.title, rows: c.rows)) }
        return out
    }

    /// The time today, "Yesterday", the weekday within a week, then the date: as Phone writes it.
    private func recentTime(_ ms: Int64) -> String {
        let d = Date(millis: ms)
        return Fa.calendar.isDateInToday(d) ? d.formatted(Fa.style(date: .omitted, time: .shortened)) : dayTitle(d)
    }

    private func dayTitle(_ d: Date) -> String { CallText.day(d) }

    private var entries: [CallEntry] {
        var list = model.data.recents
        if missedOnly { list = list.filter { $0.type == 3 || $0.type == 5 } }
        if !search.isEmpty {
            let q = SearchText.Query(search)
            // Somebody who called a hundred times is looked at once.
            var known: [String: Bool] = [:]
            list = list.filter { e in
                let who = e.num + "\n" + (e.name ?? "")
                if let k = known[who] { return k }
                let k = q.matches(names: [e.name ?? "", model.name(for: e.num) ?? ""], numbers: [e.num])
                known[who] = k
                return k
            }
        }
        return Array(list.prefix(500))
    }

    private func icon(_ type: Int) -> String {
        switch type {
        case 2: "arrow.up.right"
        case 6: "nosign"
        default: "arrow.down.left"
        }
    }
}

struct KeypadView: View {
    @Environment(\.appModel) private var model
    @Environment(\.router) private var router
    @State private var number = ""
    @State private var longPressedZero = false
    @State private var sub: Int?
    @State private var adding = false

    private let keys: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")],
    ]

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        GeometryReader { area in
            WithPerceptionTracking { pad(in: area.frame(in: .global)) }
        }
        .overlay(alignment: .topTrailing) {
            if !number.isEmpty && model.name(for: number) == nil {
                Button { adding = true } label: { Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 25)) }
                    .foregroundStyle(.primary).padding(.trailing, 18).padding(.top, 6)
                    .disabled(!model.linkState.isConnected)
                    .accessibilityLabel(Text("Add Number")).accessibilityIdentifier("keypad.addNumber")
            }
        }
        .sheet(isPresented: $adding) {
            AddContactView(phone: number).environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
        }
        .onAppear {
            #if DEBUG
            // -TetherDemoKeypad <digits>: a typed number, to check the as-you-type grouping.
            let args = ProcessInfo.processInfo.arguments
            if number.isEmpty, let i = args.firstIndex(of: "-TetherDemoKeypad"), i + 1 < args.count { number = args[i + 1] }
            #endif
            takeRouted()
        }
        .onChangeCompat(of: router.keypadNumber) { _ in takeRouted() }
    }

    /// The SIM a call from here takes: the one chosen above the number, while it is in the phone, else the usual one.
    private var line: Int? { sub.flatMap { s in model.sims.contains { $0.sub == s } ? s : nil } ?? model.keypadSim }

    /// Laid out as the iPhone's keypad: every measure is a share of the screen (keys 88 pt on a 440 pt wide one), and
    /// the call button ends at the same height. [area] is this view's place on the screen.
    @ViewBuilder private func pad(in area: CGRect) -> some View {
        let screen = UIScreen.main.bounds
        let side = min(screen.width * 0.2, screen.height * 0.092)
        let unit = side / 88
        VStack(spacing: 0) {
            KeypadLine(line: line) { sub = $0 }.frame(height: 29).padding(.top, 2)
            VStack(spacing: 4) {
                Text(number.isEmpty ? " " : model.formatted(number))
                    .font(.system(size: 38, weight: .regular))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("keypad.number")
                    .accessibilityAction(named: Text("Paste")) { if let s = UIPasteboard.general.string { paste(s) } }
                    .accessibilityAction(named: Text("Copy")) { if !number.isEmpty { UIPasteboard.general.string = number } }
                Group {
                    if let name = model.name(for: number), !number.isEmpty {
                        Text(name).foregroundStyle(.secondary)
                    } else {
                        Text(verbatim: " ")
                    }
                }
                .font(.v(.callout))
            }
            .frame(maxWidth: .infinity)
            .overlay { NumberEditMenu(number: number, paste: paste) }
            .padding(.horizontal, 32)
            .padding(.top, max(2, screen.height * 0.102 - area.minY - 31))
            Spacer(minLength: 0)
            VStack(spacing: 20 * unit) {
                ForEach(keys.indices, id: \.self) { r in
                    HStack(spacing: 24 * unit) {
                        ForEach(keys[r], id: \.0) { k in
                            Button {
                                if k.0 == "0" && longPressedZero { longPressedZero = false; return }
                                longPressedZero = false
                                KeyTone.play(k.0)
                                number.append(k.0)
                            } label: {
                                DialKeyLabel(key: k.0, letters: k.1, unit: unit)
                            }
                            .buttonStyle(DialKeyStyle(side: side))
                            .accessibilityIdentifier("key.\(k.0)")
                            // Hold 0 for "+" (the tap that ends the hold must not add a 0 as well).
                            .simultaneousGesture(LongPressGesture().onEnded { _ in if k.0 == "0" { number.append("+"); longPressedZero = true } })
                        }
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 24 * unit) {
                Color.clear.frame(width: side, height: side)
                // A carrier code (*100#, *140*1#…) is a USSD request, answered in the USSD sheet, not a call.
                Button {
                    // Empty: the last dialed number comes back, as in Phone.
                    if number.isEmpty { number = model.data.recents.first { $0.type == 2 }?.num ?? ""; return }
                    if UssdCode.isValid(number) { model.startUssd(number, sub: line) } else { model.dial(number, sub: line) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { number = ""; longPressedZero = false }
                } label: {
                    Image(systemName: "phone.fill").font(.system(size: 33.5 * unit)).foregroundStyle(.white).accessibilityLabel(Text("Call"))
                        .frame(width: side, height: side).glass(in: Circle(), tint: .dialGreen)
                }
                .disabled(!model.linkState.isConnected)
                .accessibilityIdentifier("keypad.call")
                Button { if !number.isEmpty { number.removeLast() } } label: {
                    Image(systemName: "delete.left.fill").font(.system(size: 27)).symbolRenderingMode(.palette)
                        .foregroundStyle(Color.primary, Color(.systemGray5))
                        .frame(width: side, height: side).accessibilityLabel(Text("Delete"))
                }
                // Held: clears the whole number, as in the Phone app.
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in number = "" })
                .accessibilityIdentifier("keypad.delete")
                .accessibilityAction(named: Text("Clear")) { number = "" }
                .opacity(number.isEmpty ? 0 : 1)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.top, 26.4 * unit)
            .padding(.bottom, max(8, area.maxY - screen.height * 0.834))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The number in what was copied takes the place of the typed one.
    private func paste(_ copied: String) {
        let n = PhoneNumber.dialable(copied)
        if n.isEmpty { model.flash(String(localized: "There is no number in the copied text.")) } else { number = n; longPressedZero = false }
    }

    /// A number from a link the owner did not call yet (cancelled, or the Android phone was not connected).
    private func takeRouted() {
        guard let n = router.keypadNumber else { return }
        number = n
        router.keypadNumber = nil
    }
}

/// Above the number, where an iPhone with two SIMs names the line a call takes; a tap lists the others. While the Android
/// phone is out of reach it says so instead: nothing can be called then.
struct KeypadLine: View {
    @Environment(\.appModel) private var model
    let line: Int?
    let choose: (Int) -> Void

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        if model.isPaired && !model.linkState.isConnected {
            HStack(spacing: 6) {
                Circle().fill(model.linkColor).frame(width: 7, height: 7)
                Text(model.linkText)
            }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary).frame(height: 29)
            .accessibilityElement(children: .combine).accessibilityIdentifier("keypad.link")
        } else if model.sims.count > 1, let now = model.sims.first(where: { $0.sub == line }) {
            Menu {
                ForEach(model.sims) { sim in
                    Toggle(isOn: Binding(get: { sim.sub == now.sub }, set: { _ in choose(sim.sub) })) {
                        Text(name(sim))
                        Text(detail(sim))
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(name(now)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                }
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary)
                .padding(.horizontal, 12).frame(height: 29).background(Color(.secondarySystemBackground), in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("keypad.line")
        }
    }

    /// The SIM's own name, as the owner gave it; two of the same are told apart by their place.
    private func name(_ sim: SimInfo) -> String {
        let n = sim.name.isEmpty ? sim.carrier : sim.name
        return n.isEmpty || model.sims.contains { $0.sub != sim.sub && ($0.name.isEmpty ? $0.carrier : $0.name) == n } ? model.simLabel(sim) : n
    }

    private func detail(_ sim: SimInfo) -> String {
        if let n = sim.number, !n.isEmpty { return model.formatted(n) }
        return sim.carrier.isEmpty || sim.carrier == name(sim) ? String(localized: "SIM \(sim.slot + 1)") : sim.carrier
    }
}

/// The keypad's star and hash: square-ended and upright, unlike the ones in the system font. Drawn on a grid of 144.
struct KeypadMark: Shape {
    let star: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        func polygon(_ points: [(CGFloat, CGFloat)], turn: CGFloat = 0) {
            let t = CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: rect.width / 144, y: rect.width / 144).rotated(by: turn * .pi / 180)
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1).applying(t) })
            p.closeSubpath()
        }
        if star {
            polygon([(-18, -66), (18, -66), (12, 0), (18, 66), (-18, 66), (-12, 0)])
            for turn: CGFloat in [-60.5, 60.5] { polygon([(-16, -69), (16, -69), (12, 0), (16, 69), (-16, 69), (-12, 0)], turn: turn) }
        } else {
            polygon([(-42, -71), (-11, -71), (-16, 72), (-47, 72)])
            polygon([(14, -71), (45, -71), (41, 72), (9, 72)])
            polygon([(-69, -41), (70, -41), (70, -12), (-69, -12)])
            polygon([(-71, 9), (68, 9), (68, 39), (-71, 39)])
        }
        return p
    }
}

/// The digit and its letters; star and hash stand in the middle.
struct DialKeyLabel: View {
    @Environment(\.colorScheme) private var scheme
    let key: String
    let letters: String
    let unit: CGFloat

    var body: some View {
        if key == "*" || key == "#" {
            // A plain colour: the glass dims a shape filled with the semantic one, unlike text.
            KeypadMark(star: key == "*").fill(scheme == .dark ? Color.white : Color.black).frame(width: 24 * unit, height: 24 * unit).accessibilityLabel(Text(verbatim: key))
        } else {
            ZStack {
                Text(verbatim: key).font(.system(size: 41 * unit, weight: .semibold)).offset(y: -8.5 * unit)
                Text(verbatim: letters).font(.system(size: (letters == "+" ? 17 : 12) * unit, weight: .bold)).kerning(letters == "+" ? 0 : 0.5)
                    .offset(y: (letters == "+" ? 13.4 : 15.4) * unit)
            }
        }
    }
}

/// A round grey key that lights up while pressed.
struct DialKeyStyle: ButtonStyle {
    let side: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.primary)
            .frame(width: side, height: side)
            .glass(in: Circle())
            .overlay(Circle().fill(Color.primary.opacity(configuration.isPressed ? 0.22 : 0)))
            .contentShape(Circle())
            .animation(.easeOut(duration: configuration.isPressed ? 0 : 0.3), value: configuration.isPressed)
    }
}

/// The system's keypad tones (silent with the ring switch off).
enum KeyTone {
    static func play(_ key: String) {
        guard let i = "0123456789*#".firstIndex(of: Character(key)) else { return }
        AudioServicesPlaySystemSound(SystemSoundID(1200 + "0123456789*#".distance(from: "0123456789*#".startIndex, to: i)))
    }
}

/// The card behind a number: the contact's, or one for a number nobody saved.
struct CallerCard: View {
    @Environment(\.appModel) private var model
    let number: String
    var fromCalls = false
    /// Closes the sheet the card is shown in, before a call or a conversation opens.
    var leave: () -> Void = {}
    @State private var adding = false
    @State private var confirmBlock = false

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let key = PhoneNumber.matchKey(number)
        Group {
            if let c = model.data.contacts.first(where: { $0.phones.contains { PhoneNumber.matchKey($0.n) == key } }) {
                ContactDetailView(contact: c, fromCalls: fromCalls, leave: leave)
            } else {
                unknown
            }
        }
        .sheet(isPresented: $adding) {
            AddContactView(phone: number).environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
        }
    }

    private var unknown: some View {
        let size: CardSize = fromCalls ? .calls : .contacts
        return List {
            Section {
                CardHeader(name: model.displayName(number), avatarName: "", size: size) {
                    CardAction(title: "Message", icon: "message.fill", side: size.action) { leave(); Router.shared.write(to: number) }
                    CardAction(title: "Call", icon: "phone.fill", side: size.action) { leave(); model.call(number) }
                }
            }
            CallHistoryBox(title: model.displayName(number), calls: model.history([number]), picture: nil)
            RecordingsBox(numbers: [number], picture: nil)
            Section {
                Button("New contact") { adding = true }.disabled(!model.linkState.isConnected)
                Button("Copy") { UIPasteboard.general.string = number }
            }
            .listRowBackground(Color.cardBox)
            Section {
                if model.isBlocked(number) {
                    Button("Unblock this Caller") { model.setBlocked(number, false) }
                } else {
                    Button("Block this Caller", role: .destructive) { confirmBlock = true }
                }
            }
            .listRowBackground(Color.cardBox)
            .disabled(!model.linkState.isConnected)
        }
        .cardLook(size: size)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(model.displayName(number), isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block Contact", role: .destructive) { model.setBlocked(number, true) }
        } message: {
            Text("You will not receive phone calls or messages from people on the block list.")
        }
    }
}

/// One of the round buttons under the name on a contact's card.
struct CardAction: View {
    let title: LocalizedStringKey
    let icon: String
    var side = CardSize.contacts.action
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: side * 0.363)).foregroundStyle(.white)
                .frame(width: side, height: side)
                .clearGlass(light: 0.5)
        }
        .accessibilityLabel(Text(title))
        .buttonStyle(.borderless)
    }
}
