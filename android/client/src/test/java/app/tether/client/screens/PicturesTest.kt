package app.tether.client.screens

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import app.tether.client.R
import app.tether.client.screens.ClientFixture.app
import app.tether.client.ui.CallActivity
import app.tether.client.ui.MainActivity
import app.tether.client.ui.ThreadActivity
import app.tether.core.T
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Pictures of the client's screens with made-up data, into $SHOTS. */
@RunWith(ScreenRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w411dp-h891dp-night-xhdpi")
class PicturesTest {
    private val people = listOf("Sara Ahmadi", "Dad", "Mom", "Reza Karimi", "Hasti", "Daniel Brown", "Pizza House", "Office")
    private fun num(i: Int) = "+1000000000${i + 1}"

    @Before fun setUp() {
        Screens.fresh(); ClientFixture.paired()
        val now = System.currentTimeMillis(); val min = 60_000L
        val texts = listOf("See you at 6!" to 1, "Call me when you are free" to 1, "OK, on my way" to 2, "Did you see the photos?" to 1, "Thank you" to 1, "The meeting is moved to Monday" to 1, "Your table is ready" to 1, "Please bring the papers" to 1)
        val sms = JSONArray()
        fun add(id: Int, t: Int, body: String, ago: Long, box: Int, read: Boolean) = sms.put(JSONObject().put("id", id).put("thread", t + 1).put("addr", num(t))
            .put("body", body).put("date", now - ago * min).put("box", box).put("read", read).put("sub", 2 + t % 2))
        add(1, 0, "Hi! Are you coming tonight?", 48, 1, true); add(2, 0, "Yes, after work", 45, 2, true); add(3, 0, "Great. Bring the photos please", 40, 1, true); add(4, 0, "Sure", 39, 2, true)
        texts.forEachIndexed { i, (b, box) -> add(10 + i, i, b, 8L + i * i * 170L, box, i > 1) }
        val recents = JSONArray()
        listOf(0 to 3, 1 to 2, 2 to 1, 0 to 1, 3 to 2, 4 to 3, 5 to 1, 7 to 2, 1 to 1, 6 to 2).forEachIndexed { k, (p, type) ->
            recents.put(JSONObject().put("id", 100 - k).put("num", num(p)).put("date", now - (12L + k * k * 47L) * min).put("dur", if (type == 3) 0 else 40 + k * 37).put("type", type).put("sub", 2 + k % 2))
        }
        val contacts = JSONArray()
        people.forEachIndexed { i, n -> contacts.put(JSONObject().put("id", i + 1).put("name", n).put("starred", i in 0..1)
            .put("phones", JSONArray().put(JSONObject().put("n", num(i)).put("type", "mobile"))).put("emails", JSONArray())) }
        app.state.load(JSONObject().put("contacts", contacts).put("recents", recents).put("sms", sms).put("status", JSONObject().put("defaultSub", 2).put("bat", 78)
            .put("sims", JSONArray().put(JSONObject().put("slot", 0).put("sub", 2).put("name", "Personal").put("carrier", "Personal").put("signal", 3))
                .put(JSONObject().put("slot", 1).put("sub", 3).put("name", "Work").put("carrier", "Work").put("signal", 4)))))
        app.changed()
    }

    private fun shoot(a: Activity, name: String) {
        Screens.later(400)
        val v = a.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        v.draw(Canvas(b))
        val dir = File(System.getenv("SHOTS") ?: return).apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test fun tabs() {
        val a = ClientFixture.open(MainActivity::class.java).get()
        for ((n, id) in listOf("recents" to R.string.tab_recents, "contacts" to R.string.tab_contacts, "keypad" to R.string.tab_keypad, "messages" to R.string.tab_messages, "link" to R.string.tab_link)) {
            Screens.tap(Screens.byDesc(a, app.getString(id))); shoot(a, "client-$n")
        }
    }

    @Test fun thread() = shoot(ClientFixture.open(ThreadActivity::class.java) { putExtra("address", num(0)); putExtra("thread", 1L) }.get(), "client-thread")

    @Test fun calls() {
        fun state(s: String) = ClientFixture.receive(T.CALL_STATE, JSONObject().put("cid", "c1").put("num", num(0)).put("name", "Sara Ahmadi").put("state", s).put("dir", "in").put("sub", 2).put("hold", true))
        state("ringing"); shoot(ClientFixture.open(CallActivity::class.java).get(), "client-ringing")
        state("active"); shoot(ClientFixture.open(CallActivity::class.java).get(), "client-call")
    }
}
