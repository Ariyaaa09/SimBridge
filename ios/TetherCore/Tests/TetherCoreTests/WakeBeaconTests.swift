import XCTest
@testable import TetherCore

final class WakeBeaconTests: XCTestCase {
    /// The same key and value are in the Android test (app/tether/core/WakeBeaconTest.kt).
    func testTheUuidIsTheOneTheAndroidPhoneSends() {
        let key = Data([4]) + Data((1...64).map { UInt8($0) })
        XCTAssertEqual(WakeBeacon.uuid(peripheralKey: key), UUID(uuidString: "B1D1DBEF-B49C-CC80-5854-A5DBB76AA8E1"))
    }
}
