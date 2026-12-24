package app.tether.link

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import app.tether.TetherApp

/**
 * SimBridge: keeps this phone's processor awake for a while. With the screen off it sleeps within seconds, and the hub's
 * timers sleep with it: a session that ended then was not followed by the pulses, the wake beacon's changes and the wake
 * notifications that bring the iPhone back, so texts and missed calls waited until someone opened the iPhone app
 * (2026-12-24, Xiaomi 12 Lite). Held only for a known time around something the iPhone should hear about.
 */
object Awake {
    private var lock: PowerManager.WakeLock? = null
    private var until = 0L
    val held: Boolean @Synchronized get() = lock?.isHeld == true

    /** Awake for at least [ms] from now. */
    @Synchronized fun hold(ctx: Context, ms: Long) {
        val end = SystemClock.elapsedRealtime() + ms
        if (end > until) set(ctx, end)
    }

    /** What it was held for is done: asleep again [ms] from now at the latest. */
    @Synchronized fun settle(ctx: Context, ms: Long) {
        val end = SystemClock.elapsedRealtime() + ms
        if (end < until) set(ctx, end)
    }

    private fun set(ctx: Context, end: Long) {
        runCatching {
            val l = lock ?: ctx.applicationContext.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SimBridge:link").apply { setReferenceCounted(false) }.also { lock = it }
            l.acquire((end - SystemClock.elapsedRealtime()).coerceAtLeast(1))
            until = end
        }.onFailure { Log.w("Tether", "wake lock: ${it.message}") }
    }
}

/**
 * SimBridge: a look at the link every so often even while the phone sleeps (Doze included): an iPhone that is still
 * without a session is called again, and a link service the system stopped is started again.
 */
class LinkAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as TetherApp
        Awake.hold(app, 10_000)
        if (LinkService.running == null) runCatching { LinkService.start(app) }.onFailure { LinkLog.add("link service not started by the alarm: ${it.javaClass.simpleName}") }
        val pending = goAsync()
        Thread { try { runCatching { app.hub.alarm() } } finally { pending.finish() } }.start()
    }

    companion object {
        fun set(ctx: Context, inMs: Long) {
            runCatching {
                val pi = PendingIntent.getBroadcast(ctx, 0, Intent(ctx, LinkAlarm::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                ctx.getSystemService(AlarmManager::class.java)
                    ?.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + inMs, pi)
            }.onFailure { Log.w("Tether", "link alarm: ${it.message}") }
        }
    }
}
