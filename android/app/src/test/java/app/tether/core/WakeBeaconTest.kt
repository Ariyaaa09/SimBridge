package app.tether.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WakeBeaconTest {
    private val key = byteArrayOf(4) + ByteArray(64) { (it + 1).toByte() }

    /** The same key and value are in the iPhone's test (TetherCoreTests/WakeBeaconTests.swift). */
    @Test fun theUuidIsTheOneTheIphoneWatches() =
        assertEquals("9c61123a-a736-98bd-8705-7f65cee624fa", WakeBeacon.uuid(key, 2973).toString())

    @Test fun everyWeekHasItsOwn() {
        assertEquals("d3b66d23-2cc9-cdcb-1073-994d43c1e06c", WakeBeacon.uuid(key, 2974).toString())
        assertEquals(2973L, WakeBeacon.week(2973L * 7 * 86_400_000))
        assertEquals(2973L, WakeBeacon.week(2974L * 7 * 86_400_000 - 1))
    }

    @Test fun theFrameIsAnIBeacon() {
        val f = WakeBeacon.frame(WakeBeacon.uuid(key, 2973), 3).joinToString("") { "%02x".format(it) }
        assertEquals("0215" + "9c61123aa73698bd87057f65cee624fa" + "0001" + "0003" + "c5", f)
    }

    @Test fun aShortDropSendsNothing() {
        val p = WakeBeaconPlan()
        assertFalse(p.tick(true, 0))
        assertFalse(p.tick(true, 3_000))
        assertFalse(p.tick(false, 3_500))
        assertFalse(p.tick(true, 5_000))   // a new drop counts from its own start
        assertNull(p.slot)
    }

    @Test fun itStopsWhenTheIphoneIsBack() {
        val p = WakeBeaconPlan()
        p.tick(true, 0)
        assertTrue(p.tick(true, 5_000)); assertEquals(0, p.slot)
        assertTrue(p.tick(false, 9_000)); assertNull(p.slot)
        assertFalse(p.tick(false, 14_000))
    }

    /** Closed again right after it came back: iOS may still count the last slot as entered, so another one is used. */
    @Test fun theNextTimeAwayUsesAnotherSlot() {
        val p = WakeBeaconPlan()
        p.tick(true, 0); p.tick(true, 5_000); p.tick(false, 9_000)
        p.tick(true, 10_000); p.tick(true, 15_000)
        assertEquals(1, p.slot)
    }

    /** Every slot is silent for longer than the 30 s iOS needs to notice that a region was left. */
    @Test fun aSlotRestsBeforeItComesBack() {
        val p = WakeBeaconPlan()
        val seen = HashMap<Int, Long>()
        var gap = Long.MAX_VALUE
        for (t in 0L..WakeBeaconPlan.BUSY_MS step 5_000) {
            val before = p.slot
            if (p.tick(true, t)) {
                if (before != null) seen[before] = t
                seen[p.slot!!]?.let { gap = minOf(gap, t - it) }
            }
        }
        assertEquals(WakeBeacon.SLOTS, seen.size)
        assertTrue("silent for $gap ms", gap >= 90_000)
    }

    @Test fun aRingingCallMovesOnAtOnce() {
        val p = WakeBeaconPlan()
        p.tick(true, 0); p.tick(true, 5_000)
        assertFalse(p.urgent(6_000))   // this slot has only just started
        assertTrue(p.urgent(20_000)); assertEquals(1, p.slot)
        val q = WakeBeaconPlan()
        assertTrue(q.urgent(0)); assertEquals(0, q.slot)   // before the first tick too
    }

    /** A text after hours away: the slots change quickly again, so iOS gets several chances. */
    @Test fun newsStartsTheQuickChangesAgain() {
        val p = WakeBeaconPlan()
        val late = 3 * 3_600_000L
        for (t in 0L..late step 5_000) p.tick(true, t)
        p.urgent(late + 6_000)
        var changes = 0
        for (t in late + 10_000..late + 6_000 + 3 * WakeBeaconPlan.SLOT_MS step 1_000) if (p.tick(true, t)) changes++
        assertEquals(3, changes)
    }

    @Test fun longAwayChangesSlotsRarely() {
        val p = WakeBeaconPlan()
        var changes = 0
        for (t in 0L..WakeBeaconPlan.BUSY_MS + 3_600_000 step 5_000) if (p.tick(true, t) && t > WakeBeaconPlan.BUSY_MS) changes++
        assertTrue("$changes changes in an hour", changes in 10..13)
    }
}
