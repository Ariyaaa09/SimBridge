import Perception
import SwiftUI
import TetherCore

/// The favourites on top of Calls, as in Phone: a tall card for each with their poster or their letters, the name under
/// it. A tap calls; holding a card offers the rest. One or two stand in the middle, more scroll sideways.
struct FavouriteCards: View {
    @Environment(\.appModel) private var model
    /// Opens somebody's card (the number).
    let open: (String) -> Void
    let edit: () -> Void

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let people = model.favourites.filter { !$0.phones.isEmpty }
        ViewThatFits(in: .horizontal) {
            row(people).frame(maxWidth: .infinity)
            ScrollView(.horizontal, showsIndicators: false) { row(people) }
        }
    }

    private func row(_ people: [Contact]) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(people) { c in FavouriteCard(contact: c, open: open, edit: edit) }
        }
        .padding(.horizontal, 20)
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct FavouriteCard: View {
    @Environment(\.appModel) private var model
    let contact: Contact
    let open: (String) -> Void
    let edit: () -> Void

    static let width: CGFloat = 113, height: CGFloat = 170

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        // A tap calls, holding the card opens its menu. Not a context menu: in a list all the cards of the row shared one,
        // and holding the second card gave the first one's (until 2.6.0).
        Menu {
            ForEach(contact.phones, id: \.self) { p in
                Button { call(p.n) } label: {
                    if contact.phones.count == 1 { Label("Call", systemImage: "phone") } else { Label(model.formatted(p.n), systemImage: "phone") }
                }
            }
            Button { Router.shared.write(to: contact.phones[0].n) } label: { Label("Message", systemImage: "message") }
            Button { open(contact.phones[0].n) } label: { Label("Contact Info", systemImage: "person.crop.circle") }
            Divider()
            Button(action: edit) { Label("Edit Favourites", systemImage: "pencil") }
            Button(role: .destructive) { model.setStarred(contact.id, false) } label: { Label("Remove from Favourites", systemImage: "star.slash") }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    if let look = model.pictures[contact.id]?.look {
                        LinearGradient(colors: [look.color(look.top), look.color(look.bottom)], startPoint: .top, endPoint: .bottom)
                    } else { Color(.systemGray5) }
                    if let id = model.pictures[contact.id]?.id, let poster = model.photos.poster(id) {
                        Image(uiImage: poster).resizable().scaledToFill().frame(width: Self.width, height: Self.height)
                    } else {
                        Avatar(name: contact.name, photo: model.photo(of: contact), size: 68)
                    }
                }
                .frame(width: Self.width, height: Self.height)
                .clipShape(shape)
                HStack(spacing: 5) {
                    Image(systemName: "phone.fill").font(.system(size: 12))
                    Text(contact.name).lineLimit(1)
                }
                .font(.v(.callout)).foregroundStyle(.secondary)
                .frame(maxWidth: Self.width + 8)
            }
        } primaryAction: { call(contact.phones[0].n) }
        .menuStyle(.button).buttonStyle(CardPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Call \(contact.name)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("favourite.card.\(contact.id)")
    }

    private func call(_ n: String) { model.call(n, rememberedFor: n) }
}

/// A card gives a little under the finger.
private struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Edit › Edit Favourites: their order, removing one, adding one.
struct EditFavouritesView: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            List {
                ForEach(model.favourites) { c in
                    HStack(spacing: 12) {
                        Avatar(name: c.name, photo: model.photo(of: c), size: 36)
                        Text(c.name)
                    }
                    .accessibilityIdentifier("favourites.row.\(c.id)")
                }
                .onMove { from, to in
                    var ids = model.favourites.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    model.favouriteOrder = ids
                }
                .onDelete { at in
                    let ids = at.map { model.favourites[$0].id }
                    for id in ids { model.setStarred(id, false) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .overlay {
                if model.favourites.isEmpty { EmptyStateView("No Favourites", systemImage: "star", description: Text("Tap + to add someone.")) }
            }
            .navigationTitle("Favourites").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { adding = true } label: { Image(systemName: "plus").accessibilityLabel(Text("Add")) }
                        .disabled(!model.linkState.isConnected)
                        .accessibilityIdentifier("favourites.add")
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("favourites.done") }
            }
            .sheet(isPresented: $adding) { PickFavouriteView().environment(\.appModel, AppModel.shared) }
        }
    }
}

private struct PickFavouriteView: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let q = SearchText.Query(search)
        let people = model.data.contacts.filter { !$0.starred && !$0.phones.isEmpty && q.matches(names: [$0.name], numbers: $0.phones.map(\.n)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        NavigationStack {
            List(people) { c in
                Button { model.setStarred(c.id, true); dismiss() } label: {
                    HStack(spacing: 12) {
                        Avatar(name: c.name, photo: model.photo(of: c), size: 36)
                        Text(c.name).foregroundStyle(Color.primary)
                    }
                }
                .accessibilityIdentifier("favourites.pick.\(c.id)")
            }
            .searchable(text: $search, prompt: Text("Search contacts"))
            .navigationTitle("Add to Favourites").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
