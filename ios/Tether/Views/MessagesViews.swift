import Perception
import SwiftUI
import TetherCore

struct MessagesView: View {
    @Environment(\.appModel) private var model
    @Environment(\.router) private var router
    @State private var search = ""
    @State private var path: [Int64] = []
    @State private var composing = false
    @State private var composeTo = ""
    @State private var deleting: Conversation?
    @State private var blocking: String?
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<Int64> = []
    @State private var folder = MessageFolder.inbox
    @State private var unreadOnly = false
    @State private var draftsOnly = false
    /// Edit Pins.
    @State private var pinning = false
    /// What the search found, and whether all the people are shown.
    @State private var found: MessageSearch.Found?
    @State private var everyone = false
    @State private var managing = false
    @State private var showStarred = false
    @State private var confirmDeleteSelected = false
    /// "Read All" from the row at the top of the list: asks first (it marks the texts read on the Android phone too).
    @State private var confirmReadAll = false

    private var selecting: Bool { editMode.isEditing }
    private var visibleConversations: [Conversation] {
        let all = model.conversations.filter { $0.spam == (folder == .spam) }
        if unreadOnly { return all.filter { $0.unread > 0 } }
        if draftsOnly { return all.filter { !draft($0).isEmpty } }
        return all
    }

    /// The circles stand on top of the plain list only: a filter, a search and selecting show every conversation as a row.
    private var pins: [Conversation] {
        folder == .inbox && !unreadOnly && !draftsOnly && !selecting && search.isEmpty ? model.pinned(model.conversations.filter { !$0.spam }) : []
    }

    /// A sender without a number cannot be written to.
    private func draft(_ c: Conversation) -> String { PhoneNumber.matchKey(c.address).isEmpty ? "" : model.draft(for: c.address) }

    private var title: LocalizedStringKey {
        switch folder {
        case .spam: "Spam"
        case .deleted: "Recently Deleted"
        case .inbox: unreadOnly ? "Unread" : draftsOnly ? "Drafts" : "Messages"
        }
    }
    /// Only conversations that are still on screen are acted on: one deleted or filtered out meanwhile is not.
    private var selected: [Conversation] { visibleConversations.filter { selection.contains($0.thread) } }

    private func startSelecting() {
        hideKeyboard()
        search = ""
        selection = []
        withAnimation { editMode = .active }
    }

    private func finishSelecting() {
        selection = []
        withAnimation { editMode = .inactive }
    }

    /**
     * The list always has a selection, so it offers the two-finger swipe that selects several conversations at once, as
     * Messages does (#93). Outside selecting, a row the list selects by a tap is opened and not kept (since 1.3.1 a tap
     * must open the conversation); several rows (the two-finger swipe) start selecting with them. A search hit's tag is
     * a message id, never kept as a conversation: its conversation opens.
     */
    private var listSelection: Binding<Set<Int64>> {
        Binding(get: { selecting ? selection : [] }, set: { new in
            if selecting { selection = new; return }
            if pinning { return }
            if !search.isEmpty {
                guard let id = new.first else { return }
                if let place = Self.personPlace(id) { if people.indices.contains(place) { path = [people[place].thread] } }
                else if let hit = found?.texts.first(where: { $0.id == id }) { path = [hit.thread] }
                return
            }
            if new.count > 1 {
                hideKeyboard()
                selection = new
                withAnimation { editMode = .active }
            } else if let t = new.first {
                path = [t]
            }
        })
    }

    @ViewBuilder private func muteButton(_ c: Conversation) -> some View {
        let muted = model.isMuted(c.thread)
        Button { model.setMuted(c.thread, !muted) } label: {
            Label(muted ? "Show Alerts" : "Hide Alerts", systemImage: muted ? "bell" : "bell.slash")
        }
    }

    /// Somebody in the contacts never goes to Spam.
    @ViewBuilder private func spamButton(_ c: Conversation) -> some View {
        if c.spam {
            Button { model.notSpam(c.address) } label: { Label("Not Spam", systemImage: "tray.and.arrow.up") }
        } else if model.name(for: c.address) == nil {
            Button { model.moveToSpam(c.address) } label: { Label("Move to Spam", systemImage: "xmark.bin") }
        }
    }

    @ViewBuilder private func pinButton(_ c: Conversation) -> some View {
        if !c.spam {
            let on = model.isPinned(c.address)
            Button { withAnimation { model.setPinned(c.address, !on) } } label: { Label(on ? "Unpin" : "Pin", systemImage: on ? "pin.slash" : "pin") }
        }
    }

