package app.tether.data

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.provider.Telephony
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.util.Log
import app.tether.TetherApp
import app.tether.core.Sms

/** Reads the SMS provider (read-only) and sends through SmsManager. */
class SmsRepo(private val ctx: Context) {
    private val uri: Uri = Telephony.Sms.CONTENT_URI
    private val prefs = ctx.getSharedPreferences("sms", Context.MODE_PRIVATE)
    private var observer: ContentObserver? = null
    private val thread = HandlerThread("sms-observer").apply { start() }

    /** Highest SMS id already pushed live, so the observer only reports new rows. */
    private var lastPushed: Long
        get() = prefs.getLong("last_pushed", -1)
        set(v) = prefs.edit().putLong("last_pushed", v).apply()
    /** When the newest text handed on came: Android gives the id of a deleted newest text to the next one. */
    private var lastDate: Long
        get() = prefs.getLong("last_date", 0)
        set(v) = prefs.edit().putLong("last_date", v.coerceAtMost(System.currentTimeMillis())).apply()
    /** The highest id ever handed on: a text at or below it that is new has the id of a deleted one. */
    private var peak: Long
        get() = prefs.getLong("peak", 0)
        set(v) = prefs.edit().putLong("peak", v).apply()
    private val again = java.util.Collections.synchronizedSet(LinkedHashSet<Long>())

    /** Whether the text [id] handed on just now has the id of an earlier, deleted one. */
    fun isAgain(id: Long): Boolean = id in again

    fun maxId(): Long = query("_id > ?", arrayOf("0"), "_id DESC", 1).firstOrNull()?.id ?: 0

    /** Messages with id > [since], oldest first. A full sync (since = 0) is capped to the newest [cap]. */
    fun since(since: Long, cap: Int = 5000): List<Sms> {
        if (since <= 0) return query(null, null, "_id DESC", cap).reversed()
        return query("_id > ?", arrayOf(since.toString()), "_id ASC", cap)
    }

    @SuppressLint("Range")
    fun query(sel: String?, args: Array<String>?, order: String, limit: Int): List<Sms> {
        val out = ArrayList<Sms>()
        val cols = arrayOf("_id", "thread_id", "address", "body", "date", "type", "read", "sub_id")
        try {
            ctx.contentResolver.query(uri, cols, sel, args, "$order LIMIT $limit")?.use { c ->
                val iSub = c.getColumnIndex("sub_id")
                while (c.moveToNext()) {
                    out.add(Sms(
                        id = c.getLong(0), thread = c.getLong(1), addr = c.getString(2) ?: "",
                        body = c.getString(3) ?: "", date = c.getLong(4), box = c.getInt(5),
                        read = c.getInt(6) != 0, sub = if (iSub >= 0 && !c.isNull(iSub)) c.getInt(iSub) else null,
                    ))
                }
            }
        } catch (e: SecurityException) {
            Log.w(TAG, "no SMS permission")
        }
        return out
    }

    /** Called after any change in the SMS store (read flags too), for the unread mirror. */
    @Volatile var changeListener: (() -> Unit)? = null

    /** Ids of unread incoming texts (newest first, capped): the iPhone marks everything else read.
     *  Null when the provider cannot be read, so nothing is sent (an empty list would mark every text read). */
    fun unreadIds(cap: Int = 3000): List<Long>? = try {
        ctx.contentResolver.query(uri, arrayOf("_id"), "read = 0 AND type = 1", null, "_id DESC LIMIT $cap")
            ?.use { c -> buildList { while (c.moveToNext()) add(c.getLong(0)) } }
    } catch (t: Throwable) { null }

    fun observe(onNew: (Sms) -> Unit) {
        if (observer != null) return
        if (ctx.checkSelfPermission(android.Manifest.permission.READ_SMS) != android.content.pm.PackageManager.PERMISSION_GRANTED) return   // asked again later
        synchronized(this) {
            val top = newest()
            if (lastPushed < 0) lastPushed = top?.id ?: 0
            if (lastDate == 0L && top?.id == lastPushed) lastDate = top.date
            if (peak < lastPushed) peak = lastPushed
        }
        val o = object : ContentObserver(Handler(thread.looper)) {
            override fun onChange(selfChange: Boolean) {
                // A provider error must not take the whole app (and the call link) down.
                runCatching { poll(onNew) }.onFailure { Log.w(TAG, "sms poll failed: ${it.message}") }
                changeListener?.invoke()
            }
        }
        observer = o
        try { ctx.contentResolver.registerContentObserver(Uri.parse("content://sms"), true, o) } catch (_: SecurityException) { observer = null }
    }

