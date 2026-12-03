package me.carda.awesome_notifications_onesignal

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationLifeCycle
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@Suppress("UNCHECKED_CAST")
class OneSignalPushHandlerTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val store = OneSignalStore(context).apply { defaultChannelKey = "push" }

    private class FakePush(
        override val rawPayload: String,
        override val restoring: Boolean = false,
        private val show: Boolean = true
    ) : ReceivedPush {
        val prevented = mutableListOf<Boolean>()
        var asked = 0
        override fun preventDefault(discard: Boolean) { prevented.add(discard) }
        override fun willDisplay(timeoutMs: Long): Boolean { asked++; return show }
    }

    private val oneSignalPush = JSONObject(mapOf(
        "title" to "Hi", "alert" to "Body",
        "custom" to JSONObject(mapOf("i" to "os-1")).toString()
    )).toString()

    private val created = mutableListOf<Map<String, Any?>>()

    private fun handler(
        lifeCycle: NotificationLifeCycle = NotificationLifeCycle.Terminated,
        answer: Boolean? = true,
        canWait: Boolean = true
    ) = OneSignalPushHandler(
        store = store,
        parser = OneSignalPushParser { false },
        lifeCycle = { lifeCycle },
        create = { model, done ->
            created.add(model)
            if (answer != null) done(answer)
        },
        canWait = { canWait },
        background = { it.run() },
        timeoutMs = 50
    )

    @Test fun theCoreShowsItAndTheSdkDoesNot() {
        val push = FakePush(oneSignalPush)
        assertTrue(handler().handle(push))
        assertEquals(listOf(true), push.prevented)
        assertEquals("Body", (created.single()["content"] as Map<String, Any?>)["body"])
        assertEquals(oneSignalPush, store.push("os-1"))
        assertEquals(0, push.asked)
        // The push's own keys go with it, for the notification and its tap.
        assertEquals(
            mapOf("title" to "Hi", "alert" to "Body", "custom" to """{"i":"os-1"}"""),
            created.single()[NotificationBuilder.PUSH_EXTRAS])
    }

    @Test fun thePushKeysAreTextAndABadPayloadHasNone() {
        assertEquals(
            mapOf("n" to "1", "o" to """{"a":1}""", "l" to "[1]"),
            OneSignalPushHandler.pushExtras("""{"n":1,"o":{"a":1},"l":[1],"x":null}"""))
        assertTrue(OneSignalPushHandler.pushExtras("not json").isEmpty())
    }

    @Test fun whenTheCoreFailsTheSdkShowsIt() {
        val push = FakePush(oneSignalPush)
        assertFalse(handler(answer = false).handle(push))
        assertTrue(push.prevented.isEmpty())
    }

    @Test fun noAnswerInTimeIsTakenByTheCore() {
        val push = FakePush(oneSignalPush)
        assertTrue(handler(answer = null).handle(push))
        assertEquals(listOf(true), push.prevented)
    }

    @Test fun onTheMainThreadItIsNotAwaited() {
        val push = FakePush(oneSignalPush)
        assertTrue(handler(answer = false, canWait = false).handle(push))
        assertTrue(handler(answer = true, canWait = false).handle(FakePush(oneSignalPush)))
        assertEquals(listOf(true), push.prevented)
        assertEquals(2, created.size)
    }

    @Test fun inForegroundTheSdkListenersDecideFirst() {
        val shown = FakePush(oneSignalPush, show = true)
        assertTrue(handler(NotificationLifeCycle.Foreground).handle(shown))
        assertEquals(listOf(true), shown.prevented)
        assertEquals(1, shown.asked)
        assertEquals(1, created.size)
        assertTrue(handler(NotificationLifeCycle.Foreground, answer = false).handle(FakePush(oneSignalPush)))
        assertEquals(2, created.size)

        val hidden = FakePush(oneSignalPush, show = false)
        assertTrue(handler(NotificationLifeCycle.Foreground).handle(hidden))
        assertEquals(listOf(true), hidden.prevented)
        assertEquals(2, created.size)
    }

    @Test fun restoredAndEmptyPushesAreLeftToTheSdk() {
        val restored = FakePush(oneSignalPush, restoring = true)
        assertFalse(handler().handle(restored))
        val empty = FakePush("""{"custom":"{\"i\":\"x\"}"}""")
        assertFalse(handler().handle(empty))
        assertTrue(restored.prevented.isEmpty() && empty.prevented.isEmpty())
        assertTrue(created.isEmpty())
        assertNull(store.push("x"))
    }
}