    @ViewBuilder private func conversationMenu(_ c: Conversation) -> some View {
        pinButton(c)
        muteButton(c)
        spamButton(c)
        if model.isBlocked(c.address) {
            Button { model.setBlocked(c.address, false) } label: { Label("Unblock", systemImage: "hand.raised.slash") }
        } else {
            Button(role: .destructive) { blocking = c.address } label: { Label("Block", systemImage: "hand.raised") }
        }
        Button(role: .destructive) { deleting = c } label: { Label("Delete", systemImage: "trash") }
    }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack(path: $path) {
            Group {
            if folder == .deleted { RecentlyDeletedList() } else {
            // A tap on a row opens it, two fingers swiped down the rows select them (listSelection).
            List(selection: listSelection) {
                // Search hits are messages, whose ids must not mix with the selected conversations' ids.
                if !search.isEmpty && !selecting {
                    // Looked for beside the screen (MessageSearch): what was found last stays until the next is there.
                    let people = self.people, texts = found?.texts ?? []
                    if let found, found.isEmpty, found.query == search { Text("No results").foregroundStyle(.secondary) }
                    if !people.isEmpty {
                        Section {
                            ForEach(Array(people.prefix(everyone ? people.count : 4).enumerated()), id: \.element.thread) { i, c in
                                NavigationLink(value: c.thread) { SearchPersonRow(conversation: c) }
                                    .tag(Self.personTag(i))
                                    .accessibilityIdentifier("searchPerson.\(c.thread)")
                            }
                            if people.count > 4 && !everyone {
                                Button("Show All (\(people.count))") { withAnimation { everyone = true } }.font(.v(.subheadline))
                            }
                        } header: { Text("Conversations").font(.v(.headline)).foregroundStyle(.primary).textCase(nil) }
                    }
                    if !texts.isEmpty {
                        Section {
                            ForEach(texts) { m in
                                NavigationLink(value: m.thread) { SearchTextRow(message: m, typed: found?.query ?? "") }
                                    .accessibilityIdentifier("searchHit.\(m.id)")
                            }
                        } header: { Text("Messages").font(.v(.headline)).foregroundStyle(.primary).textCase(nil) }
                    }
                } else {
                    let top = pins, up = Set(top.map(\.thread)), rows = visibleConversations.filter { !up.contains($0.thread) }
                    if !top.isEmpty {
                        PinnedGrid(pins: top, editing: pinning, open: { path = [$0] }) { conversationMenu($0) }
                            .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 12, trailing: 0))
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                    }
                    ForEach(rows) { c in
                        Group {
                            if pinning {
                                HStack(spacing: 4) {
                                    ConversationRow(conversation: c).accessibilityElement(children: .combine).accessibilityIdentifier("conversation.\(c.thread)")
                                    PinButton { withAnimation { model.setPinned(c.address, true) } }.accessibilityIdentifier("pin.add.\(c.thread)")
                                }
                            } else {
                                NavigationLink(value: c.thread) { ConversationRow(conversation: c, draft: draftsOnly ? draft(c) : nil) }.ownChevron()
                                    .accessibilityIdentifier("conversation.\(c.thread)")
                            }
                        }
                            // On the link, not inside its label, where the list does not see them.
                            .listRowInsets(EdgeInsets(top: 0, leading: 7.7, bottom: 0, trailing: 20))
                            .listRowSeparator(c.thread == rows.first?.thread ? .hidden : .automatic, edges: .top)
                            .swipeActions(edge: .leading) {
                                if c.unread > 0 {
                                    Button { model.markRead(threads: [c.thread]) } label: { Label("Read", systemImage: "envelope.open") }
                                        .tint(.blue)
                                }
                                if c.spam { spamButton(c).tint(.green) } else { pinButton(c).tint(.yellow) }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { deleting = c } label: { Label("Delete", systemImage: "trash") }
                                muteButton(c).tint(.indigo)
                            }
                            .contextMenu { conversationMenu(c) }
                    }
                }
            }
            .listStyle(.plain)
            .accessibilityIdentifier("messages.list")
            .environment(\.editMode, $editMode)
            .overlay {
                if folder == .spam && visibleConversations.isEmpty && search.isEmpty {
                    EmptyStateView("No Spam", systemImage: "xmark.bin")
                } else if draftsOnly && visibleConversations.isEmpty && search.isEmpty {
                    EmptyStateView("No Drafts", systemImage: "square.and.pencil")
                } else if model.conversations.isEmpty && search.isEmpty {
                    EmptyStateView(model.syncing ? "Syncing…" : "No messages",
                                           systemImage: "message",
                                           description: Text(model.isPaired ? "" : "Pair with your Android phone in the Link tab."))
                } else if unreadOnly && visibleConversations.isEmpty && search.isEmpty {
                    EmptyStateView("No Unread Messages", systemImage: "envelope.open")
                }
            }
            .confirmationDialog("Mark all as read?", isPresented: $confirmReadAll, titleVisibility: .visible) {
                Button("Read All") { model.markAllRead() }
                    .accessibilityIdentifier("messages.readAllConfirm")
            } message: {
                Text("\(model.unreadTotal) unread messages will be marked as read here, on your Android phone and on your other devices.")
            }
            .confirmationDialog("\(selected.count) Selected", isPresented: $confirmDeleteSelected, titleVisibility: .visible) {
                Button(selected.count == 1 ? LocalizedStringKey("Delete Conversation") : LocalizedStringKey("Delete \(selected.count) Conversations"),
                       role: .destructive) {
                    model.deleteConversations(selected.map(\.thread))
                    finishSelecting()
                }
            } message: {
                Text(selected.count == 1 ? LocalizedStringKey("It will be deleted from your Android phone too. For 30 days you can recover it in Recently Deleted.")
                     : LocalizedStringKey("They will be deleted from your Android phone too. For 30 days you can recover them in Recently Deleted."))
            }
            .confirmationDialog(deleting.map { model.displayName($0.address) } ?? "",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                if let c = deleting {
                    Button("Delete Conversation", role: .destructive) { model.deleteConversation(c.thread) }
                }
            } message: {
                Text("It will be deleted from your Android phone too. For 30 days you can recover it in Recently Deleted.")
            }
            .confirmationDialog(blocking.map { model.displayName($0) } ?? "",
                                isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
                if let n = blocking {
                    Button("Block Contact", role: .destructive) { model.setBlocked(n, true) }
                }
            } message: {
                Text("You will not receive phone calls or messages from people on the block list.")
            }
            .searchable(text: $search, prompt: Text("Search messages"))
            .task(id: SearchWish(typed: search, texts: search.isEmpty ? 0 : model.data.sms.count)) { await look() }
            // Made ready while the list is looked at: the first letter then has as little to do as the others.
            .task { await Self.finder.prepare(model.data.sms) }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { model.requestSync() }
            }
            }
            .navigationTitle(title)
            .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if selecting {
                        let all = !visibleConversations.isEmpty && selected.count == visibleConversations.count
                        Button(all ? LocalizedStringKey("Deselect All") : LocalizedStringKey("Select All")) {
                            selection = all ? [] : Set(visibleConversations.map(\.thread))
                        }
                        .accessibilityIdentifier("messages.selectAll")
                    } else if folder != .deleted && !pinning {
                        HStack(spacing: 14) {
                        Menu {
                            Button { startSelecting() } label: { Label("Select Messages", systemImage: "checkmark.circle") }
                                .disabled(visibleConversations.isEmpty)
                            if folder == .inbox && !unreadOnly && !draftsOnly {
                                Button { hideKeyboard(); search = ""; withAnimation { pinning = true } } label: { Label("Edit Pins", systemImage: "pin") }
                                    .disabled(visibleConversations.isEmpty)
                            }
                            Button { model.markAllRead(spam: folder == .spam) } label: { Label("Read All", systemImage: "envelope.open") }
                                .disabled(!visibleConversations.contains { $0.unread > 0 })
                        } label: { Text("Edit").fontWeight(.medium) }
                        .tint(.primary)
                        .accessibilityIdentifier("messages.edit")
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if selecting {
                        Button { finishSelecting() } label: { Text("Done").fontWeight(.semibold) }
                            .accessibilityIdentifier("messages.done")
                    } else if pinning {
                        Button { withAnimation { pinning = false } } label: { Text("Done").fontWeight(.semibold) }
                            .accessibilityIdentifier("messages.pinsDone")
                    } else {
                        MessagesFilterMenu(folder: $folder, unreadOnly: $unreadOnly, draftsOnly: $draftsOnly,
                                           starred: { showStarred = true }, manage: { managing = true })
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !selecting && !pinning {
                        Button { hideKeyboard(); composing = true } label: { Image(systemName: "square.and.pencil") }
                            .tint(.primary)
                            .disabled(!model.linkState.isConnected)
                            .accessibilityIdentifier("messages.compose")
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    if selecting {
                        Button("Read") {
                            model.markRead(threads: selected.map(\.thread))
                            finishSelecting()
                        }
                        .disabled(!selected.contains { $0.unread > 0 })
                        .accessibilityIdentifier("messages.read")
                        Spacer()
                        Text("\(selected.count) Selected").font(.subheadline).foregroundStyle(.secondary)
                            .accessibilityIdentifier("messages.selectedCount")
                        Spacer()
                        Button("Delete", role: .destructive) { confirmDeleteSelected = true }
                            .disabled(selected.isEmpty || !model.linkState.isConnected)
                            .accessibilityIdentifier("messages.delete")
                    }
                }
            }
            .navigationDestination(for: Int64.self) { ThreadView(thread: $0) }
            .sheet(isPresented: $managing) {
                ManageFilteringView().environment(\.appModel, AppModel.shared)
            }
            .sheet(isPresented: $showStarred) {
                NavigationStack { StarredView { t in showStarred = false; path = [t] } }
                    .environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
            }
            .sheet(isPresented: $composing, onDismiss: { composeTo = "" }) {
                ComposeView(initialTo: composeTo) { thread in
                    composing = false
                    if let thread { path = [thread] }
                }
                .environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
            }
            .onChangeCompat(of: router.openThread) { t in
                if let t { finishSelecting(); pinning = false; path = [t]; router.openThread = nil }
            }
            // "Send message" on a number inside a bubble: its conversation, or a new one.
            .onChangeCompat(of: router.composeTo) { n in
                guard let n else { return }
                router.composeTo = nil
                if let t = model.thread(for: n) { path = [t] } else { composeTo = n; path = []; composing = true }
            }
            // A notification tapped before this tab was ever shown sets the thread before we exist.
            .onAppear {
                if let t = router.openThread { path = [t]; router.openThread = nil }
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-TetherDemoCompose") { composing = true }   // keyboard screenshots
                if ProcessInfo.processInfo.arguments.contains("-TetherDemoSelect") {   // selection screenshots
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { startSelecting(); selection = [2, 3] }
                }
                #endif
            }
        }
    }

    // MARK: search

    private static let finder = MessageSearch()
    private struct SearchWish: Equatable { let typed: String; let texts: Int }

    /// The rows of people have places of their own among the list's tags: a text's id is a number too.
    private static func personTag(_ i: Int) -> Int64 { Int64.min + 1000 + Int64(i) }
    private static func personPlace(_ tag: Int64) -> Int? { tag < Int64.min + 1_000_000 ? Int(tag - (Int64.min + 1000)) : nil }

    private var people: [Conversation] {
        guard let found, !found.people.isEmpty else { return [] }
        let all = Dictionary(model.conversations.map { ($0.thread, $0) }, uniquingKeysWith: { a, _ in a })
        return found.people.compactMap { all[$0] }
    }

    private func look() async {
        guard !search.trimmingCharacters(in: .whitespaces).isEmpty else { found = nil; everyone = false; return }
        // While letters come quickly only the last one is looked for.
        if found != nil { try? await Task.sleep(nanoseconds: 60_000_000) }
        if Task.isCancelled { return }
        let r = await Self.finder.find(search, in: model.data.sms, names: model.nameIndex)
        guard !Task.isCancelled, let r else { return }
        found = r
    }
}