    private fun newest(): Sms? = query("_id > ?", arrayOf("0"), "_id DESC", 1).firstOrNull()

    /** Called by the observer and by SmsReceiver (the provider may lag the broadcast). */
    /**
     * SimBridge: only the query and the bookkeeping hold the lock; the texts are handed on after it is released, so a
     * slow send to the iPhone never keeps another caller (the main thread among them) waiting.
     */
    fun poll(onNew: (Sms) -> Unit) {
        val news = synchronized(this) {
            val reused = usedAgain()
            val l = reused + since(lastPushed.coerceAtLeast(1), 200)
            again.addAll(l.map { it.id }.filter { it <= peak && it !in restored })
            l.maxOfOrNull { it.id }?.let { if (it > lastPushed) lastPushed = it; if (it > peak) peak = it }
            l.maxOfOrNull { it.date }?.let { if (it > lastDate) lastDate = it }
            l
        }
        for (s in news) onNew(s)
    }

    /**
     * SimBridge: the newest texts were deleted and new ones have their ids, so "a higher id than the last" misses them:
     * they are the received texts at or below that id that came after everything handed on so far.
     */
    private fun usedAgain(): List<Sms> {
        if (lastPushed <= 0 || lastDate <= 0) return emptyList()
        val top = newest() ?: return emptyList()
        if (top.id > lastPushed || (top.id == lastPushed && top.date <= lastDate)) return emptyList()
        val l = query("_id <= ? AND date > ? AND type = 1", arrayOf(lastPushed.toString(), lastDate.toString()), "_id ASC", 50)
        lastPushed = top.id
        return l
    }

    /** The newest text already handed on (SimBridge: SmsReceiver stops looking once anyone has handed on a newer one). */
    val lastPushedId: Long get() = synchronized(this) { lastPushed }

    /**
     * Marks the incoming messages of [thread] up to id [upTo] as read (and seen), as if the user had opened
     * the conversation on this phone. Android only lets the default SMS app write here; Tether is allowed
     * because the WRITE_SMS app-op is granted through adb (see Adb.allowSmsWrite). Returns rows changed, or
     * -1 when the write was refused.
     */
    fun markRead(thread: Long, upTo: Long): Int = try {
        val v = android.content.ContentValues().apply { put("read", 1); put("seen", 1) }
        ctx.contentResolver.update(uri, v, "thread_id = ? AND _id <= ? AND read = 0 AND type = 1",
            arrayOf(thread.toString(), upTo.toString()))
    } catch (t: Throwable) {
        Log.w("Tether", "mark read refused: ${t.message}")
        -1
    }

    /**
     * REGISTER: exactly these texts read (an iPhone conversation can be part of an Android thread shared by a bulk
     * text, so thread / upTo would miss them or mark someone else's). Returns the rows written, -1 when refused.
     */
    fun markReadIds(ids: List<Long>): Int = try {
        val v = android.content.ContentValues().apply { put("read", 1); put("seen", 1) }
        ids.filter { it > 0 }.chunked(200).sumOf { chunk ->
            ctx.contentResolver.update(uri, v, "_id IN (${chunk.joinToString(",")}) AND read = 0 AND type = 1", null)
        }
    } catch (t: Throwable) {
        Log.w("Tether", "mark read refused: ${t.message}")
        -1
    }

    fun unreadCountIds(ids: List<Long>): Int = ids.filter { it > 0 }.chunked(200).sumOf { chunk ->
        try {
            ctx.contentResolver.query(uri, arrayOf("_id"), "_id IN (${chunk.joinToString(",")}) AND read = 0 AND type = 1", null, null)
                ?.use { it.count } ?: 0
        } catch (t: Throwable) { 0 }
    }

    fun unreadCount(thread: Long, upTo: Long = Long.MAX_VALUE): Int = try {
        ctx.contentResolver.query(uri, arrayOf("_id"), "thread_id = ? AND _id <= ? AND read = 0 AND type = 1",
            arrayOf(thread.toString(), upTo.toString()), null)
            ?.use { it.count } ?: 0
    } catch (t: Throwable) { -1 }

