package me.carda.awesome_notifications_airship

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.test.core.app.ApplicationProvider
import com.urbanairship.push.NotificationActionButtonInfo
import com.urbanairship.push.NotificationInfo
import com.urbanairship.push.NotificationProxyReceiver
import com.urbanairship.push.PushManager
import com.urbanairship.push.notifications.NotificationProvider
import me.carda.android_awn_core.CancelInterceptorRegistry
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** The user's responses, reported to Airship as on its own notifications. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AirshipResponseReporterTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val sent = mutableListOf<Intent>()

    private val payload = mapOf(
        "com.urbanairship.push.PUSH_ID" to "send-1",
        "com.urbanairship.metadata" to "meta",
        "com.urbanairship.push.ALERT" to "Hello",
        "com.urbanairship.actions" to """{"^d":"app://deals"}""",
        "com.urbanairship.interactive_type" to "group",
        "com.urbanairship.interactive_actions" to
            """{"yes":{"^d":"app://yes"},"later":{"^u":"https://later"}}"""
    )

    private class FakeSdk(val buttons: List<AirshipPushParser.Button>?) : AirshipSdk {
        override fun isReady() = true
        override fun notificationProvider(): NotificationProvider? = null
        override fun setNotificationProvider(provider: NotificationProvider) {}
        override fun buttons(context: Context, type: String?) = buttons
    }

    private fun reporter(buttons: List<AirshipPushParser.Button>? = null) =
        AirshipResponseReporter(context, FakeSdk(buttons), send = { sent.add(it) })

    /** A core action event: the notification's content, plus the pressed button. */
    private fun event(buttonKey: String? = null, payload: Map<String, Any?>? = this.payload) =
        mutableMapOf<String, Any?>("id" to 12, "title" to "T").apply {
            if (payload != null) put("payload", payload)
            if (buttonKey != null) put("buttonKeyPressed", buttonKey)
        }

    @After
    fun tearDown() = AwesomeAirship.resetForTest()

    @Test
    fun theReceiverIsAirships() {
        assertEquals(NotificationProxyReceiver::class.java.name, AirshipResponseReporter.PROXY_RECEIVER)
    }

    @Test
    fun aTapIsAirshipsNotificationResponse() {
        assertTrue(reporter().report(event()))
        val intent = sent.single()
        assertEquals(PushManager.ACTION_NOTIFICATION_RESPONSE, intent.action)
        assertEquals(AirshipResponseReporter.PROXY_RECEIVER, intent.component!!.className)
        assertEquals(context.packageName, intent.component!!.packageName)
        // What Airship's NotificationIntentProcessor reads.
        val info = NotificationInfo.fromIntent(intent)!!
        assertEquals("send-1", info.message.sendId)
        assertEquals("meta", info.message.metadata)
        assertEquals(12, info.notificationId)
        assertEquals("app://deals", info.message.actions["^d"]!!.string)
        assertNull(NotificationActionButtonInfo.fromIntent(intent))
        // The core opened the app already: Airship sends this instead.
        val content = intent.getParcelableExtra(
            PushManager.EXTRA_NOTIFICATION_CONTENT_INTENT, PendingIntent::class.java)
        assertNotNull(content)
        val noOp = shadowOf(content).savedIntent
        assertNull(noOp.action)
        assertEquals(AirshipResponseReporter.PROXY_RECEIVER, noOp.component!!.className)
    }

    @Test
    fun aButtonCarriesItsIdAndItsActions() {
        reporter(listOf(AirshipPushParser.Button("yes", "Yes", foreground = false, requiresInput = false)))
            .report(event(buttonKey = "yes"))
        val intent = sent.single()
        val button = NotificationActionButtonInfo.fromIntent(intent)!!
        assertEquals("yes", button.buttonId)
        assertFalse(button.isForeground)
        assertEquals("yes", button.description)
        assertEquals(
            JSONObject("""{"^d":"app://yes"}""").toString(),
            intent.getStringExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_ACTIONS_PAYLOAD))
    }

    @Test
    fun aButtonUnknownToAirshipOpensTheAppAndHasNoActions() {
        reporter(null).report(event(buttonKey = "custom"))
        val intent = sent.single()
        assertTrue(NotificationActionButtonInfo.fromIntent(intent)!!.isForeground)
        assertFalse(intent.hasExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_ACTIONS_PAYLOAD))
    }

    @Test
    fun ignoresWhatIsNotAnAirshipPush() {
        assertFalse(reporter().report(event(payload = mapOf("custom" to "x"))))
        assertFalse(reporter().report(event(payload = null)))
        assertTrue(sent.isEmpty())
    }

    @Test
    fun aMissingIdIsAirshipsNone() {
        reporter().report(mapOf("payload" to payload))
        assertEquals(-1, NotificationInfo.fromIntent(sent.single())!!.notificationId)
    }

    @Test
    fun readsOnlyTheTextsOfThePayload() {
        assertEquals(mapOf("a" to "b"),
            AirshipResponseReporter.payloadOf(mapOf("payload" to mapOf("a" to "b", "c" to null, 1 to "x"))))
        assertEquals(emptyMap<String, String>(), AirshipResponseReporter.payloadOf(mapOf("payload" to "x")))
    }

    @Test
    fun findsTheActionsOfAButton() {
        val raw = payload.getValue("com.urbanairship.interactive_actions")
        assertNull(AirshipResponseReporter.buttonActions(raw, "no"))
        assertNull(AirshipResponseReporter.buttonActions("broken", "yes"))
        assertNull(AirshipResponseReporter.buttonActions(null, "yes"))
        assertNull(AirshipResponseReporter.buttonActions("""{"yes":"x"}""", "yes"))
    }

    @Test
    fun theCoreTellsItOfEachUserAction() {
        // As the core does for a tap, in every app state (its CancelInterceptor hook).
        val reporter = reporter()
        CancelInterceptorRegistry.register(reporter)
        try {
            CancelInterceptorRegistry.onActionDismiss(context, event())
            CancelInterceptorRegistry.onActionDismiss(context, event(buttonKey = "later"))
        } finally {
            CancelInterceptorRegistry.unregister(reporter)
        }
        assertEquals(2, sent.size)
        assertEquals("later", sent[1].getStringExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_ID))
    }

    @Test
    fun aFailureIsLoggedNotThrown() {
        val reporter = AirshipResponseReporter(context, FakeSdk(null), send = { error("no") })
        reporter.onActionDismiss(context, event())
    }

    @Test
    fun theDefaultSendBroadcastsToAirship() {
        AirshipResponseReporter(context, FakeSdk(null)).report(event())
        val broadcast = shadowOf(context as android.app.Application).broadcastIntents.single()
        assertEquals(PushManager.ACTION_NOTIFICATION_RESPONSE, broadcast.action)
        assertTrue(broadcast.getBundleExtra(PushManager.EXTRA_PUSH_MESSAGE_BUNDLE) is Bundle)
    }
}
