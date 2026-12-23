import Perception
import SwiftUI
import TetherCore

struct ContactsView: View {
    @Environment(\.appModel) private var model
    @State private var search = ""
    @State private var adding = false
    @State private var importing = false
    @State private var searching = false
    #if DEBUG
    @State private var demoCard = false
    #endif

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            ScrollViewReader { scroller in
            List {
                // Favourites first, as in the Phone app (the Android phone's starred contacts).
                if search.isEmpty && !model.favourites.isEmpty {
                    Section("Favourites") {
                        ForEach(model.favourites) { c in FavouriteRow(contact: c) }
                    }
                }
                // A section per first letter, as in Contacts.
                ForEach(letters, id: \.letter) { group in
                    Section {
                        ForEach(group.contacts) { c in
                            NavigationLink { ContactDetailView(contact: c) } label: {
                                HStack(spacing: 15) {
                                    Avatar(name: c.name, photo: c.photo, size: 41)
                                    Text(c.name).fontWeight(.semibold)
                                }
                                .padding(.vertical, 6)
                            }
                                .ownChevron()
                                .alignmentGuide(.listRowSeparatorLeading) { _ in 56 }
                                .accessibilityIdentifier("contact.\(c.id)")
                        }
                    } header: {
                        Text(verbatim: group.letter)
                    }
                    .id(group.letter)
                }
            }
            .listStyle(.plain)
            .accessibilityIdentifier("contacts.list")
            .overlay(alignment: .trailing) {
                if search.isEmpty && letters.count > 5 { LetterIndex(letters: letters.map(\.letter)) { scroller.scrollTo($0, anchor: .top) } }
            }
            .overlay {
                if model.data.contacts.isEmpty { EmptyStateView("No contacts", systemImage: "person.crop.circle") }
            }
            .searchOnDemand($search, shown: $searching, prompt: "Search contacts")
            .scrollDismissesKeyboard(.immediately)
            .refreshable { model.requestSync() }
            .navigationTitle("Contacts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { searching = true } label: { Image(systemName: "magnifyingglass").accessibilityLabel(Text("Search")) }
                        .tint(.primary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { hideKeyboard(); adding = true } label: { Label("New contact", systemImage: "person.badge.plus") }
                        Button { hideKeyboard(); importing = true } label: { Label("Import from iPhone", systemImage: "square.and.arrow.down") }
                    } label: { Image(systemName: "plus").accessibilityLabel(Text("Add")) }
                    .tint(.primary)
                    .disabled(!model.linkState.isConnected)
                    .accessibilityIdentifier("contacts.add")
                }
            }
            .sheet(isPresented: $adding) { AddContactView().environment(\.appModel, AppModel.shared).environment(\.router, Router.shared) }
            .sheet(isPresented: $importing) { ContactImportView().environment(\.appModel, AppModel.shared).environment(\.router, Router.shared) }
            #if DEBUG
            .onAppear {   // screenshots
                if ProcessInfo.processInfo.arguments.contains("-TetherDemoImport") { importing = true }
                if ProcessInfo.processInfo.arguments.contains("-TetherDemoContact") { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { demoCard = true } }
            }
            .navigationDestination(isPresented: $demoCard) { if let c = model.data.contacts.dropFirst().first { ContactDetailView(contact: c) } }
            #endif
            }
        }
    }

    /// The contacts by first letter: letters in the language's order, anything else under "#" at the end.
    private struct LetterGroup { let letter: String; let contacts: [Contact] }
    private var letters: [LetterGroup] {
        let groups = Dictionary(grouping: filtered) { c -> String in
            guard let ch = c.name.trimmingCharacters(in: .whitespaces).first, ch.isLetter else { return "#" }
            return String(ch).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Fa.locale).uppercased()
        }
        return groups.keys.sorted { a, b in
            if a == "#" || b == "#" { return b == "#" && a != "#" }
            return a.compare(b, locale: Fa.locale) == .orderedAscending
        }.map { LetterGroup(letter: $0, contacts: groups[$0] ?? []) }
    }

    private var filtered: [Contact] {
        guard !search.isEmpty else { return model.data.contacts }
        return model.data.contacts.filter { c in
            SearchText.matches(search, names: [c.name] + c.emails, numbers: c.phones.map(\.n))
        }
    }
}

/// The letters down the side of the list: tap or slide to jump.
private struct LetterIndex: View {
    let letters: [String]
    let jump: (String) -> Void
    @State private var current: String?
    private let row: CGFloat = 14

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { l in
                Text(verbatim: l).font(.system(size: 11, weight: .semibold)).frame(width: 18, height: row)
            }
        }
        .foregroundStyle(Color.accentColor)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let l = letters[min(max(Int(v.location.y / row), 0), letters.count - 1)]
                guard l != current else { return }
                current = l
                UISelectionFeedbackGenerator().selectionChanged()
                jump(l)
            }
            .onEnded { _ in current = nil })
        .accessibilityHidden(true)
    }
}