    /**
     * Deletes messages by id, or a whole conversation (its SMS and MMS) when [thread] is set. Needs the same
     * WRITE_SMS app-op as [markRead]. Returns the ids that are gone afterwards, or null when the write was refused.
     */
    fun delete(ids: List<Long>, thread: Long?): List<Long>? {
        val targets = if (thread != null) idsIn(thread) else ids
        if (targets.isEmpty()) return emptyList()
        return try {
            if (thread != null) {
                // Threads URI removes the conversation (MMS too) the way the Messages app does.
                val n = ctx.contentResolver.delete(Uri.parse("content://mms-sms/conversations/$thread"), null, null)
                if (n <= 0) ctx.contentResolver.delete(uri, "thread_id = ?", arrayOf(thread.toString()))
            } else {
                for (chunk in targets.chunked(200)) {
                    ctx.contentResolver.delete(uri, "_id IN (${chunk.joinToString(",")})", null)
                }
            }
            val left = existing(targets)
            if (left.size == targets.size) null else targets - left.toSet()
        } catch (t: Throwable) {
            Log.w(TAG, "delete refused: ${t.message}")
            null
        }
    }

    /** Rows put back by [restore]: no news, whatever their id. */
    private val restored = java.util.Collections.synchronizedSet(HashSet<Long>())
    fun isRestored(id: Long): Boolean = id in restored

    /**
     * SimBridge: puts deleted texts back (Recently Deleted on the iPhone), with their number, time, side and SIM, as
     * read. Android gives them new ids and their number's conversation. Needs the same WRITE_SMS app-op as [markRead].
     * Returns the new rows, or null when the write was refused.
     */
    fun restore(items: List<Sms>): List<Sms>? {
        val out = ArrayList<Sms>()
        for (s in items) {
            if (s.addr.isBlank()) continue
            val v = android.content.ContentValues().apply {
                put("address", s.addr); put("body", s.body); put("date", s.date); put("read", 1); put("seen", 1)
                // Never "outbox" or "queued": Android could send such a text again.
                put("type", when (s.box) { 1 -> 1; 5 -> 5; else -> 2 })
                s.sub?.takeIf { it >= 0 }?.let { put("sub_id", it) }
            }
            // The lock poll() takes: it must know the row is a restored one before it can see it.
            val id = synchronized(this) {
                val n = try { ctx.contentResolver.insert(uri, v)?.lastPathSegment?.toLongOrNull() ?: 0 }
                    catch (t: Throwable) { Log.w(TAG, "restore refused: ${t.message}"); 0 }
                if (n > 0) restored.add(n)
                n
            }
            if (id <= 0) return if (out.isEmpty()) null else out
            query("_id = ?", arrayOf(id.toString()), "_id DESC", 1).firstOrNull()?.let { out.add(it) }
        }
        return out
    }

    /** The numbers a conversation is with (SimBridge: to find its notification). */
    fun addressesIn(thread: Long): List<String> = try {
        ctx.contentResolver.query(uri, arrayOf("address"), "thread_id = ?", arrayOf(thread.toString()), "_id DESC LIMIT 50")
            ?.use { c -> buildSet { while (c.moveToNext()) c.getString(0)?.let { add(it) } }.toList() } ?: emptyList()
    } catch (t: Throwable) { emptyList() }

    fun idsIn(thread: Long): List<Long> = try {
        ctx.contentResolver.query(uri, arrayOf("_id"), "thread_id = ?", arrayOf(thread.toString()), null)
            ?.use { c -> buildList { while (c.moveToNext()) add(c.getLong(0)) } } ?: emptyList()
    } catch (t: Throwable) { emptyList() }

    private fun existing(ids: List<Long>): List<Long> = ids.chunked(200).flatMap { chunk ->
        try {
            ctx.contentResolver.query(uri, arrayOf("_id"), "_id IN (${chunk.joinToString(",")})", null, null)
                ?.use { c -> buildList { while (c.moveToNext()) add(c.getLong(0)) } } ?: emptyList()
        } catch (t: Throwable) { emptyList() }
    }

    /** Every SMS id on the phone (for sync.ids), or null if the provider could not be read. */
    fun allIds(): List<Long>? = try {
        ctx.contentResolver.query(uri, arrayOf("_id"), null, null, "_id ASC")
            ?.use { c -> buildList { while (c.moveToNext()) add(c.getLong(0)) } }
    } catch (e: RuntimeException) { null }

