package me.carda.awesome_notifications_airship

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.urbanairship.push.PushMessage
import com.urbanairship.push.notifications.NotificationArguments
import com.urbanairship.push.notifications.NotificationProvider
import com.urbanairship.push.notifications.NotificationResult
import me.carda.android_awn_core.ChannelManager
import me.carda.android_awn_core.NotificationBuilder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Airship's provider, replaced by the core's engine. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwnAirshipNotificationProviderTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val created = mutableListOf<Map<String, Any?>>()
    private var failure: Exception? = null
    private lateinit var provider: AwnAirshipNotificationProvider

    private val push = mapOf(
        "com.urbanairship.push.PUSH_ID" to "send-1",
        "com.urbanairship.push.ALERT" to "Hello",
        "com.urbanairship.interactive_type" to "ua_yes_no_foreground",
        "com.urbanairship.notification_channel" to "news"
    )

    private class FakeSdk : AirshipSdk {
        var ready = true
        var provider: NotificationProvider? = null
        val types = mutableListOf<String?>()
        override fun isReady() = ready
        override fun notificationProvider() = provider
        override fun setNotificationProvider(provider: NotificationProvider) { this.provider = provider }
        override fun buttons(context: Context, type: String?): List<AirshipPushParser.Button>? {
            types.add(type)
            return if (type == "ua_yes_no_foreground") listOf(
                AirshipPushParser.Button("yes", "Yes", foreground = true, requiresInput = false)
            ) else null
        }
    }

    @Before
    fun setUp() {
        context.getSharedPreferences(AirshipIdempotency.PREFERENCES, Context.MODE_PRIVATE)
            .edit().clear().commit()
        created.clear()
        failure = null
        provider = AwnAirshipNotificationProvider(
            parser = AirshipPushParser(),
            idempotency = AirshipIdempotency(context),
            buttonsOf = { FakeSdk().buttons(context, it) },
            channelKeyOf = { it ?: "fallback" },
            lifeCycle = { "Foreground" },
            create = { model -> failure?.let { throw it }; created.add(model) },
            clock = { 1_000L }
        )
    }

    private fun arguments(data: Map<String, String> = push): NotificationArguments =
        provider.onCreateNotificationArguments(context, PushMessage(data))

    @Suppress("UNCHECKED_CAST")
    private fun content(model: Map<String, Any?>) = model["content"] as Map<String, Any?>

    @Test
    fun theArgumentsKeepTheChannelAndATimeId() {
        val arguments = arguments()
        assertEquals("news", arguments.notificationChannelId)
        assertEquals(1_000, arguments.notificationId)
        assertNull(arguments.notificationTag)
        val untagged = arguments(mapOf("com.urbanairship.push.ALERT" to "x"))
        assertEquals(NotificationProvider.DEFAULT_NOTIFICATION_CHANNEL, untagged.notificationChannelId)
    }

    @Test
    fun aTaggedPushUsesItsTag() {
        val arguments = arguments(push + ("com.urbanairship.notification_tag" to "score"))
        assertEquals("score", arguments.notificationTag)
        assertEquals("score".hashCode() and 0x7fffffff, arguments.notificationId)
    }

    @Test
    fun theCoreShowsThePushAndAirshipPostsNothing() {
        val result = provider.onCreateNotification(context, arguments())
        assertEquals(NotificationResult.Status.CANCEL, result.status)
        assertNull(result.notification)
        val model = created.single()
        val content = content(model)
        assertEquals(1_000, content["id"])
        assertEquals("Hello", content["body"])
        assertEquals("news", content["channelKey"])
        assertEquals("Foreground", content["createdLifeCycle"])
        assertEquals("1970-01-01 00:00:01", content["createdDate"])
        assertEquals("yes", (model["actionButtons"] as List<*>).map { (it as Map<*, *>)["key"] }.single())
        assertEquals(push, model[NotificationBuilder.PUSH_EXTRAS])
    }

    @Test
    fun aPushWithNothingToShowIsSkipped() {
        val result = provider.onCreateNotification(
            context, arguments(mapOf("com.urbanairship.push.PUSH_ID" to "s")))
        assertEquals(NotificationResult.Status.CANCEL, result.status)
        assertTrue(created.isEmpty())
    }

    @Test
    fun aRepeatedPushIsShownOnce() {
        provider.onCreateNotification(context, arguments())
        provider.onCreateNotification(context, arguments())
        assertEquals(1, created.size)
        // Without a key nothing is deduplicated.
        val noKey = mapOf("com.urbanairship.push.ALERT" to "x", "com.urbanairship.metadata" to "m")
        provider.onCreateNotification(context, arguments(noKey))
        provider.onCreateNotification(context, arguments(noKey))
        assertEquals(3, created.size)
    }

    @Test
    fun aFailureOfTheCoreStillCancels() {
        failure = IllegalStateException("boom")
        val result = provider.onCreateNotification(context, arguments())
        assertEquals(NotificationResult.Status.CANCEL, result.status)
    }

    @Test
    fun onNotificationCreatedDoesNothing() {
        provider.onNotificationCreated(context, mock(android.app.Notification::class.java), arguments())
    }

    @Test
    fun readsTheDataOfThePush() {
        assertEquals(push, AwnAirshipNotificationProvider.dataOf(PushMessage(push)))
    }

    @Test
    fun formatsDatesAsTheCore() {
        assertEquals("1970-01-01 00:00:00", AwnAirshipNotificationProvider.nowUtc(0))
    }

    @Test
    fun choosesACoreChannel() {
        val manager = context.getSystemService(NotificationManager::class.java)
        // No channel at all: the requested one, or none.
        assertEquals("x", AwnAirshipNotificationProvider.channelKey(context, "x"))
        assertNull(AwnAirshipNotificationProvider.channelKey(context, null))

        manager.createNotificationChannel(
            NotificationChannel("com.urbanairship.default", "Airship", NotificationManager.IMPORTANCE_DEFAULT))
        manager.createNotificationChannel(
            NotificationChannel("os_only", "OS", NotificationManager.IMPORTANCE_DEFAULT))
        // Not a core channel: the first channel that is not Airship's.
        assertEquals("os_only", AwnAirshipNotificationProvider.channelKey(context, null))

        ChannelManager.setChannel(context, mapOf(
            "channelKey" to "core_channel", "channelName" to "Core",
            "channelDescription" to "Core", "importance" to "High"))
        assertEquals("core_channel", AwnAirshipNotificationProvider.channelKey(context, "unknown"))
        assertEquals("core_channel", AwnAirshipNotificationProvider.channelKey(context, "core_channel"))
    }

    @Test
    fun theProviderOfTheAppPostsThroughTheCore() {
        ChannelManager.setChannel(context, mapOf(
            "channelKey" to "airship", "channelName" to "Airship",
            "channelDescription" to "Airship pushes", "importance" to "High"))
        val sdk = FakeSdk()
        val app = AwnAirshipNotificationProvider.create(context, sdk)
        val message = PushMessage(push + ("com.urbanairship.title" to "Title"))
        val result = app.onCreateNotification(context, app.onCreateNotificationArguments(context, message))
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(NotificationResult.Status.CANCEL, result.status)
        assertEquals(listOf<String?>("ua_yes_no_foreground"), sdk.types)
        val posted = shadowOf(context.getSystemService(NotificationManager::class.java))
            .allNotifications.single()
        assertEquals("airship", posted.channelId)
        assertEquals("Title", posted.extras.getCharSequence("android.title").toString())
        assertEquals("Hello", posted.extras.getCharSequence("android.text").toString())
        assertEquals("Yes", posted.actions.single().title.toString())
    }

    @Test
    fun logsOnThePlainJvmToo() {
        AwnAirshipNotificationProvider.log("message")
    }
}
