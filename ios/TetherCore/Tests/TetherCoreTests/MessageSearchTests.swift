import XCTest
@testable import TetherCore

final class MessageSearchTests: XCTestCase {
    private func sms(_ id: Int64, _ thread: Int64, _ addr: String, _ body: String, _ date: Int64) -> Sms { Sms(id: id, thread: thread, addr: addr, body: body, date: date, box: 1, read: true) }
    private lazy var all = [
        sms(1, 1, "+989121234567", "سلام، فردا ساعت ۵ بیا كتابخانه", 100), sms(2, 1, "+989121234567", "OK see you", 200),
        sms(3, 2, "SamanTel", "بسته اینترنت شما تمام شد", 300), sms(4, 3, "+989350000001", "Mina wrote this", 50), sms(5, 1, "09121234567", "مینا هم میاد", 400),
    ]
    private let names = ["121234567": "مینا رضایی", "350000001": "Sara"]

    func testByNameTheConversationComesOnceAndTheTextsAreThoseWithTheWord() async throws {
        let s = MessageSearch()
        let f = try await XCTUnwrapAsync(await s.find("مینا", in: all, names: names))
        XCTAssertEqual(f.people, [1]); XCTAssertEqual(f.texts.map(\.id), [5])
        let e = try await XCTUnwrapAsync(await s.find("mina", in: all, names: names))
        XCTAssertEqual(e.people, []); XCTAssertEqual(e.texts.map(\.id), [4])
    }

    func testLettersNumbersAndSenders() async throws {
        let s = MessageSearch()
        let book = try await XCTUnwrapAsync(await s.find("کتابخانه", in: all, names: names))
        XCTAssertEqual(book.texts.map(\.id), [1], "written with the Arabic kaf")
        let number = try await XCTUnwrapAsync(await s.find("0912 123", in: all, names: names))
        XCTAssertEqual(number.people, [1])
        let sender = try await XCTUnwrapAsync(await s.find("saman", in: all, names: names))
        XCTAssertEqual(sender.people, [2])
        let none = try await XCTUnwrapAsync(await s.find("zzz", in: all, names: names))
        XCTAssertTrue(none.isEmpty)
        let empty = try await XCTUnwrapAsync(await s.find("  ", in: all, names: names))
        XCTAssertTrue(empty.isEmpty)
    }

    func testATextThatChangedAndOneThatIsGone() async throws {
        let s = MessageSearch()
        _ = await s.find("see", in: all, names: names)
        var later = all
        later[1].body = "bye"; later.removeLast()
        let old = try await XCTUnwrapAsync(await s.find("see you", in: later, names: names)), new = try await XCTUnwrapAsync(await s.find("bye", in: later, names: names))
        let gone = try await XCTUnwrapAsync(await s.find("میاد", in: later, names: names))
        XCTAssertTrue(old.isEmpty); XCTAssertEqual(new.texts.map(\.id), [2]); XCTAssertTrue(gone.isEmpty)
    }

    /// Twenty thousand texts: a letter more is there before the next one is typed.
    func testManyTextsAreFast() async throws {
        let words = ["سلام خوبی كجایی", "بسته اینترنت یک‌ماهه با ۴۰٪ تخفیف، همین الان بخرید", "Your verification code is 48291, do not share it", "فردا میای؟", "مبلغ ۱٬۲۵۰٬۰۰۰ ریال از حساب شما برداشت شد"]
        var many: [Sms] = []
        for i in 0..<20_000 {
            let who = 1_000_000 + i % 400
            many.append(sms(Int64(i), Int64(i % 400), "+98912\(who)", words[i % 5] + " \(i)", Int64(i)))
        }
        let s = MessageSearch()
        await s.prepare(many)
        let start = Date()
        let typed = ["م", "مب", "مبل", "مبلغ", "19999"]
        for q in typed { _ = await s.find(q, in: many, names: [:]) }
        let each = Date().timeIntervalSince(start) / Double(typed.count)
        let ms = Int(each * 1000)
        print("search of 20000 texts: \(ms) ms")
        XCTAssertLessThan(each, 0.35)
        let f = try await XCTUnwrapAsync(await s.find("مبلغ", in: many, names: [:]))
        XCTAssertEqual(f.texts.count, 200); XCTAssertEqual(f.texts.first?.id, 19_999)
    }

    func testTheExcerptStartsNearTheWords() {
        let long = String(repeating: "one two three ", count: 20) + "the needle is here"
        let e = MessageSearch.excerpt(long, for: "needle")
        XCTAssertTrue(e.hasPrefix("…")); XCTAssertLessThan(e.count, 60); XCTAssertTrue(e.contains("needle is here"))
        XCTAssertEqual(MessageSearch.excerpt("a needle\nhere", for: "NEEDLE"), "a needle here")
        XCTAssertEqual(MessageSearch.excerpt("nothing", for: "zzz"), "nothing")
    }

    func testFoldIsAsBefore() {
        XCTAssertEqual(SearchText.fold("Sára ÀB Ｗ"), SearchText.fold("sara ab w"))
        XCTAssertEqual(SearchText.fold("می‌روم"), "میروم"); XCTAssertEqual(SearchText.fold("ABC 12"), "abc 12")
    }
}

private func XCTUnwrapAsync<T>(_ v: T?) async throws -> T { try XCTUnwrap(v) }
