package me.carda.awesome_notifications_braze

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.braze.Braze
import com.braze.Constants
import com.braze.IBrazeNotificationFactory
import com.braze.models.push.BrazeNotificationPayload
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.BuildOutcome
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationBuilderRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.atomic.AtomicReference

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class BrazeAndroidTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val routed = mutableListOf<Pair<Intent, Boolean>>()
    private val defaultRouter = BrazeIntents.router

    @Before fun setUp() {
        BrazeRawExtras.clearForTest()
        BrazeIntents.router = { _, intent, onThread -> routed.add(intent to onThread) }
    }

    @After fun tearDown() {
        BrazeIntents.router = defaultRouter
        Braze.customBrazeNotificationFactory = null
    }

    private fun createChannel(key: String) {
        AwesomeNotifications(context).setChannel(
            mapOf("channelKey" to key, "channelName" to key, "channelDescription" to key, "importance" to "High")
        )
    }

    private fun pushBundle() = Bundle().apply {
        putString("_ab", "true"); putString("t", "Title"); putString("a", "Body"); putString("cid", "c1")
        putString("ab_a0_t", "Open"); putString("ab_a0_a", "ab_uri"); putString("ab_a0_id", "open-id")
        putString("ab_a0_uri", "app://deal"); putString("ab_a0_use_webview", "false")
        putString("ab_a1_t", "Close"); putString("ab_a1_a", "ab_none")
    }

    private fun activityIntent(code: Int, action: String) =
        PendingIntent.getActivity(context, code, Intent(action), PendingIntent.FLAG_IMMUTABLE)

    private fun broadcastIntent(code: Int, action: String) =
        PendingIntent.getBroadcast(context, code, Intent(action), PendingIntent.FLAG_IMMUTABLE)

    private val buttons = listOf(
        mapOf("key" to "open-id", "label" to "Open", "actionType" to "Default"),
        mapOf("key" to "braze_button_1", "label" to "Close", "actionType" to "SilentAction"),
        mapOf("key" to "OK", "label" to "Awesome", "actionType" to "Default"),
    )

    private fun builtNotification(): Notification =
        Notification.Builder(context, "c")
            .setContentIntent(activityIntent(1, "tap"))
            .setDeleteIntent(broadcastIntent(2, "swipe"))
            .addAction(Notification.Action.Builder(null, "Open", activityIntent(3, "open")).build())
            .addAction(Notification.Action.Builder(null, "Close", broadcastIntent(4, "close")).build())
            .addAction(Notification.Action.Builder(null, "Awesome", activityIntent(5, "awesome")).build())
            .build()

    private fun saved(pending: PendingIntent): Intent = shadowOf(pending).savedIntent

    // MARK: - Store

    @Test fun `the default channel is kept`() {
        val store = BrazeStore(context)
        assertNull(store.defaultChannelKey)
        store.defaultChannelKey = "push"
        assertEquals("push", BrazeStore(context).defaultChannelKey)
        store.defaultChannelKey = " "
        assertNull(store.defaultChannelKey)
    }

    // MARK: - Routing the actions to both plugins

    @Test fun `tap, swipe and Braze buttons are routed through the package`() {
        val notification = builtNotification()
        val originalTap = notification.contentIntent
        val originalClose = notification.actions[1].actionIntent
        val originalAwesome = notification.actions[2].actionIntent
        BrazeIntents.wrap(context, 9, mapOf("actionButtons" to buttons), notification, pushBundle())

        val tap = saved(notification.contentIntent)
        assertEquals(BrazeTrampolineActivity::class.java.name, tap.component?.className)
        assertTrue(shadowOf(notification.contentIntent).isActivityIntent)
        val tapForward = tap.getParcelableExtra(BrazeIntents.EXTRA_FORWARD, PendingIntent::class.java)
        assertEquals(originalTap, tapForward)
        val tapBraze = tap.getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!
        assertEquals(Constants.BRAZE_PUSH_CLICKED_ACTION, tapBraze.action)
        assertEquals("c1", tapBraze.getStringExtra("cid"))

        val swipe = saved(notification.deleteIntent)
        assertTrue(shadowOf(notification.deleteIntent).isBroadcastIntent)
        assertEquals(BrazeEventReceiver::class.java.name, swipe.component?.className)
        assertEquals(Constants.BRAZE_PUSH_DELETED_ACTION,
            swipe.getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!.action)

        val open = saved(notification.actions[0].actionIntent)
        assertTrue(shadowOf(notification.actions[0].actionIntent).isActivityIntent)
        val openBraze = open.getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!
        assertEquals(Constants.BRAZE_ACTION_CLICKED_ACTION, openBraze.action)
        assertEquals("ab_uri", openBraze.getStringExtra(Constants.BRAZE_ACTION_TYPE_KEY))
        assertEquals("open-id", openBraze.getStringExtra(Constants.BRAZE_ACTION_ID_KEY))
        assertEquals("app://deal", openBraze.getStringExtra(Constants.BRAZE_ACTION_URI_KEY))
        assertEquals("false", openBraze.getStringExtra(Constants.BRAZE_ACTION_USE_WEBVIEW_KEY))
        assertEquals(0, openBraze.getIntExtra(Constants.BRAZE_ACTION_INDEX_KEY, -1))

        val close = notification.actions[1].actionIntent
        assertNotSame(originalClose, close)
        assertTrue(shadowOf(close).isBroadcastIntent)
        val closeBraze = saved(close).getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!
        assertEquals("ab_none", closeBraze.getStringExtra(Constants.BRAZE_ACTION_TYPE_KEY))
        assertNull(closeBraze.getStringExtra(Constants.BRAZE_ACTION_ID_KEY))

        // A button of the awesome sections means nothing to Braze.
        assertSame(originalAwesome, notification.actions[2].actionIntent)
    }

    @Test fun `buttons matched by position, input buttons and missing intents are left alone`() {
        val input = Notification.Action.Builder(null, "Reply", activityIntent(6, "reply"))
            .addRemoteInput(android.app.RemoteInput.Builder("text").build()).build()
        val renamed = Notification.Action.Builder(null, "<b>Open</b>", activityIntent(7, "open")).build()
        val notification = Notification.Builder(context, "c").addAction(renamed).addAction(input).build()
        val originalInput = notification.actions[1].actionIntent
        val bundle = pushBundle().apply { putString("ab_a0_type_missing", "x"); remove("ab_a0_a") }
        BrazeIntents.wrap(context, 9, mapOf("actionButtons" to buttons.take(2)), notification, bundle)
        assertNull(notification.contentIntent)
        assertNull(notification.deleteIntent)
        val open = saved(notification.actions[0].actionIntent)
            .getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!
        assertEquals("ab_open", open.getStringExtra(Constants.BRAZE_ACTION_TYPE_KEY))
        assertSame(originalInput, notification.actions[1].actionIntent)

        // Unmatched titles with a different count: not wrapped.
        val other = Notification.Builder(context, "c")
            .addAction(Notification.Action.Builder(null, "?", activityIntent(8, "x")).build()).build()
        val before = other.actions[0].actionIntent
        BrazeIntents.wrap(context, 9, mapOf("actionButtons" to buttons), other, pushBundle())
        assertSame(before, other.actions[0].actionIntent)
        // No buttons at all.
        BrazeIntents.wrap(context, 9, emptyMap(), Notification.Builder(context, "c").build(), Bundle())
        // A button without a key.
        val keyless = Notification.Builder(context, "c")
            .addAction(Notification.Action.Builder(null, "Open", activityIntent(8, "x")).build()).build()
        val keylessBefore = keyless.actions[0].actionIntent
        BrazeIntents.wrap(context, 9, mapOf("actionButtons" to listOf(mapOf("label" to "Open"))), keyless, pushBundle())
        assertSame(keylessBefore, keyless.actions[0].actionIntent)
    }

    @Test fun `delivery - the core's intent first, then Braze's`() {
        val forward = activityIntent(11, "core.tap")
        val braze = Intent(Constants.BRAZE_PUSH_CLICKED_ACTION).putExtra("cid", "c1")
        val intent = Intent().putExtra(BrazeIntents.EXTRA_FORWARD, forward).putExtra(BrazeIntents.EXTRA_BRAZE, braze)
        BrazeIntents.deliver(context, intent, fromActivity = true)
        assertEquals("core.tap", shadowOf(context as android.app.Application).nextStartedActivity.action)
        assertEquals(Constants.BRAZE_PUSH_CLICKED_ACTION, routed.single().first.action)
        assertFalse(routed.single().second)

        routed.clear()
        BrazeIntents.deliver(context, Intent().putExtra(BrazeIntents.EXTRA_BRAZE, braze), fromActivity = false)
        assertTrue(routed.single().second)

        routed.clear()
        BrazeIntents.deliver(context, Intent(), fromActivity = false)
        assertTrue(routed.isEmpty())
    }

    @Test fun `delivery survives a canceled intent and a failing Braze`() {
        val forward = activityIntent(12, "gone")
        forward.cancel()
        BrazeIntents.router = { _, _, _ -> throw IllegalStateException("braze") }
        BrazeIntents.deliver(
            context,
            Intent().putExtra(BrazeIntents.EXTRA_FORWARD, forward).putExtra(BrazeIntents.EXTRA_BRAZE, Intent("x")),
            fromActivity = false
        )
    }

    @Test fun `the default router hands the intent to Braze's receiver`() {
        BrazeIntents.router = defaultRouter
        BrazeIntents.router(context, Intent("unknown.action"), false)
    }

    @Test fun `the payload copy of the Braze extras`() {
        val bundle = BrazeIntents.extrasFrom(mapOf("cid" to "c1", "n" to 3, "x" to null))
        assertEquals("c1", bundle.getString("cid"))
        assertFalse(bundle.containsKey("n"))
        assertFalse(bundle.containsKey("x"))
    }

    // MARK: - Trampoline and receiver

    @Test fun `the trampoline delivers once and finishes`() {
        val braze = Intent(Constants.BRAZE_PUSH_CLICKED_ACTION)
        val intent = Intent(context, BrazeTrampolineActivity::class.java).putExtra(BrazeIntents.EXTRA_BRAZE, braze)
        val controller = Robolectric.buildActivity(BrazeTrampolineActivity::class.java, intent).setup()
        assertEquals(1, routed.size)
        controller.pause().resume()
        assertEquals(1, routed.size)
        shadowOf(Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(300))
        assertTrue(controller.get().isFinishing)
    }

    @Test fun `a trampoline without an intent finishes`() {
        val controller = Robolectric.buildActivity(BrazeTrampolineActivity::class.java)
        controller.get().intent = null
        controller.setup()
        assertTrue(routed.isEmpty())
    }

    @Test fun `the receiver delivers`() {
        BrazeEventReceiver().onReceive(context, Intent().putExtra(BrazeIntents.EXTRA_BRAZE, Intent("x")))
        assertTrue(routed.single().second)
    }

    // MARK: - Decorator

    private class Inner(val outcome: BuildOutcome) : NotificationBuilder() {
        override fun build(context: Context, model: Map<String, Any?>): BuildOutcome = outcome
    }

    @Test fun `the decorator wraps the notifications of Braze pushes only`() {
        val brazeModel = mapOf("content" to mapOf("id" to 4, "payload" to mapOf("_ab" to "true", "cid" to "c2")))
        val notification = builtNotification()
        val tap = notification.contentIntent
        BrazeTapDecorator(Inner(BuildOutcome.Post(4, notification, brazeModel))).build(context, brazeModel)
        assertNotSame(tap, notification.contentIntent)
        // Without the push's own extras: the payload's copy.
        assertEquals("c2", saved(notification.contentIntent)
            .getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!.getStringExtra("cid"))

        // The push's own extras, when the factory kept them.
        BrazeRawExtras.put(4, Bundle().apply { putString("cid", "raw") })
        val second = builtNotification()
        BrazeTapDecorator(Inner(BuildOutcome.Post(4, second, brazeModel))).build(context, brazeModel)
        assertEquals("raw", saved(second.contentIntent)
            .getParcelableExtra(BrazeIntents.EXTRA_BRAZE, Intent::class.java)!!.getStringExtra("cid"))
        assertNull(BrazeRawExtras.take(4))

        for (model in listOf(
            mapOf("content" to mapOf("id" to 4)),
            mapOf("content" to mapOf("id" to 4, "payload" to mapOf("_ab" to "false"))),
        )) {
            val plain = builtNotification()
            val plainTap = plain.contentIntent
            BrazeTapDecorator(Inner(BuildOutcome.Post(4, plain, model))).build(context, model)
            assertSame(plainTap, plain.contentIntent)
        }
        assertSame(BuildOutcome.Invalid, BrazeTapDecorator(Inner(BuildOutcome.Invalid)).build(context, brazeModel))
    }

    @Test fun `the raw extras keep the last ones only`() {
        for (id in 0 until 40) BrazeRawExtras.put(id, Bundle())
        assertNull(BrazeRawExtras.take(0))
        assertNotNull(BrazeRawExtras.take(39))
    }

    // MARK: - Factory

    private class FakeHandlerSetup {
        var outcome = BrazePushHandler.Outcome.Shown
        val handled = mutableListOf<Map<String, String>>()
    }

    private fun payload(extras: Bundle = pushBundle(), braze: Bundle? = Bundle().apply { putString("k", "v") }) =
        BrazeNotificationPayload(extras, braze, context)

    @Test fun `the factory - shown by the core, by Braze, or not at all`() {
        createChannel("push")
        val displayed = mutableListOf<BrazeNotificationPayload>()
        val braze = Notification.Builder(context, "c").build()
        val fallback = IBrazeNotificationFactory { braze }
        val setup = FakeHandlerSetup()
        val factory = AwnBrazeNotificationFactory(
            { ctx ->
                BrazePushHandler(BrazePushParser(), { "push" }, { true }, { null }, NotificationPoster { model ->
                    setup.handled.add(emptyMap())
                    when (setup.outcome) {
                        BrazePushHandler.Outcome.Shown -> true
                        else -> false
                    }
                })
            },
            { BrazeAnalytics { displayed.add(it) } },
            { fallback }
        )
        val shown = payload()
        assertNull(factory.createNotification(shown))
        assertSame(shown, displayed.single())
        val id = BrazePushParser().notificationId(mapOf("t" to "Title", "a" to "Body"))
        assertEquals("c1", BrazeRawExtras.take(id)?.getString("cid"))

        setup.outcome = BrazePushHandler.Outcome.NotShown
        assertNull(factory.createNotification(payload()))
        assertEquals(1, displayed.size)

        val story = pushBundle().apply { putString("ab_c", "1") }
        assertSame(braze, factory.createNotification(payload(story)))

        val noContext = BrazeNotificationPayload(pushBundle(), null, null)
        assertSame(braze, factory.createNotification(noContext))
    }

    @Test fun `the default factory pieces`() {
        assertNotNull(AwnBrazeNotificationFactory())
        assertTrue(AwnBrazeNotificationFactory.defaultHandler(context) is BrazePushHandler)
        with(AwnBrazeNotificationFactory) {
            assertEquals(mapOf("s" to "x"), Bundle().apply { putString("s", "x"); putInt("i", 1) }.strings())
            assertEquals(emptyMap<String, String>(), (null as Bundle?).strings())
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        assertNull(AwnBrazeNotificationFactory.firstChannel(context))
        manager.createNotificationChannel(NotificationChannel("com_appboy_default_notification_channel", "b", 3))
        assertNull(AwnBrazeNotificationFactory.firstChannel(context))
        manager.createNotificationChannel(NotificationChannel("mine", "m", 3))
        assertEquals("mine", AwnBrazeNotificationFactory.firstChannel(context))
    }

    @Test fun `the default handler shows a push through the core`() {
        createChannel("push")
        BrazeStore(context).defaultChannelKey = "push"
        val answer = AtomicReference<BrazePushHandler.Outcome>()
        val thread = Thread {
            answer.set(AwnBrazeNotificationFactory.defaultHandler(context)
                .handle(mapOf("_ab" to "true", "t" to "Hi", "a" to "There"), emptyMap()))
        }
        thread.start()
        while (thread.isAlive) {
            shadowOf(Looper.getMainLooper()).idle()
            thread.join(10)
        }
        assertEquals(BrazePushHandler.Outcome.Shown, answer.get())
        val shown = context.getSystemService(NotificationManager::class.java).activeNotifications
        assertEquals(1, shown.size)
    }

    // MARK: - Core poster

    @Test fun `the core poster - refused, on the main thread, and timed out`() {
        val refused = AtomicReference<Boolean?>(true)
        val thread = Thread { refused.set(CorePoster(context).post(mapOf("content" to mapOf("id" to 1)))) }
        thread.start()
        while (thread.isAlive) {
            shadowOf(Looper.getMainLooper()).idle()
            thread.join(10)
        }
        assertEquals(false, refused.get())

        // Robolectric's test thread is the main one: never waits.
        assertNull(CorePoster(context).post(mapOf("content" to mapOf("id" to 1))))

        val late = AtomicReference<Boolean?>(true)
        val slow = Thread { late.set(CorePoster(context, timeoutMillis = 1).post(mapOf("content" to mapOf("id" to 1)))) }
        slow.start()
        slow.join()
        assertNull(late.get())
        shadowOf(Looper.getMainLooper()).idle()
    }

    // MARK: - Analytics

    @Test fun `Braze is told about a displayed push, errors kept inside`() {
        val extras = pushBundle().apply { putString("bz_p_e", "true"); putString("bz_p_fn", "1"); putString("bz_p_fx", "3") }
        BrazeAnalytics.Default(context).onDisplayed(BrazeNotificationPayload(extras, Bundle(), context))
        val noMax = pushBundle().apply { putString("bz_p_e", "true"); putString("bz_p_fn", "2"); putString("bz_p_fx", "1") }
        BrazeAnalytics.Default(context).onDisplayed(BrazeNotificationPayload(noMax, Bundle(), context))
        BrazeAnalytics.Default(context).onDisplayed(BrazeNotificationPayload(Bundle(), Bundle(), context))
        val broken = mock(BrazeNotificationPayload::class.java)
        `when`(broken.campaignId).thenThrow(IllegalStateException("x"))
        BrazeAnalytics.Default(context).onDisplayed(broken)
    }

    // MARK: - Provider and plugin

    @Test fun `the provider installs the factory and the decorator once`() {
        Braze.customBrazeNotificationFactory = null
        val provider = AwnBrazeInitProvider()
        assertTrue(provider.onCreate())
        assertSame(AwnBrazeInitProvider.factory, Braze.customBrazeNotificationFactory)
        val custom = IBrazeNotificationFactory { null }
        Braze.customBrazeNotificationFactory = custom
        AwnBrazeInitProvider.install()
        assertSame(custom, Braze.customBrazeNotificationFactory)
        assertTrue(NotificationBuilderRegistry.makeBuilder() is BrazeTapDecorator)

        val uri = android.net.Uri.parse("content://x")
        assertNull(provider.query(uri, null, null, null, null))
        assertNull(provider.getType(uri))
        assertNull(provider.insert(uri, null))
        assertEquals(0, provider.delete(uri, null, null))
        assertEquals(0, provider.update(uri, null, null, null))
    }

    @Test fun `the plugin keeps the default channel`() {
        val binding = mock(FlutterPlugin.FlutterPluginBinding::class.java)
        `when`(binding.applicationContext).thenReturn(context)
        `when`(binding.binaryMessenger).thenReturn(mock(BinaryMessenger::class.java))
        val plugin = AwesomeNotificationsBrazePlugin()
        plugin.onAttachedToEngine(binding)

        val result = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("initialize", mapOf("defaultChannelKey" to "push")), result)
        verify(result).success(true)
        assertEquals("push", BrazeStore(context).defaultChannelKey)

        val other = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("unknown", null), other)
        verify(other).notImplemented()

        val failing = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("initialize", "not a map"), failing)
        verify(failing).error(org.mockito.ArgumentMatchers.eq("INTERNAL_ERROR"),
            org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.isNull())
        plugin.onDetachedFromEngine(binding)
    }
}
