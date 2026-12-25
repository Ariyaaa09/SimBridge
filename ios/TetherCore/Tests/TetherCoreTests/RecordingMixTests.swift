import XCTest
@testable import TetherCore

final class RecordingMixTests: XCTestCase {
    func testBothSidesAreOnTheTrackAndNothingIsLost() {
        var m = RecordingMix(rate: 16000)
        var out: [Int16] = []
        for _ in 0..<50 {   // a second in frames of 20 ms, one side after the other
            out += m.add(near: [Int16](repeating: 100, count: 320), rate: 16000)
            out += m.add(far: [Int16](repeating: 1000, count: 320), rate: 16000)
        }
        out += m.finish()
        XCTAssertEqual(out.count, 16000)
        XCTAssertTrue(out.allSatisfy { $0 == 1100 })
    }

    func testOneSideGoesOnAloneWhenTheOtherStops() {
        var m = RecordingMix(rate: 16000)
        var out: [Int16] = []
        for _ in 0..<100 { out += m.add(far: [Int16](repeating: 7, count: 320), rate: 16000) }
        XCTAssertEqual(out.count, 32000 - 6400, "all but the 0.4 s kept for the other side")
        out += m.finish()
        XCTAssertEqual(out, [Int16](repeating: 7, count: 32000))
        XCTAssertTrue(m.finish().isEmpty)
    }

    func testLoudSidesDoNotWrapAround() {
        var m = RecordingMix(rate: 8000)
        _ = m.add(near: [30000, -30000], rate: 8000)
        XCTAssertEqual(m.add(far: [30000, -30000], rate: 8000), [32767, -32768])
    }

    func testAnotherRateKeepsItsLength() {
        var m = RecordingMix(rate: 16000)
        _ = m.add(near: [Int16](repeating: 0, count: 320), rate: 16000)
        let out = m.add(far: [Int16](repeating: 500, count: 160), rate: 8000)
        XCTAssertEqual(out, [Int16](repeating: 500, count: 320))
        XCTAssertEqual(RecordingMix.resample([0, 100], from: 8000, to: 16000), [0, 50, 100, 100])
    }
}
