import Perception
import SwiftUI
import TetherCore

/// The round button on the right of Messages: Messages, Spam, Recently Deleted; Filter By; Manage Filtering.
struct MessagesFilterMenu: View {
    @Binding var folder: MessageFolder
    @Binding var unreadOnly: Bool
    @Binding var draftsOnly: Bool
    let starred: () -> Void
    let manage: () -> Void

    /// Newer symbols where iOS has them.
    private static var draftIcon: String {
        if #available(iOS 17, *) { return "ellipsis.message" }
        return "ellipsis.bubble"
    }

    var body: some View {
        Menu {
            Picker("Folder", selection: $folder) {
                Label("Messages", systemImage: "bubble.left.and.bubble.right").tag(MessageFolder.inbox)
                Label("Spam", systemImage: "xmark.bin").tag(MessageFolder.spam).accessibilityIdentifier("messages.folder.spam")
                Label("Recently Deleted", systemImage: "trash").tag(MessageFolder.deleted).accessibilityIdentifier("messages.folder.deleted")
            }
            .pickerStyle(.inline).labelsHidden()
            if folder != .deleted {
                Section("Filter By") {
                    Toggle(isOn: Binding(get: { unreadOnly }, set: { unreadOnly = $0; if $0 { draftsOnly = false } })) {
                        Label("Unread", systemImage: "message.badge")
                    }
                    .accessibilityIdentifier("messages.filter.unread")
                    Toggle(isOn: Binding(get: { draftsOnly }, set: { draftsOnly = $0; if $0 { unreadOnly = false } })) {
                        Label("Drafts", systemImage: Self.draftIcon)
                    }
                    .accessibilityIdentifier("messages.filter.drafts")
                    Button(action: starred) { Label("Starred", systemImage: "star") }
                }
            }
            Section {
                Button("Manage Filtering", action: manage).accessibilityIdentifier("messages.manage")
            }
        } label: { Image(systemName: "line.3.horizontal.decrease").accessibilityLabel(Text("Filter")) }
        .tint(.primary)
        .accessibilityIdentifier("messages.filter")
    }
}

/// Texts deleted on this iPhone in the last 30 days, by person: pick some, then Recover or Delete.
struct RecentlyDeletedList: View {
    @Environment(\.appModel) private var model
    @State private var picked: Set<String> = []
    @State private var confirming = false

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let all = model.deletedConversations
        let chosen = picked.isEmpty ? all : all.filter { picked.contains($0.id) }
        let count = chosen.reduce(0) { $0 + $1.texts.count }
        List {
            if !all.isEmpty {
                Text("Deleted messages stay here for 30 days, only on this iPhone. Recover puts them back on both phones.")
                    .font(.v(.footnote)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .listRowSeparator(.hidden)
            }
            ForEach(all) { c in
                Button { picked.formSymmetricDifference([c.id]) } label: { row(c, on: picked.contains(c.id)) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("deleted.\(c.id)")
                    .accessibilityAddTraits(picked.contains(c.id) ? .isSelected : [])
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("deleted.list")
        .overlay {
            if all.isEmpty { EmptyStateView("No Recently Deleted Messages", systemImage: "trash", description: Text("Messages you delete stay here for 30 days.")) }
        }
        .safeAreaInset(edge: .bottom) {
            if !all.isEmpty {
                HStack {
                    Button(role: .destructive) { confirming = true } label: { Text(picked.isEmpty ? "Delete All" : "Delete").padding(.horizontal, 6) }
                        .tint(.red)
                        .accessibilityIdentifier("deleted.delete")
                    Spacer()
                    Button { model.recover(Set(chosen.map(\.id))); picked = [] } label: { Text(picked.isEmpty ? "Recover All" : "Recover").padding(.horizontal, 6) }
                        .disabled(!model.linkState.isConnected)
                        .accessibilityIdentifier("deleted.recover")
                }
                .fontWeight(.medium)
                .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
                .padding(.horizontal, 20).padding(.vertical, 8)
            }
        }
        .confirmationDialog("Delete for good?", isPresented: $confirming, titleVisibility: .visible) {
            Button(count == 1 ? LocalizedStringKey("Delete 1 Message") : LocalizedStringKey("Delete \(count) Messages"), role: .destructive) {
                model.deleteForGood(Set(chosen.map(\.id))); picked = []
            }
            .accessibilityIdentifier("deleted.deleteConfirm")
        } message: { Text("They cannot be recovered after that.") }
    }

    private func row(_ c: DeletedConversation, on: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22, weight: .light))
                .foregroundStyle(on ? Color.accentColor : Color.secondary)
            Avatar(name: model.displayName(c.address), photo: model.photo(for: c.address), size: 45)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.displayName(c.address)).font(.v(.body).weight(.semibold)).lineLimit(1)
                Text(c.texts.count == 1 ? LocalizedStringKey("1 Message") : LocalizedStringKey("\(c.texts.count) Messages"))
                    .font(.v(.subheadline)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            let days = c.daysLeft()
            Text(days == 1 ? LocalizedStringKey("1 day") : LocalizedStringKey("\(days) days")).font(.v(.subheadline)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .alignmentGuide(.listRowSeparatorLeading) { _ in 91 }   // where the names begin
    }
}

/// Messages › Manage Filtering.
struct ManageFilteringView: View {
    @Environment(\.appModel) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Filter Spam", isOn: Binding(get: { model.spam.on }, set: { model.spam.on = $0 }))
                        .accessibilityIdentifier("filtering.on")
                } footer: {
                    Text("Advertising from senders who are not in your contacts goes to Spam, without a notification. Codes, bank texts, orders and people you know stay in Messages. Nothing is deleted.")
                }
                list("Always in Spam", model.spam.moved) { model.spam.moved[$0] = nil }
                list("Never in Spam", model.spam.kept) { model.spam.kept[$0] = nil }
            }
            .navigationTitle("Manage Filtering").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("filtering.done")
                }
            }
        }
    }

    @ViewBuilder private func list(_ title: LocalizedStringKey, _ senders: [String: String], remove: @escaping (String) -> Void) -> some View {
        if !senders.isEmpty {
            Section {
                ForEach(senders.sorted { $0.value < $1.value }, id: \.key) { key, address in
                    HStack {
                        Text(model.displayName(address))
                        Spacer()
                        Button("Remove") { remove(key) }.font(.v(.subheadline)).buttonStyle(.borderless)
                    }
                }
            } header: { Text(title) }
        }
    }
}
