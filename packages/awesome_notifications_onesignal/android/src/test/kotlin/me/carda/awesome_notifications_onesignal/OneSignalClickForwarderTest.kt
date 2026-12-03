package me.carda.awesome_notifications_onesignal

import android.content.Context
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class OneSignalClickForwarderTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val store = OneSignalStore(context)
    private val started = mutableListOf<Intent>()
    private val forwarder = OneSignalClickForwarder(
        store = { store },
        parser = OneSignalPushParser { false },
        start = { _, intent -> started.add(intent) }
    )

    private fun remember(id: String, additional: Map<String, Any?> = emptyMap(), grp: String? = null): String {
        val push = JSONObject(mapOf(
            "alert" to "Body",
            "custom" to JSONObject(mapOf("i" to id, "a" to JSONObject(additional))).toString()
        )).apply { grp?.let { put("grp", it) } }.toString()
        store.rememberPush(id, push)
        return push
    }

    private fun content(id: String?, extra: Map<String, Any?> = emptyMap()): Map<String, Any?> =
        mapOf("id" to 7, "payload" to if (id == null) mapOf("k" to "v") else mapOf("onesignalId" to id)) + extra

    @Test fun aTapOpensTheSdksClickActivity() {
        val push = remember("os-1", grp = "chat")
        forwarder.onActionDismiss(context, content("os-1"))
        val intent = started.single()
        assertEquals(OneSignalDefinitions.OPENED_ACTIVITY, intent.component!!.className)
        assertEquals(context.packageName, intent.component!!.packageName)
        assertEquals(push, intent.getStringExtra("onesignalData"))
        assertEquals(7, intent.getIntExtra("androidNotificationId", 0))
        assertEquals("chat", intent.getStringExtra("grp"))
        assertTrue(intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }

    @Test fun aButtonIsTheClicksActionId() {
        remember("os-2", mapOf("actionButtons" to JSONArray().put(JSONObject(mapOf("id" to "yes", "text" to "Yes")))))
        val intent = forwarder.intentFor(context, content("os-2", mapOf("buttonKeyPressed" to "yes")))!!
        assertEquals("yes", JSONObject(intent.getStringExtra("onesignalData")!!).getString("actionId"))
        assertFalse(intent.hasExtra("grp"))
        // A key that is no button of the push still opens.
        assertTrue(forwarder.intentFor(context, content("os-2", mapOf("buttonKeyPressed" to "other"))) != null)
    }

    @Test fun silentAndDismissButtonsAreNotClicks() {
        val buttons = JSONArray()
        for (type in listOf("SilentAction", "SilentBackgroundAction", "DismissAction", "DisabledAction", "Default")) {
            buttons.put(JSONObject(mapOf("key" to type, "label" to type, "actionType" to type)))
        }
        remember("os-3", mapOf("actionButtons" to buttons))
        for (type in listOf("SilentAction", "SilentBackgroundAction", "DismissAction", "DisabledAction")) {
            assertNull(type, forwarder.intentFor(context, content("os-3", mapOf("buttonKeyPressed" to type))))
        }
        assertTrue(forwarder.intentFor(context, content("os-3", mapOf("buttonKeyPressed" to "Default"))) != null)
    }

    @Test fun otherNotificationsAreNotHandedOver() {
        remember("os-4")
        assertNull(forwarder.intentFor(context, mapOf("id" to 1)))
        assertNull(forwarder.intentFor(context, content(null)))
        assertNull(forwarder.intentFor(context, content("unknown")))
        assertNull(forwarder.intentFor(context, content("os-4", mapOf("actionType" to "DismissAction"))))
        store.rememberPush("bad", "not json")
        assertNull(forwarder.intentFor(context, content("bad")))
        // An empty button key is a tap; a push the parser can't read still opens.
        store.rememberPush("unparsed", """{"custom":"{\"i\":\"unparsed\"}"}""")
        assertTrue(forwarder.intentFor(context, content("unparsed", mapOf("buttonKeyPressed" to "x", "id" to "nan"))) != null)
        assertTrue(forwarder.intentFor(context, content("os-4", mapOf("buttonKeyPressed" to ""))) != null)
        forwarder.onActionDismiss(context, content("unknown"))
        assertTrue(started.isEmpty())
    }

    @Test fun aFailedStartIsLogged() {
        remember("os-5")
        val failing = OneSignalClickForwarder({ store }, OneSignalPushParser { false }) { _, _ ->
            throw IllegalStateException("no activity")
        }
        failing.onActionDismiss(context, content("os-5"))
    }

    @Test fun theDefaultStartsTheActivity() {
        remember("os-6")
        OneSignalClickForwarder({ store }, OneSignalPushParser { false })
            .onActionDismiss(context, content("os-6"))
        val next = shadowOf(context as android.app.Application).nextStartedActivity
        assertEquals(OneSignalDefinitions.OPENED_ACTIVITY, next.component!!.className)
    }
}