/// A favourite: tap to call (its first number, on the SIM Link › SIM for calls picks), ⓘ for the contact.
struct FavouriteRow: View {
    @State private var showing = false
    @Environment(\.appModel) private var model
    let contact: Contact

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        HStack(spacing: 12) {
            HStack(spacing: 15) {
                Avatar(name: contact.name, photo: contact.photo, size: 41)
                VStack(alignment: .leading, spacing: 1) {
                    Text(contact.name).fontWeight(.semibold)
                    if let p = contact.phones.first {
                        Text(LocalizedStringKey(p.type.capitalized)).font(.v(.caption)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if let p = contact.phones.first { model.call(p.n, rememberedFor: p.n) }
            }
            Button { showing = true } label: { Image(systemName: "info.circle").font(.system(size: 21)).foregroundStyle(Color.accentColor) }
                .buttonStyle(.borderless).fixedSize()
                .accessibilityIdentifier("favourite.info.\(contact.id)")
        }
        .padding(.vertical, 6)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 56 }
        .navigationDestination(isPresented: $showing) { ContactDetailView(contact: contact) }
        .swipeActions {
            Button { model.setStarred(contact.id, false) } label: { Label("Remove", systemImage: "star.slash") }.tint(.orange)
        }
    }
}

struct ContactDetailView: View {
    @Environment(\.appModel) private var model
    /// The contact as it was when the row was tapped; the live copy follows edits and re-syncs.
    let original: Contact
    @State private var editing = false
    @State private var confirmBlock = false

    /// Closes the sheet the card is shown in, before a call or a conversation opens.
    private let leave: () -> Void

    init(contact: Contact, leave: @escaping () -> Void = {}) { original = contact; self.leave = leave }
    private var contact: Contact { model.data.contacts.first { $0.id == original.id } ?? original }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        List {
            Section {
                CardHeader(name: contact.name, photo: contact.photo) {
                    if let p = contact.phones.first {
                        CardAction(title: "Message", icon: "message.fill") { openThread(p.n) }
                        CardAction(title: "Call", icon: "phone.fill") { leave(); model.call(p.n, rememberedFor: p.n) }
                    }
                    if let e = contact.emails.first, let url = URL(string: "mailto:\(e)") {
                        CardAction(title: "Email", icon: "envelope.fill") { UIApplication.shared.open(url) }
                    }
                }
            }
            Section {
                ForEach(contact.phones, id: \.self) { p in
                    HStack {
                        VStack(alignment: .leading) {
                            Group {
                                if let label = p.label, !label.trimmingCharacters(in: .whitespaces).isEmpty { Text(verbatim: label) }
                                else { Text(LocalizedStringKey(p.type.capitalized)).textCase(.lowercase) }
                            }
                            .font(.v(.subheadline))
                            Text(model.formatted(p.n)).environment(\.layoutDirection, .leftToRight)
                        }
                        Spacer()
                        Button { leave(); model.call(p.n, rememberedFor: p.n) } label: { Image(systemName: "phone.fill").font(.system(size: 13.5)).accessibilityLabel(Text("Call")) }
                            .buttonStyle(.borderless)
                    }
                }
                ForEach(contact.emails, id: \.self) { e in
                    VStack(alignment: .leading) {
                        Text("Email").textCase(.lowercase).font(.v(.subheadline))
                        Text(e)
                    }
                }
            }
            .listRowBackground(Color.cardBox)
            Section {
                Button(contact.starred ? "Remove from Favourites" : "Add to Favourites") { model.setStarred(contact.id, !contact.starred) }
                    .disabled(!model.linkState.isConnected)
                    .accessibilityIdentifier("contact.star")
            }
            .listRowBackground(Color.cardBox)
            if !contact.phones.isEmpty {
                Section {
                    // Like Contacts: one row for the whole contact (all of its numbers).
                    let blocked = contact.phones.contains { model.isBlocked($0.n) }
                    Button(role: blocked ? nil : .destructive) {
                        if blocked { for p in contact.phones where model.isBlocked(p.n) { model.setBlocked(p.n, false) } }
                        else { confirmBlock = true }
                    } label: {
                        Text(blocked ? "Unblock this Caller" : "Block this Caller").foregroundStyle(blocked ? Color.white : .red)
                    }
                    .disabled(!model.linkState.isConnected)
                    .accessibilityIdentifier("contact.block")
                }
                .listRowBackground(Color.cardBox)
            }
        }
        .cardLook()
        .accessibilityIdentifier("contact.detail")
        .confirmationDialog(contact.name, isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block Contact", role: .destructive) { for p in contact.phones { model.setBlocked(p.n, true) } }
        } message: {
            Text("You will not receive phone calls or messages from people on the block list.")
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                // White by its own style: a tint here loses to the tab bar's blue on a pushed card.
                Button { editing = true } label: { Text("Edit").fontWeight(.medium).foregroundStyle(.white) }.disabled(!model.linkState.isConnected)
                    .accessibilityIdentifier("contact.edit")
            }
        }
        .sheet(isPresented: $editing) {
            EditContactView(contact: contact).environment(\.appModel, AppModel.shared).environment(\.router, Router.shared)
        }
    }

    private func openThread(_ number: String) {
        leave()
        Router.shared.write(to: number)
    }
}