/// A conversation found by its person.
private struct SearchPersonRow: View {
    @Environment(\.appModel) private var model
    let conversation: Conversation

    var body: some View { WithPerceptionTracking { bodyContent } }

    private var bodyContent: some View {
        HStack(spacing: 12) {
            Avatar(name: model.displayName(conversation.address), photo: model.photo(for: conversation.address), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.displayName(conversation.address)).font(.v(.body).weight(.semibold)).lineLimit(1)
                Text(MessageText.plain(conversation.last.body)).font(.v(.subheadline)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

/// A text with the words in it, which stand out.
private struct SearchTextRow: View {
    @Environment(\.appModel) private var model
    let message: Sms
    let typed: String

    var body: some View { WithPerceptionTracking { bodyContent } }

    private var bodyContent: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.displayName(message.addr)).font(.v(.subheadline).weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text(shortTime(message.date)).font(.v(.footnote)).foregroundStyle(.secondary).fixedSize()
            }
            Text(marked).font(.v(.subheadline)).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    private var marked: AttributedString {
        var s = AttributedString(MessageSearch.excerpt(MessageText.plain(message.body), for: typed))
        if let r = s.range(of: typed.trimmingCharacters(in: .whitespaces), options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) { s[r].foregroundColor = .primary }
        return s
    }
}

struct ConversationRow: View {
    @Environment(\.appModel) private var model
    let conversation: Conversation
    /// Shown instead of the newest text (Filter By › Drafts).
    var draft: String?

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        HStack(spacing: 0) {
            // Unread marker, at the very edge as in Messages.
            Circle().fill(conversation.unread > 0 ? Color.blue : Color.clear).frame(width: 10.6, height: 10.6)
            Avatar(name: model.displayName(conversation.address), photo: model.photo(for: conversation.address), size: 45)
                .padding(.leading, 7.7).padding(.trailing, 12)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(model.displayName(conversation.address)).font(.v(.body).weight(.semibold)).lineLimit(1).layoutPriority(1)
                    if model.isMuted(conversation.thread) {
                        Image(systemName: "moon.fill").font(.v(.caption)).foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Alerts hidden"))
                    }
                    if model.isBlocked(conversation.address) {
                        Image(systemName: "hand.raised.fill").font(.v(.caption)).foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Blocked"))
                    }
                    Spacer(minLength: 0)
                    // Two SIMs: which one, small beside the time, so the rows keep the height they have in Messages.
                    // A long name or number comes first: beside it only the SIM's slot number is shown.
                    if let sim = model.simName(conversation.last.sub) {
                        let slot = (model.sims.first { $0.sub == conversation.last.sub }?.slot ?? 0) + 1
                        ViewThatFits(in: .horizontal) {
                            Text(sim).font(.system(size: 10.5, weight: .medium)).fixedSize()
                            Text(verbatim: "\(slot)").font(.system(size: 10, weight: .semibold)).fixedSize()
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(lineWidth: 1))
                                .accessibilityLabel(Text(sim))
                        }
                        .foregroundStyle(Color.secondary.opacity(0.8))
                    }
                    Text(shortTime(conversation.last.date)).font(.v(.subheadline)).foregroundStyle(.secondary).fixedSize()
                    Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                        .padding(.leading, 4)
                }
                // On the side its own language starts from, as Messages does.
                let preview = draft ?? MessageText.plain(conversation.last.body)
                Text(draft == nil ? preview : String(localized: "Draft: \(preview)")).font(.v(.subheadline)).foregroundStyle(.secondary).lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .environment(\.layoutDirection, TextSide.rightToLeft(preview) ? .rightToLeft : .leftToRight)
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
        }
        .frame(minHeight: 93.4)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 75.3 }
        .alignmentGuide(.listRowSeparatorTrailing) { $0.width + 4 }
    }
}

/// The direction of a text: that of its first letter.
enum TextSide {
    static func rightToLeft(_ s: String) -> Bool {
        guard let c = s.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
        return (0x0590...0x08FF).contains(c.value) || (0xFB1D...0xFEFC).contains(c.value)
    }
}

struct ThreadView: View {
    @Environment(\.appModel) private var model
    @Environment(\.router) private var router
    let thread: Int64
    @State private var sub: Int?
    @State private var confirmDelete = false
    @State private var confirmBlock = false
    @State private var info = false
    /// Selecting messages (to delete, copy or forward several).
    @State private var selecting = false
    @State private var picked: Set<Int64> = []
    /// How many of the newest messages are drawn ([ThreadWindow]); "Show earlier messages" adds more.
    @State private var shownCount = ThreadWindow.page
    @State private var confirmDeletePicked = false
    @State private var selectingText: Sms?
    @State private var forwarding: ForwardDraft?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var stickers = false
    @ObservedObject private var backgrounds = ChatBackgrounds.shared

    private var address: String { model.messages(thread: thread).last?.addr ?? "" }

    /// The id of the transcript's end, below the last bubble and its status line.
    static let endID = "thread.end"
    /// Changes when the transcript's end changes: a text added or removed, the newest one replaced (a sent text's
    /// placeholder by the Android phone's row) or its state changing (sending, sent, not delivered).
    static func tailKey(_ messages: [Sms]) -> String {
        guard let last = messages.last else { return "0" }
        return "\(messages.count)-\(last.id)-\(last.box)"
    }

    /// One row of the transcript: the message plus what Messages derives from its neighbours.
    private struct Row: Identifiable {
        let message: Sms
        let header: String?      // centred day/time line above the bubble
        let tail: Bool           // last bubble of a run from the same side
        let status: String?      // under the newest outgoing bubble
        let failed: Bool
        var id: Int64 { message.id }
    }

    private func rows(_ msgs: [Sms]) -> [Row] {
        var out: [Row] = []
        let lastMine = msgs.last(where: { !$0.incoming })?.id
        for (i, m) in msgs.enumerated() {
            let prev = i > 0 ? msgs[i - 1] : nil
            let next = i + 1 < msgs.count ? msgs[i + 1] : nil
            let gap: Int64 = 15 * 60_000
            // With two SIMs the line above a run says which SIM it is on, and a change of SIM starts a new run.
            let sim = model.simName(m.sub)
            let simChanged = sim != nil && prev != nil && prev!.sub != m.sub
            let header = (prev == nil || m.date - prev!.date > gap || simChanged)
                ? transcriptTime(m.date) + (sim.map { " · \($0)" } ?? "") : nil
            let tail = next == nil || next!.incoming != m.incoming || next!.date - m.date > gap
            var status: String?
            if m.box == 5 { status = String(localized: "Not Delivered") }
            else if m.box == 4 || m.box == 6 { status = String(localized: "Sending…") }
            else if m.id == lastMine && !m.incoming { status = String(localized: "Sent as Text Message") }
            out.append(Row(message: m, header: header, tail: tail, status: status, failed: m.box == 5))
        }
        return out
    }