    /** Debug (adb): writes a throw-away incoming row, to test forwarding / blocking without a real SMS. */
    fun insertTest(addr: String, body: String, type: Int = 1): Long = try {
        val v = android.content.ContentValues().apply {
            put("address", addr); put("body", body); put("type", type); put("read", 1); put("seen", 1)
            put("date", System.currentTimeMillis())
        }
        ctx.contentResolver.insert(uri, v)?.lastPathSegment?.toLongOrNull() ?: -1
    } catch (t: Throwable) { Log.w(TAG, "insert refused: ${t.message}"); -1 }

    fun stop() {
        observer?.let { ctx.contentResolver.unregisterContentObserver(it) }
        observer = null
    }

    /**
     * Sends a text. As a non-default SMS app, the system writes the sent message to the provider for us.
     * [dryRun] skips the radio entirely (tests).
     */
    fun send(to: String, body: String, sub: Int?, requestId: Int, dryRun: Boolean = false): String? {
        if (to.isBlank() || body.isEmpty()) return "empty recipient or body"
        if (dryRun) return null
        val mgr = try {
            val base = if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(SmsManager::class.java)
                else @Suppress("DEPRECATION") SmsManager.getDefault()
            val subId = (ctx.applicationContext as TetherApp).sims.resolveSub(sub, forSms = true)
                ?: SubscriptionManager.INVALID_SUBSCRIPTION_ID
            if (subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                if (Build.VERSION.SDK_INT >= 31) base.createForSubscriptionId(subId)
                else @Suppress("DEPRECATION") SmsManager.getSmsManagerForSubscriptionId(subId)
            } else base
        } catch (t: Throwable) {
            return "no SmsManager: ${t.message}"
        }
        val parts = mgr.divideMessage(body)
        val sent = ArrayList<PendingIntent>()
        val delivered = ArrayList<PendingIntent>()
        parts.forEachIndexed { i, _ ->
            sent.add(pi(requestId, "sent", parts.size, i))
            delivered.add(pi(requestId, "delivered", parts.size, i))
        }
        return try {
            mgr.sendMultipartTextMessage(to, null, parts, sent, delivered)
            null
        } catch (t: Throwable) {
            t.message ?: t.javaClass.simpleName
        }
    }

    private fun pi(req: Int, kind: String, count: Int, part: Int): PendingIntent {
        // The data URI makes every part's intent distinct, so no two parts or texts share (and overwrite) one.
        val i = Intent(ctx, SmsStatusReceiver::class.java).setAction("app.tether.SMS_$kind")
            .setData(android.net.Uri.parse("tether-sms://$req/$part"))
            .putExtra("req", req).putExtra("part", part).putExtra("count", count)
        return PendingIntent.getBroadcast(ctx, req * 64 + part * 2 + if (kind == "sent") 0 else 1, i,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    companion object { const val TAG = "Tether" }
}

/** SMS_RECEIVED: nudge the provider poll (the observer also fires). */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as TetherApp
        val pending = goAsync()
        Thread {
            try {
                // SimBridge: look every 250 ms (up to 12 s) for the row the default SMS app stores, so the
                // text reaches the iPhone as soon as it is there instead of after a fixed wait.
                val start = app.sms.lastPushedId
                val until = android.os.SystemClock.elapsedRealtime() + 12_000
                while (android.os.SystemClock.elapsedRealtime() < until) {
                    Thread.sleep(300)
                    if ((runCatching { app.hub.pollSms() }.getOrNull() ?: 0) > 0) break
                    if (app.sms.lastPushedId > start) break   // the provider's observer already handed it on
                }
            } finally {
                pending.finish()
            }
        }.start()
    }
}

class SmsStatusReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val delivery = when (intent.action) {
            "app.tether.SMS_sent" -> false
            "app.tether.SMS_delivered" -> true
            else -> return
        }
        val part = intent.getIntExtra("part", -1)
        val count = intent.getIntExtra("count", 0)
        if (part !in 0 until count) return
        val app = context.applicationContext as TetherApp
        app.hub.smsResult(intent.getIntExtra("req", 0), part, count, delivery,
            resultCode.takeUnless { it == android.app.Activity.RESULT_OK })
    }
}