struct AddContactView: View {
    init(phone: String = "") { _phone = State(initialValue: phone) }

    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phone: String
    @State private var type = "mobile"
    @State private var email = ""

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $name) }
                Section {
                    TextField("Phone", text: $phone).keyboardType(.phonePad)
                    Picker("Type", selection: $type) {
                        Text("Mobile").tag("mobile"); Text("Home").tag("home"); Text("Work").tag("work"); Text("Other").tag("other")
                    }
                    TextField("Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                }
                Section { Text("The contact is saved on your Android phone.").font(.v(.footnote)).foregroundStyle(.secondary) }
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneButton()
            .navigationTitle("New contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.addContact(name: name, phones: phone.isEmpty ? [] : [Phone(n: phone, type: type)],
                                         emails: email.isEmpty ? [] : [email])
                        dismiss()
                    }
                    .disabled(name.isEmpty || (phone.isEmpty && email.isEmpty))
                }
            }
        }
    }
}

/// Edit an existing contact, laid out like the iOS Contacts editor: name, then phone and e-mail rows that
/// can be added, retyped and removed. Saving rewrites the contact on the Android phone.
struct EditContactView: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    let contact: Contact

    /// `label`: the number's custom kind from the Android phone ("Satellite"); kept unless another kind is picked.
    struct PhoneRow: Identifiable { let id = UUID(); var number: String; var type: String; var label: String? = nil }
    private struct EmailRow: Identifiable { let id = UUID(); var address: String }
    @State private var name = ""
    @State private var phones: [PhoneRow] = []
    @State private var emails: [EmailRow] = []
    private let types = ["mobile", "home", "work", "main", "other"]

    /// Picker tag for "keep the custom kind" (never sent: it goes out as type "other" with the label).
    static let custom = "custom"

    /// What the Android phone stores: a kept custom kind is sent with its label; picking a standard kind for a
    /// custom one sends an empty label (clears it); otherwise no label (protocol §5 contact.update).
    static func phone(from row: PhoneRow) -> Phone {
        let n = row.number.trimmingCharacters(in: .whitespaces)
        if row.type == custom, let label = row.label { return Phone(n: n, type: "other", label: label) }
        return Phone(n: n, type: row.type, label: row.label != nil ? "" : nil)
    }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Spacer(); Avatar(name: name.isEmpty ? contact.name : name, photo: contact.photo, size: 80); Spacer() }
                        .listRowBackground(Color.clear)
                    TextField("Name", text: $name)
                }
                Section {
                    ForEach($phones) { $p in
                        HStack {
                            Picker("", selection: $p.type) {
                                if let label = p.label { Text(verbatim: label).tag(Self.custom) }
                                ForEach(types, id: \.self) { Text(LocalizedStringKey($0.capitalized)).tag($0) }
                            }
                            .labelsHidden().fixedSize()
                            TextField("Phone", text: $p.number).keyboardType(.phonePad)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .onDelete { phones.remove(atOffsets: $0) }
                    Button { phones.append(PhoneRow(number: "", type: "mobile")) } label: {
                        Label("Add phone", systemImage: "plus.circle.fill")
                    }
                }
                Section {
                    ForEach($emails) { $e in
                        TextField("Email", text: $e.address).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    }
                    .onDelete { emails.remove(atOffsets: $0) }
                    Button { emails.append(EmailRow(address: "")) } label: {
                        Label("Add email", systemImage: "plus.circle.fill")
                    }
                }
                Section { Text("Changes are saved on your Android phone.").font(.v(.footnote)).foregroundStyle(.secondary) }
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneButton()
            .navigationTitle("Edit contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let ps = phones.map { Self.phone(from: $0) }.filter { !$0.n.isEmpty }
                        let es = emails.map { $0.address.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        model.updateContact(id: contact.id, name: name.trimmingCharacters(in: .whitespaces), phones: ps, emails: es)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || !model.linkState.isConnected)
                }
            }
            .onAppear {
                name = contact.name
                phones = contact.phones.map { p in
                    let label = p.label.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                    return PhoneRow(number: p.n, type: label != nil ? Self.custom : (types.contains(p.type) ? p.type : "other"), label: label)
                }
                emails = contact.emails.map { EmailRow(address: $0) }
            }
        }
    }
}