    private func startSelecting(_ id: Int64) {
        hideKeyboard()
        picked = [id]
        withAnimation { selecting = true }
    }

    private func finishSelecting() {
        picked = []
        withAnimation { selecting = false }
    }

    private func forward(_ messages: [Sms]) {
        hideKeyboard()
        forwarding = ForwardDraft(body: messages.joinedText)
        finishSelecting()
    }

    /// SimBridge: how many of the newest texts the transcript shows (more with "Earlier messages").
    private static let page = 250
    @State private var limit = ThreadView.page

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let msgs = model.messages(thread: thread)
        // Reaction texts show on the message they quote, not as bubbles of their own.
        let reacted = ReactedThread(msgs)
        let name = model.displayName(address)
        // In the transcript's order, of the bubbles shown (reaction texts folded into one are not); a message deleted
        // meanwhile is no longer selected.
        // SimBridge: the newest `limit` texts; "Earlier messages" shows more. A very long conversation (a bank's, with
        // thousands) as one plain stack is slow to lay out, and as a lazy one it sometimes drew nothing at all.
        let window = Array(reacted.messages.suffix(limit))
        let hidden = reacted.messages.count - window.count
        let shown = window
        let chosen = shown.filter { picked.contains($0.id) }
        let allChosen = !shown.isEmpty && chosen.count == shown.count
        let look = backgrounds.of(address), tone = look.map(ChatTone.init)
        ScrollViewReader { proxy in
            ScrollView {
                // SimBridge: a plain stack for ordinary conversations. A lazy one, anchored at the bottom, sometimes drew
                // nothing at all for long texts (a bank's) until the screen was opened again (iOS 17/18).
                TranscriptStack(lazy: false) {
                    if hidden > 0, let first = window.first {
                        Button {
                            limit += Self.page
                            // Keep the text that was at the top where it was.
                            DispatchQueue.main.async { proxy.scrollTo(first.id, anchor: .top) }
                        } label: {
                            Label("Earlier messages", systemImage: "arrow.up.circle")
                                .font(.v(.footnote).weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(tone == nil ? Color(.tertiarySystemFill) : Color(.systemGray5), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 10)
                        .accessibilityIdentifier("thread.earlier")
                    }
                    ForEach(rows(window)) { r in
                        if let h = r.header {
                            Text(h).font(.v(.caption2).weight(.medium)).chatNote(tone)
                                .padding(.top, 14).padding(.bottom, 6)
                        }
                        Bubble(message: r.message, tail: r.tail, reactions: reacted.reactions[r.message.id] ?? [],
                               reactionTexts: reacted.folded[r.message.id] ?? [],
                               onReact: { model.sendSms(to: address, body: $0, sub: sub) },
                               onSelectText: { hideKeyboard(); selectingText = r.message },
                               onForward: { forward([r.message]) },
                               onSelect: { startSelecting(r.message.id) })
                            .modifier(SelectableRow(id: r.message.id, selecting: selecting, picked: picked.contains(r.message.id), label: r.message.body) {
                                picked.formSymmetricDifference([r.message.id])
                            })
                            .padding(.bottom, r.tail ? 14 : 5)
                            .id(r.message.id)
                        if let st = r.status {
                            Text(st).font(.v(.caption2).weight(r.failed ? .semibold : .regular))
                                .foregroundStyle(r.failed ? Color.red : tone?.letters ?? Color.secondary)
                                .shadow(color: tone == .dark ? .black.opacity(0.35) : .clear, radius: 3)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.trailing, 6).padding(.top, -4).padding(.bottom, 8)
                        }
                    }
                    // The very end of the transcript, below the last status line ("Sending…", "Sent as Text Message"):
                    // scrolling to the last bubble left that line, and after a send the newest text, under the composer.
                    Color.clear.frame(height: 1).id(ThreadView.endID)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .accessibilityIdentifier("thread.transcript")
            .environment(\.chatTone, tone)
            .bottomAnchoredCompat(proxy, last: reacted.messages.isEmpty ? nil : ThreadView.endID)
            .task(id: thread) {
                // Once laid out, show the newest message (also when the stack's first pass measured it short).
                try? await Task.sleep(nanoseconds: 120_000_000)
                if !model.messages(thread: thread).isEmpty { proxy.scrollTo(ThreadView.endID, anchor: .bottom) }
            }
            .scrollDismissesKeyboard(.interactively)
            // A new text, a sent text taking its place from the Android phone (same count, new id) or its status changing:
            // to the end, after the layout has the new rows.
            .onChangeCompat(of: ThreadView.tailKey(reacted.messages)) { _ in
                DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(ThreadView.endID, anchor: .bottom) } }
            }
            // The keyboard coming up (the composer focused) shortens the transcript: keep its end in view, as Messages does.
            .onChangeCompat(of: focused) { on in
                guard on else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { proxy.scrollTo(ThreadView.endID, anchor: .bottom) } }
            }
            .onChangeCompat(of: msgs.count) { _ in
                if model.appActive { model.markRead(thread: thread) }
                // A text from the other side on another SIM: the reply goes out on that one (see TextSim).
                let preferred = model.preferredSim(for: address)
                if preferred != sub { sub = preferred }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selecting { selectionBar(chosen) } else {
                ThreadComposer(address: address, focused: $focused,
                               sub: Binding(get: { sub }, set: { sub = $0; model.setPreferredSim($0, for: address) }))
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if #available(iOS 26, *), !selecting { threadHeader(name) }
        }
        // Behind the bar, the composer and the keyboard too: it does not move when they come and go.
        .background { if let look { ChatBackdrop(look: look).ignoresSafeArea(.all).accessibilityElement().accessibilityIdentifier("thread.background") } }
        .navigationDestination(isPresented: $info) { ConversationPage(address: address, thread: thread) }
        // Another conversation is asked for (a notification): not under the page behind this one's name.
        .onChangeCompat(of: router.openThread) { t in if t != nil { info = false } }
        .navigationBarBackButtonHidden(selecting)
        // Like Messages: no tab bar inside a conversation (it sat under the composer and the keyboard).
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if selecting {
                    Button(allChosen ? LocalizedStringKey("Deselect All") : LocalizedStringKey("Select All")) {
                        picked = allChosen ? [] : Set(shown.map(\.id))
                    }
                }
            }
            ToolbarItem(placement: .principal) {
                if selecting {
                    Text("\(chosen.count) Selected").font(.v(.headline))
                        .accessibilityIdentifier("thread.selectedCount")
                } else {
                    if #available(iOS 26, *) {
                        Color.clear.frame(width: 1, height: 1)   // the picture and name hang below the bar (threadHeader)
                    } else {
                        Button { info = true } label: {
                            VStack(spacing: 1) {
                                Avatar(name: name, photo: model.photo(for: address), size: 26)
                                Text(name).font(.v(.caption2)).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("thread.title")
                    }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                if selecting {
                    Button { finishSelecting() } label: { Text("Done").fontWeight(.semibold) }
                        .accessibilityIdentifier("thread.done")
                } else {
                    Menu {
                        let muted = model.isMuted(thread)
                        Color.clear.frame(width: 0, height: 0).onAppear { focused = false }
                        Button { model.call(address, rememberedFor: address) } label: { Label("Call", systemImage: "phone") }
                            .accessibilityIdentifier("thread.call")
                        Button { model.setMuted(thread, !muted) } label: {
                            Label(muted ? "Show Alerts" : "Hide Alerts", systemImage: muted ? "bell" : "bell.slash")
                        }
                        if model.isBlocked(address) {
                            Button { model.setBlocked(address, false) } label: { Label("Unblock this Caller", systemImage: "hand.raised.slash") }
                        } else {
                            Button(role: .destructive) { confirmBlock = true } label: { Label("Block this Caller", systemImage: "hand.raised") }
                        }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Conversation", systemImage: "trash") }
                    } label: { Image(systemName: "ellipsis") }
                    .tint(.primary)
                    .disabled(!model.linkState.isConnected || address.isEmpty)
                    .accessibilityIdentifier("thread.menu")
                }
            }
        }
        .confirmationDialog("\(chosen.count) Selected", isPresented: $confirmDeletePicked, titleVisibility: .visible) {
            Button(chosen.count == 1 ? LocalizedStringKey("Delete Message") : LocalizedStringKey("Delete \(chosen.count) Messages"),
                   role: .destructive) {
                // The reactions on a deleted message go with it (they would come back as texts of their own).
                model.deleteMessages(chosen.flatMap { [$0.id] + (reacted.folded[$0.id] ?? []) })
                finishSelecting()
            }
        } message: {
            Text(chosen.count == 1 ? LocalizedStringKey("It will be deleted from your Android phone too. For 30 days you can recover it in Recently Deleted.")
                 : LocalizedStringKey("They will be deleted from your Android phone too. For 30 days you can recover them in Recently Deleted."))
        }
        .sheet(item: $selectingText) { SelectTextView(text: $0.body) }
        .sheet(item: $forwarding) { draft in
            ComposeView(initialBody: draft.body) { sentTo in
                forwarding = nil
                if let sentTo { Router.shared.open(thread: sentTo) }
            }
            .environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
        }
        .confirmationDialog(name, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Conversation", role: .destructive) { model.deleteConversation(thread); dismiss() }
        } message: {
            Text("It will be deleted from your Android phone too. For 30 days you can recover it in Recently Deleted.")
        }
        .confirmationDialog(name, isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block Contact", role: .destructive) { model.setBlocked(address, true) }
        } message: {
            Text("You will not receive phone calls or messages from people on the block list.")
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-TetherDemoFocus") {   // keyboard screenshots
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { focused = true }
            }
            #endif
            #if DEBUG
            let demo = ProcessInfo.processInfo.arguments
            if demo.contains("-TetherDemoSelectMessages") || demo.contains("-TetherDemoSelectText") {   // screenshots
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    let shown = model.messages(thread: thread)
                    if demo.contains("-TetherDemoSelectText") { selectingText = shown.last }
                    else if let first = shown.first { startSelecting(first.id); picked.formUnion(shown.suffix(2).map(\.id)) }
                }
            }
            #endif
            model.openThread = thread
            model.markRead(thread: thread)
            sub = model.preferredSim(for: address)
        }
        .onDisappear {
            // The view that replaced this one (the real thread after a first text) may already have set its own.
            if model.openThread == thread { model.openThread = nil }
        }
    }

    /// The picture between the bar's buttons with the name on a glass pill under it, as in Messages; opens the contact.
    private func threadHeader(_ name: String) -> some View {
        Button { focused = false; info = true } label: {
            VStack(spacing: -5) {
                Avatar(name: model.name(for: address) ?? "", photo: model.photo(for: address), size: 55).zIndex(1)
                HStack(spacing: 5) {
                    Text(name).font(.v(.subheadline).weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.forward").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).frame(height: 31)
                .glass(in: Capsule())
            }
            .frame(maxWidth: 230)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("thread.title")
        .frame(height: 36, alignment: .bottom)
        .offset(y: -10)
        .frame(maxWidth: .infinity)
    }

    private func selectionBar(_ chosen: [Sms]) -> some View {
        HStack {
            Button(role: .destructive) { confirmDeletePicked = true } label: { Label("Delete", systemImage: "trash") }
                // Texts on the Android phone can only be deleted while it is linked.
                .disabled(chosen.isEmpty || (!model.linkState.isConnected && chosen.contains { $0.id > 0 }))
                .accessibilityIdentifier("thread.selection.delete")
            Spacer()
            Button {
                UIPasteboard.general.string = chosen.joinedText
                model.flash(String(localized: "Copied"))
                finishSelecting()
            } label: { Label("Copy", systemImage: "doc.on.doc") }
                .disabled(chosen.isEmpty)
                .accessibilityIdentifier("thread.selection.copy")
            Spacer()
            Button { forward(chosen) } label: { Label("Forward", systemImage: "arrowshape.turn.up.right") }
                .disabled(chosen.isEmpty)
                .accessibilityIdentifier("thread.selection.forward")
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .padding(.horizontal, 28).padding(.vertical, 12)
        .background(.bar)
    }

}

/// "Today 13:20" / "Yesterday 09:05" / "Mon 13:20" / "12 Nov 2026 at 13:20", as Messages writes it.
func transcriptTime(_ ms: Int64) -> String {
    let d = Date(millis: ms)
    let cal = Calendar.current
    let time = d.formatted(Fa.style(date: .omitted, time: .shortened))
    if cal.isDateInToday(d) { return String(localized: "Today") + " " + time }
    if cal.isDateInYesterday(d) { return String(localized: "Yesterday") + " " + time }
    if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day, days < 7 {
        return d.formatted(Fa.dateTime.weekday(.abbreviated)) + " " + time
    }
    return d.formatted(Fa.dateTime.day().month(.abbreviated).year()) + " " + time
}

/// Message bubble outline: a rounded rectangle, with the small tail Messages draws on the last bubble of a run.
struct BubbleShape: Shape {
    var mine: Bool
    var tail: Bool

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = min(20, rect.height / 2)
        var p = Path(roundedRect: rect, cornerRadius: r, style: .continuous)
        if tail {
            // Drawn for the trailing (outgoing) side, then mirrored for incoming bubbles.
            var t = Path()
            let x = rect.maxX, y = rect.maxY
            t.move(to: CGPoint(x: x - 24, y: y - 2))
            t.addQuadCurve(to: CGPoint(x: x - 8, y: y + 7), control: CGPoint(x: x - 16, y: y + 1))
            t.addQuadCurve(to: CGPoint(x: x - 5, y: y - 7), control: CGPoint(x: x - 13, y: y))
            t.closeSubpath()
            if !mine {
                t = t.applying(CGAffineTransform(translationX: rect.minX + rect.maxX, y: 0).scaledBy(x: -1, y: 1))
            }
            if #available(iOS 17, *) { p = p.union(t) } else { p = Path(p.cgPath.union(t.cgPath)) }   // not addPath: opposite winding would punch a notch where the two overlap
        }
        return p
    }
}

struct Bubble: View {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.chatTone) private var tone
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appModel) private var model
    let message: Sms
    var tail = true
    var reactions: [ReactionMark] = []
    /// The ids of the reaction texts shown as `reactions`: deleted with this message.
    var reactionTexts: [Int64] = []
    /// Sends a reaction text to the other side.
    var onReact: (String) -> Void = { _ in }
    var onSelectText: () -> Void = {}
    var onForward: () -> Void = {}
    var onSelect: () -> Void = {}
    @State private var phone: String?
    @State private var confirmDelete = false
    @State private var reactionBar = false
    @State private var pendingReaction: PendingReaction?

    /// A reaction chosen and waiting for the user's go-ahead: it goes out as a text, which the carrier charges.
    private struct PendingReaction {
        let text: String
        let preview: String
    }

    /// The other side's bubble: on a background a little of it shines through.
    static func incoming(_ tone: ChatTone?, _ scheme: ColorScheme) -> Color {
        guard let tone else { return Color(.systemGray5) }
        return scheme == .dark ? Color(white: 0.22).opacity(tone == .bright ? 0.66 : 0.52) : .white.opacity(tone == .bright ? 0.7 : 0.8)
    }

    /// Only texts that reached or left the Android phone can be quoted.
    private var canReact: Bool { (message.box == 1 || message.box == 2) && !message.addr.isEmpty && !quotable.isEmpty }
    private var quotable: String { message.body.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func choose(_ tapback: Tapback) {
        // Choosing your current reaction again takes it back, as in Messages.
        let removing = reactions.contains { $0.mine && $0.emoji == tapback.emoji }
        let short = quotable.count > 40 ? String(quotable.prefix(40)) + "…" : quotable
        pendingReaction = PendingReaction(text: tapback.text(on: quotable, removing: removing),
                                          // An isolate, so the English wording reads as one piece inside the Persian sentence.
                                          preview: "\u{2068}" + tapback.text(on: short, removing: removing) + "\u{2069}")
        withAnimation { reactionBar = false }
    }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let mine = !message.incoming
        // The shape is drawn in left-to-right coordinates; in right-to-left layouts the sides swap.
        let onRight = (direction == .leftToRight) == mine
        let rich = RichTextCache.shared.entry(for: message, mine: mine)
        VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            if reactionBar {
                ReactionBar(current: reactions.first { $0.mine }?.emoji, pick: choose)
                    .transition(.scale.combined(with: .opacity))
            }
            HStack(spacing: 0) {
                if mine { Spacer(minLength: 60) }
                if Stickers.isJumbo(message.body) {
                    // Only emoji: drawn large without a bubble, as Messages does (a "sticker").
                    Text(message.body).font(.system(size: Stickers.jumboSize(message.body)))
                        .contextMenu { menu(rich.parsed) }
                } else {
                Text(rich.text)
                    // The text's own direction (Persian / English) decides its alignment, whatever the app language.
                    .environment(\.layoutDirection, rich.parsed.rightToLeft ? .rightToLeft : .leftToRight)
                    .multilineTextAlignment(.leading)
                    .tint(mine ? .white : Color("AccentColor"))
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .foregroundStyle(mine ? .white : .primary)
                    .background { BubbleFace(mine: mine, onRight: onRight, tail: tail, tone: tone, scheme: scheme) }
                    .contentShape(.contextMenuPreview, BubbleShape(mine: onRight, tail: false))
                    .environment(\.openURL, OpenURLAction { url in handle(url) })
                    // Double tap, as in Messages; simultaneous so links in the bubble keep working.
                    .simultaneousGesture(TapGesture(count: 2).onEnded {
                        if canReact { hideKeyboard(); withAnimation { reactionBar.toggle() } }
                    })
                    .contextMenu { menu(rich.parsed) }
                    .accessibilityIdentifier("bubble.\(message.id)")
                    .overlay(alignment: mine ? .topLeading : .topTrailing) {
                        if !reactions.isEmpty {
                            ReactionBadge(reactions: reactions).offset(x: mine ? -10 : 10, y: -14)
                        }
                    }
                }
                if message.box == 5 {
                    Image(systemName: "exclamationmark.circle").font(.system(size: 24)).foregroundStyle(.red).padding(.leading, 9)
                }
                if !mine { Spacer(minLength: 60) }
            }
            // One-time code: a one-tap copy button under the bubble, as Messages does.
            if message.incoming, let code = rich.parsed.code {
                Button { copy(code) } label: {
                    Label("Copy code \(code)", systemImage: "doc.on.doc")
                        .font(.v(.caption).weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(tone == nil ? Color(.tertiarySystemFill) : Self.incoming(tone, scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.leading, 8)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, reactions.isEmpty ? 0 : 14)
        .confirmationDialog("Send as a text message?",
                            isPresented: Binding(get: { pendingReaction != nil }, set: { if !$0 { pendingReaction = nil } }),
                            titleVisibility: .visible) {
            if let p = pendingReaction {
                Button("Send") { onReact(p.text) }
            }
        } message: {
            if let p = pendingReaction {
                Text("SMS has no reactions, so this sends the text \(p.preview). It takes about \(SmsLength.parts(p.text)) SMS.")
            }
        }
        #if DEBUG
        .onAppear {   // screenshots
            let args = ProcessInfo.processInfo.arguments
            guard message.body == "We booked the table for 7:30" else { return }
            if args.contains("-TetherDemoReactionBar") { reactionBar = true }
            if args.contains("-TetherDemoReactionConfirm") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { choose(.love) }
            }
        }
        #endif
        .confirmationDialog("Delete Message", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Message", role: .destructive) { model.deleteMessages([message.id] + reactionTexts) }
        } message: {
            Text("It will be deleted from your Android phone too. For 30 days you can recover it in Recently Deleted.")
        }
        .confirmationDialog(phone ?? "", isPresented: Binding(get: { phone != nil }, set: { if !$0 { phone = nil } }),
                            titleVisibility: .visible) {
            if let n = phone {
                Button("Call \(n)") { model.call(n, rememberedFor: message.addr) }
                Button("Send message") { Router.shared.compose(to: n) }
                Button("Copy") { UIPasteboard.general.string = n; model.flash(String(localized: "Copied")) }
            }
        }
    }

    private func copy(_ code: String) {
        UIPasteboard.general.string = code
        model.flash(String(localized: "Code \(code) copied"))
    }

    private func handle(_ url: URL) -> OpenURLAction.Result {
        switch RichTextAction(url) {
        case .copyCode(let c): copy(c); return .handled
        case .phone(let n): hideKeyboard(); phone = n; return .handled
        case .system(let u): return .systemAction(u)
        }
    }

    @ViewBuilder private func menu(_ p: ParsedMessage) -> some View {
        Button { UIPasteboard.general.string = message.body } label: { Label("Copy", systemImage: "doc.on.doc") }
            .onAppear { hideKeyboard() }
        // SimBridge: starred texts, kept on this iPhone only.
        if Starred.shared.ids.contains(message.id) {
            Button { Starred.shared.toggle(message.id) } label: { Label("Unstar", systemImage: "star.slash") }
        } else {
            Button { Starred.shared.toggle(message.id) } label: { Label("Star", systemImage: "star") }
        }
        if canReact {
            Button { withAnimation { reactionBar = true } } label: { Label("React", systemImage: "face.smiling") }
        }
        Button(action: onSelectText) { Label("Select Text", systemImage: "character.cursor.ibeam") }
        Button(action: onForward) { Label("Forward", systemImage: "arrowshape.turn.up.right") }
        Button(action: onSelect) { Label("Select", systemImage: "checkmark.circle") }
        ForEach(Array(p.entities.enumerated()), id: \.offset) { _, e in
            switch e.kind {
            case .code(let c):
                Button { copy(c) } label: { Label("Copy code \(c)", systemImage: "number") }
            case .link(let url):
                Button { UIPasteboard.general.url = url } label: { Label("Copy link", systemImage: "link") }
                ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
            case .phone(let n):
                Button { model.call(n, rememberedFor: message.addr) } label: { Label("Call \(n)", systemImage: "phone") }
                Button { UIPasteboard.general.string = n } label: { Label("Copy \(n)", systemImage: "doc.on.doc") }
            case .email(let a):
                Button { UIPasteboard.general.string = a } label: { Label("Copy \(a)", systemImage: "envelope") }
            case .address:
                EmptyView()
            }
        }
        Divider()
        Button(role: .destructive) { hideKeyboard(); confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
        Text(Date(millis: message.date).formatted(Fa.style(date: .abbreviated, time: .shortened)))
    }
}

/// A transcript row while messages are being selected: a check circle at its start; a tap anywhere on it toggles.
private struct SelectableRow: ViewModifier {
    let id: Int64
    let selecting: Bool
    let picked: Bool
    let label: String
    let toggle: () -> Void

    func body(content: Content) -> some View {
        HStack(spacing: 8) {
            if selecting {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(picked ? Color("AccentColor") : Color.secondary)
            }
            content.allowsHitTesting(!selecting)
        }
        .overlay {
            if selecting {
                Button(action: toggle) { Color.clear.contentShape(Rectangle()) }
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityIdentifier("pick.\(id)")
                    .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
    }
}

/// "Select Text" on a bubble: the message in a read-only text view, where the system's selection handles choose any
/// part to copy. (SwiftUI's `textSelection` only takes the whole text on the older iOS versions the app supports.)
struct SelectTextView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                SelectableText(text: text)
                Text("Hold a word, then drag the handles to choose part of the text.")
                    .font(.footnote).foregroundStyle(.secondary).padding([.horizontal, .bottom])
            }
            .navigationTitle("Select Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SelectableText: UIViewRepresentable {
    let text: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        guard view.text != text else { return }   // setting it again would drop the selection
        let paragraph = NSMutableParagraphStyle()
        // The text's own direction (Persian / English), as in its bubble.
        paragraph.baseWritingDirection = MessageText.parse(text).rightToLeft ? .rightToLeft : .leftToRight
        view.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label, .paragraphStyle: paragraph])
    }
}

/// Text on its way into a new message.
private struct ForwardDraft: Identifiable {
    let id = UUID()
    let body: String
}

extension Array where Element == Sms {
    /// Several messages as one text (Copy and Forward of a selection), one after the other.
    var joinedText: String { map(\.body).joined(separator: "\n") }
}

/// The six Tapback reactions, above a bubble.
private struct ReactionBar: View {
    let current: String?
    let pick: (Tapback) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Tapback.allCases, id: \.self) { t in
                Button { pick(t) } label: {
                    Text(verbatim: t.emoji).font(.title2).frame(width: 42, height: 40)
                        .background(current == t.emoji ? Color("AccentColor").opacity(0.35) : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == t.emoji ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }
}

/// The reactions on a bubble, at its top corner; dimmed while their text is being sent.
private struct ReactionBadge: View {
    let reactions: [ReactionMark]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(reactions.enumerated()), id: \.offset) { _, r in
                Text(verbatim: r.emoji).font(.footnote).opacity(r.sending ? 0.5 : 1)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(Color(.systemGray4), in: Capsule())
        .overlay(Capsule().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Reactions: \(reactions.map(\.emoji).joined(separator: " "))"))
    }
}

/// SimBridge: a new message, laid out like Messages: "To:" at the top (a contact shows as a chip), suggestions with
/// their pictures, recent conversations to pick from, and the same composer as in a conversation (stickers, SIM, send).
struct ComposeView: View {
    @Environment(\.appModel) private var model
    var initialTo = ""
    var initialBody = ""
    let done: (Int64?) -> Void
    @State private var to = ""
    @State private var text = ""
    @State private var sub: Int?
    @State private var stickers = false
    /// Set when a suggestion was picked: "To" shows the name as a chip until it is removed.
    @State private var picked: String?
    /// The SIM button was used here: the number typed afterwards no longer changes the SIM.
    @State private var simPicked = false
    private enum Field { case to, message }
    @FocusState private var field: Field?

    var body: some View { WithPerceptionTracking { bodyContent } }

    private var canSend: Bool { !to.trimmingCharacters(in: .whitespaces).isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            VStack(spacing: 0) {
                toRow
                Divider()
                if picked == nil && !to.isEmpty {
                    List {
                        ForEach(suggestions, id: \.1) { name, number in
                            Button { pick(name: name, number: number) } label: { personRow(name: name, number: number) }
                                .accessibilityIdentifier("compose.suggestion.\(number)")
                        }
                        // A number not in Contacts goes as typed.
                        if suggestions.isEmpty {
                            Label(model.formatted(to), systemImage: "number").font(.v(.body)).foregroundStyle(.secondary)
                        }
                    }
                    .listStyle(.plain)
                } else if picked == nil && to.isEmpty {
                    List {
                        Section {
                            ForEach(Array(model.conversations.prefix(12)), id: \.thread) { c in
                                Button { pick(name: model.name(for: c.address), number: c.address) } label: {
                                    personRow(name: model.name(for: c.address), number: c.address)
                                }
                            }
                        } header: { Text("Recent").font(.v(.footnote).weight(.semibold)) }
                    }
                    .listStyle(.plain)
                } else {
                    Spacer(minLength: 0)
                }
                Divider()
                composer
            }
            // The number of an existing conversation starts on that conversation's SIM, any other on Link › SIM for texts.
            .onChangeCompat(of: to) { n in if !simPicked { sub = model.preferredSim(for: n) } }
            .navigationTitle("New message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { done(nil) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { send(text) }.disabled(!canSend)
                }
            }
            .sheet(isPresented: $stickers) {
                StickerPicker { e in stickers = false; text += e; field = .message }
                    .presentationDetentsCompat()
            }
            .onAppear {
                if to.isEmpty { to = initialTo; if !to.isEmpty, let n = model.name(for: to) { picked = n } }
                sub = model.preferredSim(for: to)
                if text.isEmpty { text = initialBody }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { field = to.isEmpty ? .to : .message }
            }
        }
    }

    private var toRow: some View {
        HStack(spacing: 8) {
            Text("To:").font(.v(.body)).foregroundStyle(.secondary)
            if let name = picked {
                HStack(spacing: 4) {
                    Text(name).font(.v(.body)).lineLimit(1)
                    Button { picked = nil; to = ""; field = .to } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.85))
                    }
                    .accessibilityLabel(Text("Remove"))
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .foregroundStyle(.white)
                .background(Color.accentColor, in: Capsule())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("compose.chip")
                .accessibilityValue(Text(verbatim: to))
                Spacer(minLength: 0)
            } else {
                // Name or number (suggestions search both); Return moves on to the message.
                TextField("Name or number", text: $to).keyboardType(.namePhonePad).textContentType(.telephoneNumber)
                    .autocorrectionDisabled().focused($field, equals: .to)
                    .accessibilityIdentifier("compose.to")
                    .submitLabel(.next).onSubmit { field = .message }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func personRow(name: String?, number: String) -> some View {
        HStack(spacing: 12) {
            Avatar(name: name ?? model.formatted(number), photo: model.photo(for: number), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name ?? model.formatted(number)).font(.v(.body)).foregroundStyle(.primary).lineLimit(1)
                if name != nil { Text(model.formatted(number)).font(.v(.caption)).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 2)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            SimPicker(sub: Binding(get: { sub }, set: { sub = $0; simPicked = true })).padding(.bottom, 3)
            Button { field = nil; stickers = true } label: {
                Image(systemName: "face.smiling").font(.system(size: 19, weight: .medium)).foregroundStyle(.secondary)
                    .frame(width: 34, height: 34).background(Color(.systemGray5), in: Circle())
            }
            .padding(.bottom, 1)
            .accessibilityLabel(Text("Stickers"))
            HStack(alignment: .bottom, spacing: 4) {
                TextField("Text Message • SMS", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($field, equals: .message)
                    .accessibilityIdentifier("compose.body")
                    .padding(.leading, 12).padding(.vertical, 7)
                Button { send(text) } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 28))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, canSend ? Color.green : Color(.systemGray3))
                }
                .disabled(!canSend)
                .padding(.trailing, 3).padding(.bottom, 3)
                .accessibilityLabel(Text("Send"))
                .accessibilityIdentifier("compose.send")
            }
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(.separator), lineWidth: 1))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.bar)
    }

    private func pick(name: String?, number: String) {
        to = number
        picked = name ?? model.formatted(number)
        field = .message
    }

    private func send(_ body: String) {
        let t = to.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        model.sendSms(to: t, body: body, sub: sub)
        // The conversation keeps the SIM this first text used, as one chosen in the conversation does.
        if simPicked { model.setPreferredSim(sub, for: t) }
        done(model.thread(for: t))
    }

    private var suggestions: [(String, String)] {
        let q = to.lowercased()
        var out: [(String, String)] = []
        for c in model.data.contacts where c.name.lowercased().contains(q) || c.phones.contains(where: { $0.n.contains(q) }) {
            for p in c.phones { out.append((c.name, p.n)) }
            if out.count > 6 { break }
        }
        return out
    }
}


