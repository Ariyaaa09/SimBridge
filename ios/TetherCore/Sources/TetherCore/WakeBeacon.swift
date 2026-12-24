#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// SimBridge: the iBeacon the Android phone sends while this iPhone has no session with it (the Android side is
/// core/WakeBeacon.kt). iOS relaunches an app its owner swiped away when a beacon region it monitors is entered.
public enum WakeBeacon {
    public static let major: UInt16 = 1
    /// The minors the Android phone moves through, so that one of them is always newly entered.
    public static let slots = 4

    /// Which week it is (since 1970, UTC): the beacon has another UUID every week, so nobody can follow the phone by it.
    public static func week(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 / (7 * 86_400)).rounded(.down)) }

    /// One UUID per Android phone and week, from the phone's public key.
    public static func uuid(peripheralKey: Data, week: Int64) -> UUID {
        let w = withUnsafeBytes(of: week.bigEndian) { Data($0) }
        let h = Array(SHA256.hash(data: Data("SimBridge wake beacon 2".utf8) + peripheralKey + w))
        return UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], h[10], h[11], h[12], h[13], h[14], h[15]))
    }
}
