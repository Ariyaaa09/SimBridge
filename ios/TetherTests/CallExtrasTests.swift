import AVFoundation
import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// Recording a call, the names Siri knows, the favourites' order.
@MainActor
final class CallExtrasTests: XCTestCase {
    private let m = AppModel.shared
    override func setUp() async throws { m.resetForTests() }
    override func tearDown() async throws { m.resetForTests() }

    private func tone(_ n: Int, _ hz: Double) -> [Int16] { (0..<n).map { Int16(8000 * sin(2 * .pi * hz * Double($0) / 16000)) } }

    func testARecordingHasBothSidesAndItsLength() async throws {
        let dir = tempDir(), store = CallRecordings(dir: dir)
        let r = try XCTUnwrap(store.start(call: UUID(), number: "+10000000001", name: "Sara"))
        XCTAssertTrue(store.done.isEmpty, "not listed while it runs")
        let a = tone(48000, 300), b = tone(48000, 1200)
        for k in stride(from: 0, to: 48000, by: 320) {   // 3 s
            r.near(Array(a[k..<min(k + 320, 48000)]), rate: 16000)
            r.far(Array(b[k..<min(k + 320, 48000)]), rate: 16000)
        }
        let saved = await withCheckedContinuation { c in store.stop { c.resume(returning: $0) } }
        let rec = try XCTUnwrap(saved)
        XCTAssertEqual(rec.seconds, 3, accuracy: 0.05)
        XCTAssertEqual(store.of(["+1 000 000 0001"]).count, 1)
        XCTAssertTrue(store.of(["+10000000002"]).isEmpty)
        let f = try AVAudioFile(forReading: store.url(rec))
        XCTAssertEqual(rec.file.suffix(4), ".m4a")
        XCTAssertEqual(Double(f.length) / f.processingFormat.sampleRate, 3, accuracy: 0.3)
        let buf = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 16000))
        f.framePosition = 16000
        try f.read(into: buf)
        let s = Array(UnsafeBufferPointer(start: buf.floatChannelData![0], count: Int(buf.frameLength)))
        XCTAssertGreaterThan(level(s, 300), 0.05, "this iPhone's side"); XCTAssertGreaterThan(level(s, 1200), 0.05, "the other side")
        XCTAssertLessThan(level(s, 700), 0.02)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent(rec.id + ".caf").path), "the raw file is gone")
        XCTAssertEqual(CallRecordings(dir: dir).all, [rec], "kept for the next start")
        store.delete([rec.id])
        XCTAssertTrue(CallRecordings(dir: dir).all.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url(rec).path))
    }

    /// How much of `hz` is in it (0…1).
    private func level(_ s: [Float], _ hz: Double) -> Double {
        var re = 0.0, im = 0.0
        for (i, v) in s.enumerated() { let p = 2 * .pi * hz * Double(i) / 16000; re += Double(v) * cos(p); im += Double(v) * sin(p) }
        return 2 * (re * re + im * im).squareRoot() / Double(max(1, s.count))
    }

    func testNothingRecordedLeavesNothing() async {
        let store = CallRecordings(dir: tempDir())
        _ = store.start(call: UUID(), number: "1", name: nil)
        let saved = await withCheckedContinuation { c in store.stop { c.resume(returning: $0) } }
        XCTAssertNil(saved); XCTAssertTrue(store.all.isEmpty)
    }

    func testTheNamesForSiri() {
        XCTAssertEqual(CallPerson.spoken("💣 Raz"), "Raz"); XCTAssertEqual(CallPerson.spoken("Mahziar 2"), "Mahziar 2"); XCTAssertEqual(CallPerson.spoken("مامان ❤️"), "مامان")
        let people = [("Zed", 1), ("Ali", 2), ("Dad", 3), ("😀", 4), ("Hasti", 5)].map { Contact(id: Int64($0.1), name: $0.0, phones: [Phone(n: "+1000000000\($0.1)")]) }
        let calls = [CallEntry(id: 1, num: "+10000000005", date: 1, dur: 1, type: 1), CallEntry(id: 2, num: "+10000000005", date: 2, dur: 1, type: 2)]
        XCTAssertEqual(CallPerson.order(people, favourites: [3], recents: calls).map(\.name), ["Dad", "Hasti", "Ali", "Zed"])
        let many = (0..<500).map { Contact(id: Int64($0), name: "P\($0)", phones: [Phone(n: "1")]) }
        XCTAssertEqual(CallPerson.order(many, favourites: [], recents: []).count, CallPerson.most)
    }

    func testSiriCallsTheNumberUsedLast() {
        feed(m, wire(MsgType.contactsBatch, ContactsBatch(items: [Contact(id: 7, name: "Ali", phones: [Phone(n: "+10000000001"), Phone(n: "+10000000002")])], more: false, version: "1", full: true)))
        XCTAssertEqual(m.numberToCall("7"), "+10000000001")
        feed(m, wire(MsgType.callsBatch, CallsBatchW(items: [CallEntry(id: 1, num: "+10000000002", date: 5, dur: 9, type: 1)], more: false)))
        XCTAssertEqual(m.numberToCall("7"), "+10000000002")
        XCTAssertNil(m.numberToCall("8"))
    }

    func testFavouritesKeepTheirOrder() {
        feed(m, wire(MsgType.contactsBatch, ContactsBatch(items: (1...4).map { Contact(id: $0, name: "P\($0)", phones: [Phone(n: "1")], starred: $0 != 2) }, more: false, version: "1", full: true)))
        XCTAssertEqual(m.favourites.map(\.id), [1, 3, 4])
        m.favouriteOrder = [4, 1]
        XCTAssertEqual(m.favourites.map(\.id), [4, 1, 3], "one that has no place yet comes last")
    }
}
