import XCTest
@_spi(TetherApp) import TetherCore
@testable import Tether

/// Which missed calls a sync tells about.
final class NewsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func call(_ id: Int64, minutesAgo: Double) -> CallEntry {
        CallEntry(id: id, num: "+10000000001", date: Int64(now.addingTimeInterval(-minutesAgo * 60).timeIntervalSince1970 * 1000), dur: 0, type: 3)
    }

    func testMissedCallsOfTheLastDayAreTold() {
        let told = AppModel.missedToTell([call(3, minutesAgo: 1), call(1, minutesAgo: 25 * 60), call(2, minutesAgo: 300)], now: now, open: false)
        XCTAssertEqual(told.map(\.0.id), [2, 3])
        XCTAssertEqual(told.map(\.1), [true, false], "the older one says when it was")
    }

    func testAnOpenAppIsToldOnlyTheFreshOnes() {
        XCTAssertEqual(AppModel.missedToTell([call(1, minutesAgo: 300), call(2, minutesAgo: 1)], now: now, open: true).map(\.0.id), [2])
    }

    func testAtMostTenTheNewest() {
        XCTAssertEqual(AppModel.missedToTell((1...30).map { call(Int64($0), minutesAgo: Double(40 - $0)) }, now: now, open: false).map(\.0.id), Array(21...30))
    }
}
