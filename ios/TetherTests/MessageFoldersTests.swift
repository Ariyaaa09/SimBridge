import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// Spam and Recently Deleted.
@MainActor
final class MessageFoldersTests: XCTestCase {
    private let m = AppModel.shared
    private var sent: SentRecorder!
    private let shop = "+983000123456"
    private let ad = "حراج پایان فصل، ۵۰٪ تخفیف\nلغو11"

    override func setUp() async throws { m.resetForTests(); sent = SentRecorder(m) }
    override func tearDown() async throws { m.resetForTests() }

    private func give(_ l: [Sms]) { feed(m, wire(MsgType.smsBatch, SmsBatchW(items: l, more: false))) }
    private func spam() -> [Int64] { m.spamConversations.map(\.thread) }

    // MARK: Spam

    func testAdsGoToSpamAndAreNotCounted() {
        give([sms(1, thread: 1, body: "سلام"), sms(2, thread: 2, addr: shop, body: ad)])
        XCTAssertEqual(spam(), [2])
        XCTAssertEqual(m.conversations.count, 2, "nothing is gone")
        XCTAssertEqual(m.unreadTotal, 1, "the badge leaves Spam out")
        m.spam.on = false
        XCTAssertEqual(spam(), [])
        XCTAssertEqual(m.unreadTotal, 2)
    }

    func testAUsefulTextFromTheSameSenderKeepsTheConversationInMessages() {
        give([sms(1, thread: 2, addr: shop, body: ad), sms(2, thread: 2, addr: shop, body: "کد ورود شما: 482913"), sms(3, thread: 2, addr: shop, body: ad)])
        XCTAssertEqual(spam(), [])
    }

    func testPeopleWeKnowOrWroteToNeverGoThere() {
        give([sms(1, thread: 2, addr: shop, body: ad), sms(2, thread: 3, addr: "20001234", body: ad), sms(3, thread: 3, addr: "20001234", incoming: false, body: "لطفا بفرستید")])
        XCTAssertEqual(spam(), [2], "somebody we answered is no advertiser")
        feed(m, wire(MsgType.contactsBatch, ContactsBatch(items: [Contact(id: 1, name: "Shop", phones: [Phone(n: shop)])], more: false, version: "1", full: true)))
        XCTAssertEqual(spam(), [], "in the contacts now")
        m.moveToSpam(shop)
        XCTAssertEqual(spam(), [], "also not by hand")
    }

    func testStoppingTheAdsIsNoConversation() {
        give([sms(1, thread: 2, addr: shop, body: ad), sms(2, thread: 2, addr: shop, incoming: false, body: "11")])
        XCTAssertEqual(spam(), [2])
    }

    func testByHandIntoSpamAndOut() {
        give([sms(1, thread: 1, addr: "Gym", body: "سلام"), sms(2, thread: 2, addr: shop, body: ad)])
        m.moveToSpam("Gym"); m.notSpam(shop)
        XCTAssertEqual(spam(), [1])
        m.spam.on = false
        XCTAssertEqual(spam(), [1], "put there by hand: also with the filter off")
        m.notSpam("Gym")
        XCTAssertEqual(spam(), [])
    }

    func testACodeIsToldAlsoFromSpam() {
        let code = sms(1, thread: 1, body: "Your code is 482913"), other = sms(2, thread: 1, body: "hello")
        XCTAssertTrue(SpamRule.isTold(code, spam: true, isAd: false))
        XCTAssertFalse(SpamRule.isTold(other, spam: true, isAd: false))
        XCTAssertFalse(SpamRule.isTold(code, spam: true, isAd: true))
        XCTAssertTrue(SpamRule.isTold(other, spam: false, isAd: true))
    }

    func testReadAllStaysInItsFolder() {
        linkUp(m)
        give([sms(1, thread: 1, body: "سلام"), sms(2, thread: 2, addr: shop, body: ad)])
        m.markAllRead()
        XCTAssertEqual(m.conversations.filter { $0.unread > 0 }.map(\.thread), [2])
        m.markAllRead(spam: true)
        XCTAssertTrue(m.conversations.allSatisfy { $0.unread == 0 })
    }

    // MARK: Recently Deleted

    func testDeletedTextsCanBeRecovered() throws {
        linkUp(m)
        give([sms(1, thread: 1, body: "a"), sms(2, thread: 1, body: "b", sub: 3), sms(3, thread: 2, addr: "+10000000002", body: "c")])
        m.deleteConversation(1)
        m.deleteMessages([3])
        XCTAssertEqual(m.deletedConversations.map(\.texts.count).sorted(), [1, 2])
        let mine = try XCTUnwrap(m.deletedConversations.first { $0.texts.count == 2 })
        XCTAssertEqual(mine.daysLeft(), 30)
        m.recover([mine.id])
        let r = try XCTUnwrap(sent.last(MsgType.smsRestore))
        XCTAssertTrue(r.expectReply)
        XCTAssertEqual((r.b["items"] as? [[String: Any]])?.map { $0["body"] as? String }, ["a", "b"])
        // The Android phone gives them new ids; here they leave Recently Deleted by what they are.
        var back = mine.texts; back[0].id = 11; back[1].id = 12; back[0].read = true; back[1].read = true
        feed(m, wire(MsgType.smsRestored, SmsRestored(ok: true, items: back), re: r.id))
        XCTAssertEqual(m.data.sms.map(\.id), [11, 12])
        XCTAssertEqual(m.deletedConversations.map(\.texts.count), [1])
        m.deleteForGood(Set(m.deletedConversations.map(\.id)))
        XCTAssertTrue(m.deletedConversations.isEmpty)
    }

    func testARefusedDeletionIsNotDeleted() {
        linkUp(m)
        let text = sms(1, thread: 1, body: "a")
        give([text])
        m.deleteMessages([1])
        XCTAssertEqual(m.deletedConversations.count, 1)
        feed(m, wire(MsgType.smsDeleted, SmsDeleted(ok: false, ids: [], err: "no")))
        give([text])   // the full sync it asks for
        XCTAssertTrue(m.deletedConversations.isEmpty)
    }

    func testAfterThirtyDaysTheyAreGone() {
        let now = Date(), day: Int64 = 86_400_000, t = Int64(now.timeIntervalSince1970 * 1000)
        let all = [DeletedSms(sms: sms(1, thread: 1), at: t - 31 * day), DeletedSms(sms: sms(2, thread: 1), at: t - 29 * day)]
        XCTAssertEqual(DeletedSms.current(all, now: now).map(\.sms.id), [2])
        XCTAssertEqual(DeletedConversation.group(all, now: now).first?.daysLeft(now: now), 1)
    }

    func testLongTextsAreRecoveredInParts() {
        let long = (1...100).map { sms(Int64($0), thread: 1, body: String(repeating: "ب", count: 1000)) }
        var left = long[...], parts = 0
        while !left.isEmpty { let p = AppModel.restorePage(left); XCTAssertFalse(p.isEmpty); left = left.dropFirst(p.count); parts += 1 }
        XCTAssertGreaterThan(parts, 10)
        XCTAssertEqual(AppModel.restorePage([sms(1, thread: 1, body: String(repeating: "x", count: 50_000))][...]).count, 1, "one long text still goes")
    }
}
