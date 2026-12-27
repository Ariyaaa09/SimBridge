import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// Pinned conversations.
@MainActor
final class PinsTests: XCTestCase {
    private let m = AppModel.shared
    private var sent: SentRecorder!
    private func number(_ i: Int) -> String { "+98912000000\(i)" }

    override func setUp() async throws { m.resetForTests(); m.pins = []; sent = SentRecorder(m) }
    override func tearDown() async throws { m.pins = []; m.resetForTests() }

    private func give(_ l: [Sms]) { feed(m, wire(MsgType.smsBatch, SmsBatchW(items: l, more: false))) }
    private func people(_ n: Int) { give((1...n).map { sms(Int64($0), thread: Int64($0), addr: number($0), body: "hello") }) }
    private var pinned: [Int64] { m.pinned(m.conversations).map(\.thread) }

    func testPinnedInTheOrderTheyWerePinned() {
        people(4)
        XCTAssertEqual(pinned, [])
        for i in [3, 1, 4] { m.setPinned(number(i), true) }
        m.setPinned(number(1), true)
        XCTAssertEqual(pinned, [3, 1, 4], "once each")
        XCTAssertTrue(m.isPinned("0912 000 0003"), "the same person, written another way")
        m.setPinned(number(1), false)
        XCTAssertEqual(pinned, [3, 4])
    }

    func testNoMoreThanNine() {
        give((1...12).map { sms(Int64($0), thread: Int64($0), addr: "+9891200001\(10 + $0)", body: "hello") })
        for i in 1...12 { m.setPinned("+9891200001\(10 + i)", true) }
        XCTAssertEqual(pinned, Array(1...9))
        XCTAssertNotNil(m.notice, "nothing said why the tenth was not pinned")
    }

    func testMoving() {
        people(4)
        for i in 1...4 { m.setPinned(number(i), true) }
        m.movePin(number(4), to: 0, shown: m.pinned(m.conversations))
        XCTAssertEqual(pinned, [4, 1, 2, 3])
        m.movePin(number(4), to: 2, shown: m.pinned(m.conversations))
        XCTAssertEqual(pinned, [1, 2, 4, 3])
        m.movePin(number(4), to: 9, shown: m.pinned(m.conversations))
        XCTAssertEqual(pinned, [1, 2, 4, 3], "there is no such place")
    }

    func testTheNameBelowACircle() {
        XCTAssertEqual(PinName.short("Mahan Salimi", others: ["Dad"], known: true), "Mahan")
        XCTAssertEqual(PinName.short("Mahan Salimi", others: ["Mahan Karimi"], known: true), "Mahan Salimi", "two of them")
        XCTAssertEqual(PinName.short("دکتر احمدی", others: [], known: true), "دکتر احمدی")
        XCTAssertEqual(PinName.short("+98 912 000 0000", others: [], known: false), "+98 912 000 0000")
        XCTAssertEqual(PinName.short("Mom", others: [], known: true), "Mom")
    }

    /// The list's cache: every change is seen.
    func testTheConversationsFollowEveryChange() {
        people(2)
        XCTAssertEqual(m.conversations.count, 2)
        give([sms(9, thread: 7, addr: number(7), body: "new")])
        XCTAssertEqual(m.conversations.first { $0.thread == 7 }?.unread, 1)
        m.markRead(thread: 7)
        XCTAssertEqual(m.conversations.first { $0.thread == 7 }?.unread, 0)
        m.moveToSpam(number(7))
        XCTAssertEqual(m.conversations.first { $0.thread == 7 }?.spam, true)
        feed(m, wire(MsgType.contactsBatch, ContactsBatch(items: [Contact(id: 1, name: "Ali", phones: [Phone(n: number(7))])], more: false, version: "1", full: true)))
        XCTAssertEqual(m.conversations.first { $0.thread == 7 }?.spam, false, "in the contacts now")
    }

    /// Texts of a pinned sender stay in Messages, ads too.
    func testAPinnedOneIsNoSpam() {
        let ad = "حراج پایان فصل، ۵۰٪ تخفیف\nلغو11"
        give([sms(1, thread: 1, addr: "+983000123456", body: ad)])
        XCTAssertEqual(m.spamConversations.count, 1)
        m.setPinned("+983000123456", true)
        XCTAssertEqual(m.spamConversations.count, 0)
        XCTAssertEqual(pinned, [1])
    }

    func testDeletingTheConversationTakesThePinAway() {
        linkUp(m)
        people(2)
        m.setPinned(number(1), true); m.setPinned(number(2), true)
        m.deleteConversation(1)
        XCTAssertEqual(pinned, [2])
        XCTAssertEqual(m.pins.count, 1)
        give([sms(50, thread: 9, addr: number(1), body: "again")])
        XCTAssertEqual(pinned, [2])
    }

    func testWithoutTheLinkNothingIsDeletedAndThePinStays() {
        people(1)
        m.setPinned(number(1), true)
        m.deleteConversation(1)
        XCTAssertEqual(pinned, [1])
    }
}
