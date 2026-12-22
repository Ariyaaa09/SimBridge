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
        assertEquals("b1d1dbef-b49c-cc80-5854-a5dbb76aa8e1", WakeBeacon.uuid(key).toString())

    @Test fun theFrameIsAnIBeacon() {
        val f = WakeBeacon.frame(WakeBeacon.uuid(key), 3).joinToString("") { "%02x".format(it) }
        assertEquals("0215" + "b1d1dbefb49ccc805854a5dbb76aa8e1" + "0001" + "0003" + "c5", f)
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

    @Test fun longAwayChangesSlotsRarely() {
        val p = WakeBeaconPlan()
        var changes = 0
        for (t in 0L..WakeBeaconPlan.BUSY_MS + 3_600_000 step 5_000) if (p.tick(true, t) && t > WakeBeaconPlan.BUSY_MS) changes++
        assertTrue("$changes changes in an hour", changes in 10..13)
    }
}
