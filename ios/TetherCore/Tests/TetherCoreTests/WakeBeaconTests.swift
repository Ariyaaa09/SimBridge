import XCTest
@testable import TetherCore

final class WakeBeaconTests: XCTestCase {
    /// The same key and value are in the Android test (app/tether/core/WakeBeaconTest.kt).
    func testTheUuidIsTheOneTheAndroidPhoneSends() {
        let key = Data([4]) + Data((1...64).map { UInt8($0) })
        XCTAssertEqual(WakeBeacon.uuid(peripheralKey: key, week: 2973), UUID(uuidString: "9C61123A-A736-98BD-8705-7F65CEE624FA"))
        XCTAssertEqual(WakeBeacon.uuid(peripheralKey: key, week: 2974), UUID(uuidString: "D3B66D23-2CC9-CDCB-1073-994D43C1E06C"))
        XCTAssertEqual(WakeBeacon.week(Date(timeIntervalSince1970: 2973 * 7 * 86_400)), 2973)
        XCTAssertEqual(WakeBeacon.week(Date(timeIntervalSince1970: 2974 * 7 * 86_400 - 0.001)), 2973)
    }
}
