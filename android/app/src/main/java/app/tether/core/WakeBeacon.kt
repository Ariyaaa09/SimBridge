package app.tether.core

import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.UUID

/**
 * SimBridge: the iBeacon this phone sends while a paired iPhone has no session. iOS does not relaunch an app that its
 * owner swiped away for a Bluetooth connection, but it does when a beacon region the app monitors is entered. The
 * iPhone watches [SLOTS] regions (same UUID and major, one minor each; TetherCore/WakeBeacon.swift).
 *
 * iOS reports an entry once, and the next one only after the region was left (about 30 s without the beacon). So the
 * beacon moves on to the next slot while the iPhone stays away: each slot is silent long enough to be left again.
 */
object WakeBeacon {
    /** Apple's company number: iBeacon frames are its manufacturer data. */
    const val COMPANY = 0x004C
    const val MAJOR = 1
    const val SLOTS = 4
    /** Signal strength at 1 m that the frame states (−59 dBm, the usual value); only distance estimates use it. */
    private const val POWER_AT_1M: Byte = -59
    private const val LABEL = "SimBridge wake beacon 2"

    /** Which week it is (since 1970, UTC): the beacon has another UUID every week, so nobody can follow the phone by it. */
    fun week(epochMs: Long): Long = Math.floorDiv(epochMs, 7 * 86_400_000L)

    /**
     * One UUID per Android phone and week, from the phone's public key, so a beacon wakes only the iPhones paired with
     * this phone. The iPhone watches this week's and next week's.
     */
    fun uuid(peripheralKey: ByteArray, week: Long): UUID {
        val w = ByteBuffer.allocate(8).putLong(week).array()
        val h = ByteBuffer.wrap(MessageDigest.getInstance("SHA-256").digest(LABEL.toByteArray() + peripheralKey + w))
        return UUID(h.long, h.long)
    }

    /** The iBeacon frame after the company number: type, length, UUID, major, minor, power. */
    fun frame(uuid: UUID, slot: Int): ByteArray = ByteBuffer.allocate(23)
        .put(0x02).put(0x15)
        .putLong(uuid.mostSignificantBits).putLong(uuid.leastSignificantBits)
        .putShort(MAJOR.toShort()).putShort(slot.toShort())
        .put(POWER_AT_1M).array()
}

/** When the wake beacon is on, and in which slot. Pure, so it is unit-tested; times are in ms of one steady clock. */
class WakeBeaconPlan {
    /** The slot on the air, or null: silent. */
    var slot: Int? = null; private set
    private var next = 0
    private var awaySince = -1L
    private var slotSince = 0L

    /** [away]: an iPhone is paired and has no session. Called every few seconds; true when [slot] changed. */
    @Synchronized fun tick(away: Boolean, now: Long): Boolean {
        if (!away) {
            awaySince = -1
            return (slot != null).also { slot = null }
        }
        if (awaySince < 0) awaySince = now
        if (slot == null) return if (now - awaySince >= START_AFTER_MS) { move(now); true } else false
        val hold = if (now - awaySince < BUSY_MS) SLOT_MS else SLOT_LATER_MS
        return if (now - slotSince >= hold) { move(now); true } else false
    }

    /** News for the iPhone (a call, a text) and it has no session: a fresh slot at once, so iOS sees an entry now. */
    @Synchronized fun urgent(now: Long): Boolean {
        awaySince = now - START_AFTER_MS   // and the quick changes again, however long it has been away
        if (slot != null && now - slotSince < URGENT_GAP_MS) return false
        move(now)
        return true
    }

    private fun move(now: Long) {
        slot = next
        next = (next + 1) % WakeBeacon.SLOTS
        slotSince = now
    }

    companion object {
        /** A session that is back within this time (a short drop) needs no beacon. */
        const val START_AFTER_MS = 4_000L
        /** With 4 slots each one is silent for 3 × 45 s, well over the ~30 s iOS needs to report it left. */
        const val SLOT_MS = 45_000L
        /** After [BUSY_MS] without the iPhone (it is away, or off): change slots rarely. */
        const val SLOT_LATER_MS = 5 * 60_000L
        const val BUSY_MS = 15 * 60_000L
        const val URGENT_GAP_MS = 5_000L
    }
}
