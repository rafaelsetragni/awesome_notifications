package me.carda.awesome_notifications_foreground_service

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import java.util.concurrent.Executor
import me.carda.android_awn_core.AwesomeEventListener
import me.carda.android_awn_core.AwesomeEventsReceiver
import me.carda.android_awn_core.AwesomeMethodHandlerRegistry
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.BuildOutcome
import me.carda.android_awn_core.CancelInterceptorRegistry
import me.carda.android_awn_core.NotificationActions
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationBuilderRegistry
import me.carda.awesome_notifications.core.services.ForegroundService
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ServiceController
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ForegroundServiceTest {

    private val context: Context = ApplicationProvider.getApplicationContext()
    private val direct = Executor { it.run() }
    private val handler = ForegroundMethodHandler(ForegroundStarter(context, direct))
    private val events = mutableListOf<Pair<String, Map<String, Any?>>>()
    private val listener = object : AwesomeEventListener {
        override fun onNewAwesomeEvent(eventType: String, content: Map<String, Any?>) {
            events.add(eventType to content)
        }
    }
    private val controllers = mutableListOf<ServiceController<ForegroundService>>()

    private class Answer(
        val handled: Boolean, val value: Any?, val error: Triple<String, String?, Any?>?)

    private fun call(
        method: String, arguments: Any?, handler: ForegroundMethodHandler = this.handler
    ): Answer {
        var value: Any? = "(no answer)"
        var error: Triple<String, String?, Any?>? = null
        val handled = handler.handle(method, arguments, { value = it }) { code, message, details ->
            error = Triple(code, message, details)
        }
        shadowOf(Looper.getMainLooper()).idle()
        return Answer(handled, value, error)
    }

    private fun args(
        id: Int = 7,
        mode: Any? = "stick",
        type: Any? = "dataSync",
        content: Map<String, Any?> = emptyMap(),
        extra: Map<String, Any?> = emptyMap()
    ) = mapOf(
        "notificationModel" to mapOf(
            "content" to mapOf("id" to id, "channelKey" to "services", "title" to "Running") + content,
            "actionButtons" to listOf(mapOf("key" to "STOP", "label" to "Stop", "actionType" to "SilentAction"))
        ) + extra,
        "startMode" to mode,
        "foregroundServiceType" to type
    )

    private fun startedIntent(): Intent? =
        shadowOf(context as Application).nextStartedService

    /** Delivers [intent] to a service, as the system. */
    private fun deliver(
        intent: Intent?,
        controller: ServiceController<ForegroundService> =
            Robolectric.buildService(ForegroundService::class.java).create().also { controllers.add(it) }
    ): Pair<ForegroundService, Int> {
        val service = controller.get()
        val result = service.onStartCommand(intent, 0, 1)
        shadowOf(Looper.getMainLooper()).idle()
        return service to result
    }

    private fun running(id: Int = 7, mode: String = "stick"): ForegroundService {
        call("startForeground", args(id = id, mode = mode))
        return deliver(startedIntent()).first
    }

    private fun notificationOf(service: Service): Notification? =
        shadowOf(service).lastForegroundNotification

    private fun stopped(service: Service) = shadowOf(service).isStoppedBySelf

    @Before fun setUp() {
        AwesomeNotificationsForegroundServicePlugin.install()
        AwesomeEventsReceiver.subscribe(listener)
        AwesomeNotifications(context, direct).setChannel(
            mapOf("channelKey" to "services", "channelName" to "Services"))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) declare(1)
    }

    @After fun tearDown() {
        controllers.forEach { it.destroy() }
        AwesomeEventsReceiver.unsubscribe(listener)
    }

    // MARK: - Start

    @Test fun startingShowsTheNotificationThenAnswers() {
        var answered = false
        handler.handle("startForeground", args(), { answered = true }) { _, _, _ -> }
        shadowOf(Looper.getMainLooper()).idle()
        assertFalse("answers only when shown", answered)

        val (service, result) = deliver(startedIntent())
        assertTrue(answered)
        assertEquals(Service.START_STICKY, result)
        assertEquals(7, shadowOf(service).lastForegroundNotificationId)
        assertEquals("Running", notificationOf(service)!!.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertTrue(ForegroundService.serviceIsRunning(7))
        assertNull(service.onBind(null))
    }

    @Test fun theEventsCarryTheForegroundServiceSource() {
        running()
        assertEquals(listOf("notificationCreated", "notificationDisplayed"), events.map { it.first })
        for ((_, content) in events) {
            assertEquals(7, content["id"])
            assertEquals("ForegroundService", content["createdSource"])
            assertNotNull(content["createdDate"])
        }
    }

    @Test fun theStartModes() {
        val expected = mapOf(
            "stick" to Service.START_STICKY,
            "stickCompatibility" to Service.START_STICKY_COMPATIBILITY,
            "notStick" to Service.START_NOT_STICKY,
            "redeliverIntent" to Service.START_REDELIVER_INTENT,
            null to Service.START_STICKY)
        for ((mode, android) in expected) {
            call("startForeground", args(mode = mode))
            assertEquals("$mode", android, deliver(startedIntent()).second)
        }
    }

    @Test fun theServiceTypes() {
        val expected = mapOf(
            "none" to 0, "manifest" to -1, "dataSync" to 1, "mediaPlayback" to 2, "phoneCall" to 4,
            "location" to 8, "connectedDevice" to 16, "mediaProjection" to 32, "camera" to 64,
            "microphone" to 128, "health" to 256, "remoteMessaging" to 512, "systemExempted" to 1024,
            "shortService" to 2048, "specialUse" to (1 shl 30), "mediaProcessing" to 0)
        assertEquals(ForegroundServiceType.entries.map { it.name }.toSet(), expected.keys)
        for ((name, android) in expected) {
            assertEquals(name, android, ForegroundServiceType.from(name)!!.android)
        }
        assertEquals(ForegroundServiceType.none, ForegroundServiceType.from(null))
        assertNull(ForegroundServiceType.from("bogus"))
    }

    @Config(sdk = [33])
    @Test fun aTypeNewerThanTheDeviceIsNone() {
        assertEquals(0, ForegroundServiceType.health.android)
        assertEquals(1, ForegroundServiceType.dataSync.android)
    }

    @Test fun theTypeReachesTheService() {
        call("startForeground", args(type = "dataSync"))
        val (service, _) = deliver(startedIntent())
        assertEquals(1, service.foregroundServiceType)
    }

    @Config(sdk = [25])
    @Test fun beforeAndroid8() {
        var answered = false
        handler.handle("startForeground", args(), { answered = true }) { _, _, _ -> }
        shadowOf(Looper.getMainLooper()).idle()
        val (service, _) = deliver(startedIntent())
        assertTrue(answered)
        assertNotNull(notificationOf(service))
    }

    @Test fun startingAgainUpdatesTheNotificationOfTheSameService() {
        call("startForeground", args())
        val controller = Robolectric.buildService(ForegroundService::class.java).create().also { controllers.add(it) }
        deliver(startedIntent(), controller)
        call("startForeground", args(content = mapOf("title" to "Half way")))
        val (service, _) = deliver(startedIntent(), controller)
        assertFalse(stopped(service))
        assertEquals("Half way", notificationOf(service)!!.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
    }

    @Test fun aScheduleIsIgnored() {
        call("startForeground", args(extra = mapOf("schedule" to mapOf("interval" to 60))))
        assertNotNull(startedIntent())
    }

    // MARK: - Refused requests never start the service

    private fun refused(arguments: Any?): Triple<String, String?, Any?>? {
        val error = call("startForeground", arguments).error
        assertNull("the service never starts", startedIntent())
        return error
    }

    @Test fun invalidArguments() {
        assertEquals("arguments.required", refused(null)!!.third)
        assertEquals("MISSING_ARGUMENTS", refused("text")!!.first)
        assertEquals("arguments.invalid.notificationModel", refused(args() - "notificationModel")!!.third)
        assertEquals("arguments.invalid.foreground.startType", refused(args(mode = "bogus"))!!.third)
        assertEquals("arguments.invalid.foreground.serviceType", refused(args(type = "bogus"))!!.third)
    }

    @Test fun anInvalidModel() {
        assertEquals(
            Triple("INVALID_ARGUMENTS", "Notification channel 'none' does not exist.",
                "arguments.invalid.notificationContent.none"),
            refused(args(content = mapOf("channelKey" to "none"))))
        assertEquals("arguments.invalid.foreground.intent",
            refused(args(content = mapOf("title" to "")))!!.third)
    }

    @Test fun aNotificationThatWouldNotBeDisplayed() {
        assertEquals("arguments.invalid.foreground.display",
            refused(args(content = mapOf("displayOnForeground" to false, "displayOnBackground" to false)))!!.third)
    }

    @Test fun notificationsNotAllowedStillStartTheService() {
        shadowOf(context.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(false)
        assertNull(call("startForeground", args()).error)
        assertNotNull(startedIntent())
    }

    private fun withBuilder(build: () -> BuildOutcome, check: () -> Unit) {
        var active = true
        NotificationBuilderRegistry.register(1000) { inner ->
            object : NotificationBuilder(inner) {
                override fun build(context: Context, model: Map<String, Any?>): BuildOutcome =
                    if (active) build() else next(context, model)
            }
        }
        try { check() } finally { active = false }
    }

    @Test fun aDecoratorsRefusalIsAnswered() =
        withBuilder({ BuildOutcome.Failed("CODE", "message", "details") }) {
            assertEquals(Triple("CODE", "message", "details"), refused(args()))
        }

    @Test fun aDecoratorThatTakesOverIsRefused() = withBuilder({ BuildOutcome.Handled }) {
        assertEquals("arguments.invalid.notificationModel", refused(args())!!.third)
    }

    @Test fun anUnexpectedFailureIsAnswered() = withBuilder({ throw IllegalStateException() }) {
        assertEquals(
            Triple("NOTIFICATION_THREAD_EXCEPTION", "IllegalStateException", "unexpectedError"),
            refused(args()))
    }

    /** From the background only `startForegroundService` is allowed. */
    @Test fun aBackgroundStart() {
        val background = object : ContextWrapper(context) {
            override fun startService(service: Intent) = throw IllegalStateException("background")
        }
        val error = call("startForeground", args(),
            ForegroundMethodHandler(ForegroundStarter(background, direct))).error
        assertNull(error)
        assertNotNull(startedIntent())
    }

    /** Android 12+: not even that one. */
    @Test fun aStartTheSystemRefuses() {
        val blocked = object : ContextWrapper(context) {
            override fun startService(service: Intent) = throw IllegalStateException("background")
            override fun startForegroundService(service: Intent) =
                throw IllegalStateException("not allowed")
        }
        val error = call("startForeground", args(),
            ForegroundMethodHandler(ForegroundStarter(blocked, direct))).error
        assertEquals("not allowed", error!!.second)
        // Nothing is left for a later start.
        assertEquals(Service.START_NOT_STICKY, deliver(Intent()).second)
    }

    private fun declare(types: Int) {
        val packages = shadowOf(context.packageManager)
        val component = ComponentName(context, ForegroundService::class.java)
        packages.addOrUpdateService(context.packageManager.getServiceInfo(component, 0).also {
            ServiceInfo::class.java.getDeclaredField("mForegroundServiceType")
                .apply { isAccessible = true }.setInt(it, types)
        })
    }

    @Test fun aTypeTheManifestDoesNotDeclare() {
        declare(1)
        assertEquals("arguments.invalid.foreground.serviceType", refused(args(type = "location"))!!.third)
        // Without the service in the manifest, the system tells what is missing.
        shadowOf(context.packageManager).removeService(
            ComponentName(context, ForegroundService::class.java))
        assertTrue(ForegroundService.declares(context, ForegroundServiceType.location))
    }

    /** A permission of the type not granted, for instance. */
    @Test fun aNotificationTheSystemRefuses() {
        var error: String? = null
        handler.handle("startForeground", args(), {}) { _, message, _ -> error = message }
        shadowOf(Looper.getMainLooper()).idle()
        val intent = startedIntent()
        val original = ForegroundService.goForeground
        ForegroundService.goForeground = { _, _ -> throw SecurityException("missing type") }
        val (service, result) = try {
            deliver(intent)
        } finally {
            ForegroundService.goForeground = original
        }
        assertEquals(Service.START_NOT_STICKY, result)
        assertTrue(stopped(service))
        assertEquals("missing type", error)
        assertFalse(ForegroundService.serviceIsRunning(7))
        assertTrue(events.isEmpty())
    }

    // MARK: - Stop

    @Test fun stopForegroundStopsTheService() {
        val service = running()
        val answer = call("stopForeground", mapOf("id" to 7))
        assertTrue(answer.handled)
        assertNull(answer.value)
        assertTrue(stopped(service))
        assertFalse(ForegroundService.serviceIsRunning(7))
    }

    @Test fun stoppingAnotherIdDoesNothing() {
        val service = running()
        assertNull(call("stopForeground", mapOf("id" to 8)).value)
        assertNull(call("stopForeground", null).value)
        assertFalse(stopped(service))
    }

    @Test fun aDestroyedServiceIsNotRunning() {
        running()
        controllers.removeAt(0).destroy()
        assertFalse(ForegroundService.serviceIsRunning(7))
    }

    @Test fun theTimeLimitsStopTheService() {
        val service = running()
        service.onTimeout(1)
        assertTrue(stopped(service))
        val other = running(8)
        other.onTimeout(1, 1)
        assertTrue(stopped(other))
    }

    // MARK: - Restarted by the system

    @Test fun aStickyRestartWithNothingToShowStops() {
        val (service, result) = deliver(null)
        assertEquals(Service.START_NOT_STICKY, result)
        assertTrue(stopped(service))
    }

    @Test fun aStrayIntentKeepsARunningService() {
        val service = running()
        assertEquals(Service.START_NOT_STICKY, deliver(Intent(), controllers.first()).second)
        assertFalse(stopped(service))
    }

    @Test fun aRedeliveredIntentShowsTheNotificationAgain() {
        call("startForeground", args(mode = "redeliverIntent"))
        val intent = startedIntent()!!
        deliver(intent)
        controllers.removeAt(0).destroy()
        events.clear()

        // The process is new: only the intent is left.
        val (_, result) = deliver(intent)
        assertEquals(Service.START_REDELIVER_INTENT, result)
        val again = awaitStart()
        val (service, _) = deliver(again)
        assertEquals("Running", notificationOf(service)!!.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertTrue(ForegroundService.serviceIsRunning(7))
    }

    private fun awaitStart(): Intent? {
        repeat(100) {
            shadowOf(Looper.getMainLooper()).idle()
            startedIntent()?.let { return it }
            Thread.sleep(20)
        }
        return null
    }

    @Test fun aRedeliveredIntentThatCantBeShownStops() {
        call("startForeground", args(mode = "redeliverIntent"))
        val intent = startedIntent()!!
        deliver(intent)
        controllers.removeAt(0).destroy()
        AwesomeNotifications(context, direct).removeChannel("services")
        val (service, _) = deliver(intent)
        repeat(100) {
            shadowOf(Looper.getMainLooper()).idle()
            if (!stopped(service)) Thread.sleep(20)
        }
        assertTrue(stopped(service))
    }

    @Test fun aBrokenRedeliveredIntentStops() {
        call("startForeground", args(mode = "redeliverIntent"))
        val intent = startedIntent()!!
        deliver(intent)
        controllers.removeAt(0).destroy()
        for (broken in listOf(
            Intent(intent).putExtra("awn.foreground.model", "{"),
            Intent(intent).putExtra("awn.foreground.type", "bogus"))) {
            val (service, result) = deliver(broken)
            assertEquals(Service.START_NOT_STICKY, result)
            assertTrue(stopped(service))
        }
    }

    // MARK: - Actions

    private fun press(content: Map<String, Any?>, input: String? = null) =
        NotificationActions.dispatch(
            context,
            mapOf("content" to content,
                "actionButtons" to listOf(mapOf("key" to "STOP", "label" to "Stop", "actionType" to "SilentAction"))),
            "STOP", input)

    private val shown get() = events.last { it.first == "notificationDisplayed" }.second

    @Test fun anActionDismissingTheNotificationStopsItsService() {
        val service = running()
        press(shown)
        assertTrue(stopped(service))
    }

    @Test fun aTypedReplyKeepsTheService() {
        val service = running()
        press(shown, input = "text")
        assertFalse(stopped(service))
    }

    @Test fun anotherNotificationsActionKeepsTheService() {
        val service = running()
        press(shown + ("createdSource" to "Local"))
        assertFalse(stopped(service))
        CancelInterceptorRegistry.onActionDismiss(context, mapOf("createdSource" to "ForegroundService"))
        assertFalse(stopped(service))
    }

    /** 0.12.1: dismiss and cancel don't stop the service. */
    @Test fun dismissAndCancelKeepTheService() {
        val service = running()
        AwesomeNotifications(context, direct).run { dismiss(7); cancel(7); cancelAll() }
        assertFalse(stopped(service))
    }

    // MARK: - Plugin

    @Test fun thePluginAnswersUntilDetached() {
        val constructor = FlutterPlugin.FlutterPluginBinding::class.java.declaredConstructors
            .first { it.parameterTypes.firstOrNull() == Context::class.java }
        constructor.isAccessible = true
        val binding = constructor.newInstance(
            *constructor.parameterTypes.mapIndexed { i, _ -> if (i == 0) context else null }.toTypedArray()
        ) as FlutterPlugin.FlutterPluginBinding
        val plugin = AwesomeNotificationsForegroundServicePlugin()
        plugin.onAttachedToEngine(binding)
        assertTrue(AwesomeMethodHandlerRegistry.handle("stopForeground", mapOf("id" to 1), {}))
        assertFalse(AwesomeMethodHandlerRegistry.handle("anotherMethod", null, {}))
        plugin.onDetachedFromEngine(binding)
        assertFalse(AwesomeMethodHandlerRegistry.handle("stopForeground", mapOf("id" to 1), {}))
        plugin.onDetachedFromEngine(binding)
    }

    @Test fun withoutAnErrorChannelARefusalAnswersNull() {
        var value: Any? = "(no answer)"
        assertTrue(handler.handle("startForeground", null) { value = it })
        assertNull(value)
    }

    @Test fun theInitializerInstallsTheInterceptorAndIsAnInertProvider() {
        val provider = ForegroundServiceInitializer()
        assertTrue(provider.onCreate())
        val uri = Uri.parse("content://service")
        assertNull(provider.query(uri, null, null, null, null))
        assertNull(provider.getType(uri))
        assertNull(provider.insert(uri, ContentValues()))
        assertEquals(0, provider.delete(uri, null, null))
        assertEquals(0, provider.update(uri, ContentValues(), null, null))
    }
}