/// The transcript's stack: plain (every bubble measured at once, so it never draws empty) unless the conversation is
/// very long.
private struct TranscriptStack<Content: View>: View {
    let lazy: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if lazy { LazyVStack(spacing: 0, content: content) } else { VStack(spacing: 0, content: content) }
    }
}


/// SimBridge: "stickers" for texts. An SMS carries only text, so a sticker is an emoji sent as a normal SMS and drawn
/// large on both iPhones and in Messages-style apps.
enum Stickers {
    static let all: [String] = [
        "😀", "😂", "🥹", "😍", "🥰", "😘", "😎", "🤩", "🥳", "😇", "🤗", "🤔",
        "😴", "😭", "😡", "🥺", "😱", "🤯", "😅", "🙃", "😉", "😋", "🤭", "🫡",
        "👍", "👎", "👏", "🙏", "💪", "🤝", "👋", "✌️", "🤞", "👌", "🫶", "🙌",
        "❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "💔", "💯", "🔥", "✨", "🎉",
        "🌹", "🌷", "🌸", "☕️", "🍰", "🎂", "🎁", "⭐️", "🌙", "☀️", "🇮🇷", "🕊️",
    ]

    /// One to three emoji and nothing else.
    static func isJumbo(_ body: String) -> Bool {
        let t = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 3 else { return false }
        return t.allSatisfy { ch in
            ch.unicodeScalars.contains { $0.properties.isEmojiPresentation } ||
                (ch.unicodeScalars.first?.properties.isEmoji == true && ch.unicodeScalars.count > 1)
        }
    }

