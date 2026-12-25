import Foundation
import Perception
import TetherCore

// SimBridge: the folders of Messages, as the iPhone has them: Messages, Spam and Recently Deleted.

/// What is chosen in the filter menu of Messages.
enum MessageFolder: Hashable { case inbox, spam, deleted }

/// Manage Filtering: the switch, and the senders put into Spam or taken out of it by hand (key → address).
struct SpamChoices: Codable, Equatable {
    var on = true
    var moved: [String: String] = [:]
    var kept: [String: String] = [:]

    private static let key = "register.spam"
    static func load() -> SpamChoices {
        guard let d = UserDefaults.standard.data(forKey: key), let c = try? JSONDecoder().decode(SpamChoices.self, from: d) else { return SpamChoices() }
        return c
    }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    /// Senders with a number go by its last digits, those with a name by the name.
    static func key(_ address: String) -> String {
        let k = PhoneNumber.matchKey(address)
        return address.contains(where: \.isLetter) || k.isEmpty ? address.lowercased() : k
    }
}

enum SpamRule {
    /// Whether a conversation belongs in Spam. By hand it goes where it was put. By itself only when nobody we know
    /// wrote it, nothing was ever written back, its newest five texts are all ads, and no other text in it is unread.
    static func isSpam(_ texts: [Sms], choices: SpamChoices, known: Bool, seen: Int64, isAd: (Sms) -> Bool) -> Bool {
        guard let address = texts.last?.addr else { return false }
        let key = SpamChoices.key(address)
        if known || choices.kept[key] != nil { return false }
        if choices.moved[key] != nil { return true }
        guard choices.on else { return false }
        let incoming = texts.filter(\.incoming)
        let newest = incoming.sorted { ($0.date, $0.id) > ($1.date, $1.id) }.prefix(5)
        guard !newest.isEmpty, newest.allSatisfy(isAd) else { return false }
        // An answer like "11" or "off" only stops the ads: that is not a conversation.
        guard !texts.contains(where: { !$0.incoming && $0.body.trimmingCharacters(in: .whitespacesAndNewlines).count > 4 }) else { return false }
        return !incoming.contains { !$0.read && $0.id > seen && !isAd($0) }
    }

    /// Texts in Spam come without a notification, except a one-time code.
    static func isTold(_ m: Sms, spam: Bool, isAd: Bool) -> Bool { !spam || (!isAd && OTPExtractor.extract(m.body) != nil) }
}

/// A text deleted on this iPhone, kept for 30 days.
struct DeletedSms: Codable, Equatable {
    var sms: Sms
    /// When it was deleted (ms).
    var at: Int64

    static let days = 30
    /// The texts still within their 30 days, at most the newest 5000.
    static func current(_ all: [DeletedSms], now: Date = Date()) -> [DeletedSms] {
        let oldest = Int64(now.timeIntervalSince1970 * 1000) - Int64(days) * 86_400_000
        return Array(all.filter { $0.at > oldest }.suffix(5000))
    }
    /// The same text as `m`, whatever id Android gives it now.
    func isSame(_ m: Sms) -> Bool { sms.date == m.date && sms.body == m.body && SpamChoices.key(sms.addr) == SpamChoices.key(m.addr) }
}

/// One line of Recently Deleted: somebody's deleted texts.
struct DeletedConversation: Identifiable, Equatable {
    var id: String
    var address: String
    var texts: [Sms]
    var at: Int64

    func daysLeft(now: Date = Date()) -> Int {
        let gone = Int((now.timeIntervalSince1970 - Double(at) / 1000) / 86_400)
        return max(1, DeletedSms.days - max(0, gone))
    }

    static func group(_ all: [DeletedSms], now: Date = Date()) -> [DeletedConversation] {
        Dictionary(grouping: DeletedSms.current(all, now: now)) { SpamChoices.key($0.sms.addr) }.map { key, l in
            DeletedConversation(id: key, address: l.last!.sms.addr, texts: l.map(\.sms).sorted { $0.date < $1.date }, at: l.map(\.at).max()!)
        }.sorted { ($0.at, $0.id) > ($1.at, $1.id) }
    }
}

extension AppModel {
    // MARK: Spam

    var spamConversations: [Conversation] { conversations.filter(\.spam) }

    func moveToSpam(_ address: String) {
        let k = SpamChoices.key(address)
        spam.kept[k] = nil; spam.moved[k] = address
        for c in conversations where SpamChoices.key(c.address) == k { Notifications.shared.clearSms(thread: c.thread) }
        Notifications.shared.updateBadge(unreadTotal + missedCount)
    }

    func notSpam(_ address: String) {
        let k = SpamChoices.key(address)
        spam.moved[k] = nil; spam.kept[k] = address
        Notifications.shared.updateBadge(unreadTotal + missedCount)
    }

    // MARK: Recently Deleted

    var deletedConversations: [DeletedConversation] { DeletedConversation.group(data.deleted ?? []) }

    /// Puts them back on the Android phone, which gives them new ids; its answer brings them here again (merge).
    func recover(_ ids: Set<String>) {
        let texts = deletedConversations.filter { ids.contains($0.id) }.flatMap(\.texts)
        guard !texts.isEmpty else { return }
        guard linkState.isConnected else { lastError = String(localized: "The Android phone is not connected."); return }
        var left = texts[...]
        while !left.isEmpty {   // a message on the link holds only so much
            let part = Self.restorePage(left)
            left = left.dropFirst(part.count)
            send(MsgType.smsRestore, SmsRestore(part), expectReply: true)
        }
        waitForRestore()
    }

    /// The next texts that fit in one message: 40, or fewer when they are long.
    nonisolated static func restorePage(_ texts: ArraySlice<Sms>) -> [Sms] {
        var size = 0
        var out: [Sms] = []
        for m in texts.prefix(40) {
            size += m.body.utf8.count + 120
            if !out.isEmpty && size > 12_000 { break }
            out.append(m)
        }
        return out
    }
}
