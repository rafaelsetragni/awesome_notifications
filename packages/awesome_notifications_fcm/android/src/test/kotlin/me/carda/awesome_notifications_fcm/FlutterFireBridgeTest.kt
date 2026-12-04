package me.carda.awesome_notifications_fcm

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.google.firebase.messaging.RemoteMessage
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.Definitions
import me.carda.awesome_notifications_fcm.fakeflutterfire.FakeContextHolder
import me.carda.awesome_notifications_fcm.fakeflutterfire.FakeMessagingService
import me.carda.awesome_notifications_fcm.fakeflutterfire.FakeStore
import me.carda.awesome_notifications_fcm.fakeflutterfire.FakeThrowingService
import me.carda.awesome_notifications_fcm.fakeflutterfire.FakeUncreatableService
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/**
 * With firebase_messaging in the app, Firebase starts this plugin's service
 * instead of its own: firebase_messaging still gets the tokens, and a tap on a
 * push this plugin displays is also its push opened. Without it, nothing
 * changes.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FlutterFireBridgeTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val MESSAGE_ID = "google.message_id"
    private val fakes = "me.carda.awesome_notifications_fcm.fakeflutterfire"
    private val defaults = Triple(
        FlutterFireBridge.serviceClassName,
        FlutterFireBridge.storeClassName,
        FlutterFireBridge.contextHolderClassName
    )

    @Before fun setUp() {
        FlutterFireBridge.resetForTest()
        FakeMessagingService.calls.clear()
        FakeStore.stored.clear()
        FakeContextHolder.context = null
        AwesomeNotifications(context).setChannel(
            mapOf(Definitions.NOTIFICATION_CHANNEL_KEY to "push", Definitions.NOTIFICATION_CHANNEL_NAME to "Push")
        )
    }

    @After fun tearDown() {
        FlutterFireBridge.serviceClassName = defaults.first
        FlutterFireBridge.storeClassName = defaults.second
        FlutterFireBridge.contextHolderClassName = defaults.third
        FlutterFireBridge.resetForTest()
    }

    private fun withFlutterFire(service: String = "FakeMessagingService") {
        FlutterFireBridge.serviceClassName = "$fakes.$service"
        FlutterFireBridge.storeClassName = "$fakes.FakeStore"
        FlutterFireBridge.contextHolderClassName = "$fakes.FakeContextHolder"
        FlutterFireBridge.resetForTest()
    }

    private fun dataPush(id: Int, messageId: String? = "0:$id%x"): RemoteMessage =
        RemoteMessage.Builder("sender@fcm.googleapis.com").apply {
            if (messageId != null) setMessageId(messageId)
            setData(mapOf("content" to """{"id":$id,"channelKey":"push","title":"T","body":"B"}"""))
        }.build()

    private fun notificationPush(messageId: String): RemoteMessage =
        RemoteMessage(android.os.Bundle().apply {
            putString("google.message_id", messageId)
            putString("gcm.n.e", "1")
            putString("gcm.n.title", "Hello")
        })

    private fun awaitPosted(id: Int): Notification? {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val end = System.currentTimeMillis() + 5_000
        while (System.currentTimeMillis() < end) {
            shadowOf(Looper.getMainLooper()).idle()
            manager.activeNotifications.firstOrNull { it.id == id }?.let { return it.notification }
            Thread.sleep(20)
        }
        return null
    }

    // MARK: - Without firebase_messaging

    @Test fun withoutFlutterFireNothingIsHandedOver() {
        assertFalse(FlutterFireBridge.isPresent)
        FlutterFireBridge.onNewToken("t")
        FlutterFireBridge.onRegistered("fid")
        FlutterFireBridge.onUnregistered("fid")
        FlutterFireBridge.keepForTap(context, dataPush(1))
        assertTrue(FakeMessagingService.calls.isEmpty())
        assertTrue(FakeStore.stored.isEmpty())
    }

    @Test fun withoutFlutterFireThePushKeysAreKeptAndNothingIsStored() {
        val service = Robolectric.buildService(AwnFcmService::class.java).create().get()
        service.onMessageReceived(dataPush(81))
        val posted = awaitPosted(81)!!
        assertEquals("0:81%x", posted.extras.getString(MESSAGE_ID))
        val tap = shadowOf(posted.contentIntent).savedIntent
        assertEquals("0:81%x", tap.getStringExtra(MESSAGE_ID))
        assertNotNull(tap.getStringExtra(Definitions.NOTIFICATION_JSON))
        assertTrue(FakeStore.stored.isEmpty())
    }

    // MARK: - With firebase_messaging

    @Test fun tokensAndRegistrationsReachFlutterFire() {
        withFlutterFire()
        assertTrue(FlutterFireBridge.isPresent)
        val service = Robolectric.buildService(AwnFcmService::class.java).create().get()
        service.onNewToken("tok")
        service.onRegistered("fid")
        service.onUnregistered("fid")
        assertEquals(listOf("token:tok", "registered:fid", "unregistered:fid"), FakeMessagingService.calls)
        assertEquals("tok", FcmDefaultsManager.getLastToken(context))
    }

    @Test fun flutterFiresServiceIsCreatedOnce() {
        withFlutterFire()
        FlutterFireBridge.onNewToken("a")
        FlutterFireBridge.onNewToken("b")
        assertEquals(listOf("token:a", "token:b"), FakeMessagingService.calls)
    }

    @Test fun aFailingFlutterFireIsIgnored() {
        withFlutterFire("FakeThrowingService")
        FlutterFireBridge.onNewToken("t")
        withFlutterFire("FakeUncreatableService")
        FlutterFireBridge.onNewToken("t")
        assertTrue(FakeMessagingService.calls.isEmpty())
        // Classes without the expected members.
        FlutterFireBridge.storeClassName = "$fakes.FakeMessagingService"
        FlutterFireBridge.keepForTap(context, dataPush(2))
        FlutterFireBridge.contextHolderClassName = "java.lang.Object"
        FlutterFireBridge.keepForTap(context, dataPush(2))
        assertTrue(FakeStore.stored.isEmpty())
        FakeThrowingService::class.java.name.let { assertTrue(it.endsWith("FakeThrowingService")) }
        FakeUncreatableService::class.java.name.let { assertTrue(it.endsWith("FakeUncreatableService")) }
    }

    @Test fun theTapOnADisplayedPushCarriesItsMessageId() {
        withFlutterFire()
        val service = Robolectric.buildService(AwnFcmService::class.java).create().get()
        service.onMessageReceived(dataPush(82))
        val tap = shadowOf(awaitPosted(82)!!.contentIntent).savedIntent
        assertEquals("0:82%x", tap.getStringExtra(MESSAGE_ID))
        // The core's action still comes with it.
        assertEquals(Definitions.SELECT_NOTIFICATION, tap.action)
        assertNotNull(tap.getStringExtra(Definitions.NOTIFICATION_JSON))
        // A data message is kept where firebase_messaging looks for it.
        assertEquals(listOf("0:82%x"), FakeStore.stored)
        assertSame(context.applicationContext, FakeContextHolder.context)
    }

    @Test fun aNotificationMessageIsKeptByFlutterFiresOwnReceiver() {
        withFlutterFire()
        FlutterFireBridge.keepForTap(context, notificationPush("0:83%x"))
        assertTrue(FakeStore.stored.isEmpty())
    }

    @Test fun aPushWithoutMessageIdHasNothingToOpen() {
        withFlutterFire()
        FlutterFireBridge.keepForTap(context, dataPush(84, messageId = null))
        assertTrue(FakeStore.stored.isEmpty())
    }

    @Test fun anApplicationContextAlreadyHeldIsKept() {
        withFlutterFire()
        val held = context
        FakeContextHolder.context = held
        FlutterFireBridge.keepForTap(context, dataPush(85))
        assertSame(held, FakeContextHolder.context)
        assertEquals(listOf("0:85%x"), FakeStore.stored)
    }
}