    static func jumboSize(_ body: String) -> CGFloat {
        switch body.trimmingCharacters(in: .whitespacesAndNewlines).count { case 1: 56; case 2: 46; default: 38 }
    }
}

private struct StickerPicker: View {
    let send: (String) -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Stickers.all, id: \.self) { e in
                        Button { send(e) } label: {
                            Text(e).font(.system(size: 40)).frame(maxWidth: .infinity, minHeight: 54)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                JustifiedText("Tap one to add it to your message. It goes as part of a normal text message.")
                    .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .navigationTitle("Stickers")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private extension View {
    @ViewBuilder func presentationDetentsCompat() -> some View {
        presentationDetents([.medium, .large])
    }
}


/// SimBridge: starred texts (message ids), kept on this iPhone only.
@MainActor
final class Starred: ObservableObject {
    static let shared = Starred()
    private static let key = "register.starred"
    @Published private(set) var ids: Set<Int64>

    private init() {
        ids = Set((UserDefaults.standard.array(forKey: Self.key) as? [NSNumber] ?? []).map(\.int64Value))
    }

    func toggle(_ id: Int64) {
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        UserDefaults.standard.set(ids.map { NSNumber(value: $0) }, forKey: Self.key)
    }
}

/// The starred texts, newest first; a tap opens the conversation.
struct StarredView: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var starred = Starred.shared
    let open: (Int64) -> Void

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let items = model.data.sms.filter { starred.ids.contains($0.id) }.sorted { $0.date > $1.date }
        List {
            ForEach(items, id: \.id) { m in
                Button { dismiss(); open(m.thread) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(model.displayName(m.addr)).font(.v(.subheadline).weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text(transcriptTime(m.date)).font(.v(.caption)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Text(m.body).font(.v(.body)).foregroundStyle(.primary).lineLimit(4)
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .swipeActions { Button(role: .destructive) { starred.toggle(m.id) } label: { Label("Unstar", systemImage: "star.slash") } }
            }
        }
        .listStyle(.plain)
        .overlay {
            if items.isEmpty {
                EmptyStateView("No starred messages", systemImage: "star",
                               description: Text("Touch and hold a message, then tap Star."))
            }
        }
        .navigationTitle("Starred")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Which messages of a conversation are drawn: the newest [page], and [page] more per "Show earlier messages".
enum ThreadWindow {
    static let page = 150
    /// The range of rows (oldest first) to draw out of [count], given how many are [shown].
    static func visible(_ count: Int, shown: Int) -> Range<Int> { max(0, count - max(shown, page))..<count }
}

/// The conversation's text field and Send button, with the typed text as its own state: typed into the conversation
/// view itself, every keystroke rebuilt and measured up to 150 bubbles, and the transcript jittered while typing (#78).
/// The draft is kept per address while the field is away (another screen, selecting) and restored when it comes back.
struct ThreadComposer: View {
    @Environment(\.appModel) private var model
    let address: String
    var focused: FocusState<Bool>.Binding
    @Binding var sub: Int?
    @State private var text = ""
    @State private var stickers = false

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.linkState.isConnected && !address.isEmpty
    }

    var body: some View { WithPerceptionTracking { bodyContent } }

    private var bodyContent: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button { focused.wrappedValue = false; stickers = true } label: { Label("Stickers", systemImage: "face.smiling") }
                if model.sims.count > 1 {
                    Picker("SIM", selection: $sub) {
                        ForEach(model.sims) { sim in
                            Label(sim.name.uppercased(), systemImage: "simcard").tag(Optional(sim.sub))
                        }
                    }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 19, weight: .medium)).foregroundStyle(Color.primary)
                    .frame(width: 38, height: 38).contentShape(Circle())
            }
            .glass(in: Circle())   // not on the label, which iOS lifts off for the menu (see RoundMenu)
            .accessibilityLabel(Text("Add"))
            .sheet(isPresented: $stickers) {
                // A sticker goes into the text being written and is sent with it (not as a text of its own).
                StickerPicker { e in stickers = false; text += e }
                    .presentationDetentsCompat()
            }
            HStack(alignment: .bottom, spacing: 4) {
                TextField("Text Message • SMS", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused(focused)
                    .accessibilityIdentifier("thread.composer")
                    .padding(.leading, 15).padding(.vertical, 8)
                Button {
                    model.sendSms(to: address, body: text, sub: sub)
                    text = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 28))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, canSend ? Color.green : Color(.systemGray3))
                }
                .disabled(!canSend)
                .opacity(text.isEmpty ? 0 : 1)
                .padding(.trailing, 5).padding(.bottom, 5)
                .accessibilityLabel(Text("Send"))
                .accessibilityIdentifier("thread.send")
            }
            .glass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), fallback: Color(.systemGray6))
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .modifier(BarBehind())
        .onAppear { text = model.draft(for: address) }
        .onDisappear { model.setDraft(text, for: address) }
    }
}

/// Before iOS 26 the composer sits on a bar; since then it floats over the transcript.
private struct BarBehind: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content } else { content.background(.bar) }
    }
}
