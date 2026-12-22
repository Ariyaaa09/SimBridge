package app.tether.link

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertisingSet
import android.bluetooth.le.AdvertisingSetCallback
import android.bluetooth.le.AdvertisingSetParameters
import android.os.SystemClock
import android.util.Log
import app.tether.core.WakeBeacon
import app.tether.core.WakeBeaconPlan
import java.util.UUID

/**
 * SimBridge: puts [WakeBeacon] on the air as [WakeBeaconPlan] says. A second advertising set beside the link's own
 * one, not connectable. One set for as long as Bluetooth is on: it is paused and given new data, never started again
 * (sets started and stopped on every change leaked, see BlePeripheral.startAdvertising).
 */
@SuppressLint("MissingPermission")
class WakeBeaconSender(private val adapter: () -> BluetoothAdapter?, private val uuid: () -> UUID) {
    private val plan = WakeBeaconPlan()
    private var set: AdvertisingSet? = null
    private var startPending = false
    private var failedAt = 0L

    @Synchronized fun tick(away: Boolean) {
        val now = SystemClock.elapsedRealtime()
        val was = plan.slot
        if (plan.tick(away, now)) apply(was)
        else if (plan.slot != null && set == null && !startPending && now - failedAt > RETRY_MS) apply(was)
    }

    /** A call rings while the iPhone has no session. */
    @Synchronized fun urgent() {
        val was = plan.slot
        if (plan.urgent(SystemClock.elapsedRealtime())) apply(was)
    }

    /** Bluetooth is going off or the service stops. */
    @Synchronized fun stop() {
        plan.tick(false, 0)
        runCatching { adapter()?.bluetoothLeAdvertiser?.stopAdvertisingSet(callback) }
        set = null
        startPending = false
    }

    private fun data(slot: Int): AdvertiseData = AdvertiseData.Builder()
        .addManufacturerData(WakeBeacon.COMPANY, WakeBeacon.frame(uuid(), slot))
        .setIncludeDeviceName(false).setIncludeTxPowerLevel(false).build()

    private fun apply(was: Int?) {
        val slot = plan.slot
        val s = set
        runCatching {
            when {
                slot == null -> s?.enableAdvertising(false, 0, 0)
                s != null -> { s.setAdvertisingData(data(slot)); if (was == null) s.enableAdvertising(true, 0, 0) }
                !startPending -> {
                    val adv = adapter()?.takeIf { it.isEnabled }?.bluetoothLeAdvertiser ?: return
                    startPending = true
                    adv.startAdvertisingSet(AdvertisingSetParameters.Builder()
                        .setLegacyMode(true).setConnectable(false).setScannable(false)
                        .setInterval(AdvertisingSetParameters.INTERVAL_LOW)   // 100 ms, the rate iBeacon expects
                        .setTxPowerLevel(AdvertisingSetParameters.TX_POWER_HIGH).build(),
                        data(slot), null, null, null, callback)
                }
            }
        }.onFailure {
            startPending = false
            failedAt = SystemClock.elapsedRealtime()
            Log.w(TAG, "wake beacon", it)
            LinkLog.add("wake beacon failed: ${it.javaClass.simpleName} ${it.message ?: ""}")
        }
        if (was == null && slot != null) LinkLog.add("no session with the iPhone: wake beacon on")
        if (was != null && slot == null) LinkLog.add("wake beacon off")
    }

    private val callback = object : AdvertisingSetCallback() {
        override fun onAdvertisingSetStarted(started: AdvertisingSet?, txPower: Int, status: Int) = onStarted(started, status)
        override fun onAdvertisingSetStopped(stopped: AdvertisingSet?) = onStopped(stopped)
    }

    @Synchronized private fun onStarted(started: AdvertisingSet?, status: Int) {
        startPending = false
        if (status != AdvertisingSetCallback.ADVERTISE_SUCCESS || started == null) {
            failedAt = SystemClock.elapsedRealtime()
            LinkLog.add("wake beacon failed to start: status=$status")
            return
        }
        set = started
        // The plan may have moved on while the start was pending.
        val slot = plan.slot
        runCatching { if (slot != null) started.setAdvertisingData(data(slot)) else started.enableAdvertising(false, 0, 0) }
    }

    @Synchronized private fun onStopped(stopped: AdvertisingSet?) { if (stopped === set) set = null }

    private companion object {
        const val TAG = "WakeBeacon"
        const val RETRY_MS = 30_000L
    }
}
