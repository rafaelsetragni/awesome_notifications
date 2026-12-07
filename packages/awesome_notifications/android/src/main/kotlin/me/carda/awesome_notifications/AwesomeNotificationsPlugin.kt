package me.carda.awesome_notifications

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.app.RemoteInput
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry
import java.util.TimeZone
import me.carda.android_awn_core.ActionType
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.AwesomeEventListener
import me.carda.android_awn_core.AwesomeEventsReceiver
import me.carda.android_awn_core.AwesomeMethodHandlerRegistry
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.AwesomeNotificationsException
import me.carda.android_awn_core.BackgroundActions
import me.carda.android_awn_core.BadgeManager
import me.carda.android_awn_core.CancelInterceptorRegistry
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.LostEventsManager
import me.carda.android_awn_core.MapUtils
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationLifeCycle
import me.carda.android_awn_core.PermissionManager

/**
 * Thin Flutter bridge: translates method-channel calls into the Flutter-free
 * AndroidAwnCore engine. All notification logic lives in the core; the bridge
 * only owns the Activity-bound bits (runtime permission request).
 */
class AwesomeNotificationsPlugin :
    FlutterPlugin,
    MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener,
    PluginRegistry.NewIntentListener,
    AwesomeEventListener {

    private lateinit var channel: MethodChannel
    private lateinit var core: AwesomeNotifications
    private lateinit var appContext: Context

    private val mainHandler = Handler(Looper.getMainLooper())

    private var activity: Activity? = null
    /// The action that launched the app from a killed state (via the Activity's
    /// initial intent), if any — returned by getInitialAction.
    private var initialAction: Map<String, Any?>? = null
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "awesome_notifications")
        channel.setMethodCallHandler(this)
        appContext = binding.applicationContext
        core = AwesomeNotifications(binding.applicationContext)
        // Also installed at process start (AwesomeNotificationsInitializer).
        BackgroundActions.executor = ActionBackgroundExecutor
    }

    // MARK: - AwesomeEventListener

    /** Whether Dart set its listeners (`setEventHandles`) in this engine. */
    @Volatile private var listening = false

    override fun onNewAwesomeEvent(eventType: String, content: Map<String, Any?>) {
        // Before the app sets its listeners Dart would drop the event (a launch
        // tap, for instance): kept and delivered once they are set, as 0.12.
        if (!listening && LostEventsManager.isListened(eventType)) {
            LostEventsManager.save(appContext, eventType, content)
            return
        }
        // Always deliver on the main thread.
        mainHandler.post { channel.invokeMethod(eventType, content) }
    }

    @Suppress("UNCHECKED_CAST")
    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "initialize" -> {
                val args = call.arguments as? Map<String, Any?>
                val channels =
                    (args?.get(Definitions.INITIALIZE_CHANNELS) as? List<Map<String, Any?>>)
                        ?: emptyList()
                val channelGroups =
                    (args?.get(Definitions.INITIALIZE_CHANNEL_GROUPS) as? List<Map<String, Any?>>)
                        ?: emptyList()
                core.initialize(
                    channels,
                    args?.get(Definitions.INITIALIZE_DEFAULT_ICON) as? String,
                    channelGroups)
                ActionHandles.save(
                    appContext, ActionHandles.BACKGROUND_HANDLE,
                    MapUtils.getInstance().getLong(args?.get(ActionHandles.BACKGROUND_HANDLE)))
                // The app is listening from now on: its events (created,
                // displayed, actions…) come here instead of a background
                // isolate. A background engine attaches the plugin too, but
                // its isolate does not initialize it.
                AwesomeEventsReceiver.subscribe(this)
                result.success(true)
            }

            "getLocalTimeZoneIdentifier" -> result.success(TimeZone.getDefault().id)
            "getUtcTimeZoneIdentifier" -> result.success("GMT") // 0.12.1's name for it

            "setEventHandles" -> {
                // Live events come through this channel; the action handle is
                // kept for a killed app's background isolate.
                val args = call.arguments as? Map<String, Any?>
                val actionHandle = MapUtils.getInstance().getLong(args?.get(ActionHandles.ACTION_HANDLE))
                ActionHandles.save(appContext, ActionHandles.ACTION_HANDLE, actionHandle)
                result.success(true)
                // 0.12: the listeners are set, so the events kept while the app
                // wasn't listening (killed, or not set yet) are delivered now.
                listening = (actionHandle ?: 0L) != 0L
                if (listening) AwesomeEventsReceiver.recoverLostEvents(appContext)
            }

            "getInitialAction" -> {
                // Returns the action that launched the app (killed state), or null.
                val removeFromEvents = call.arguments as? Boolean ?: false
                val action = initialAction
                if (removeFromEvents) {
                    initialAction = null
                    // 0.12: the launch action isn't delivered to the listener too.
                    if (action != null) {
                        val id = action[Definitions.NOTIFICATION_ID]
                        val date = action[Definitions.NOTIFICATION_ACTION_DATE]
                        LostEventsManager.remove(appContext) { type, content ->
                            type == Definitions.EVENT_DEFAULT_ACTION &&
                                // JSON may read a number back as another type.
                                content[Definitions.NOTIFICATION_ID]?.toString() == id?.toString() &&
                                content[Definitions.NOTIFICATION_ACTION_DATE] == date
                        }
                    }
                }
                result.success(action)
            }

            "isNotificationAllowed" -> result.success(core.isNotificationAllowed())

            "requestNotifications" -> requestNotifications(call.arguments, result)

            "getPermissionStatuses" -> getPermissionStatuses(call.arguments, result)

            "checkPermissions" -> permissionCall(call.arguments, result) { key, permissions ->
                core.checkPermissions(key, permissions)
            }
            "shouldShowRationale" -> permissionCall(call.arguments, result) { key, permissions ->
                core.shouldShowRationale(key, permissions)
            }

            "showNotificationPage" ->
                PermissionManager.showNotificationPage(appContext, call.arguments as? String, result::success)
            "showAlarmPage" -> PermissionManager.showPreciseAlarmPage(appContext, result::success)
            "showGlobalDndPage" -> PermissionManager.showDnDPage(appContext, result::success)

            "getAppLifeCycle" -> result.success(AppLifeCycle.current(appContext).name)

            "getDrawableData" -> {
                val reference = call.arguments as? String
                if (reference == null) {
                    result.error(
                        Definitions.CODE_INVALID_ARGUMENTS,
                        "Bitmap reference is required",
                        "${Definitions.DETAILED_INVALID_ARGUMENTS}.bitmapReference")
                } else {
                    core.getDrawableData(reference, result::error, result::success)
                }
            }

            "removeNotificationChannel" -> {
                val key = call.arguments as? String
                if (key.isNullOrEmpty()) {
                    result.error(
                        Definitions.CODE_INVALID_ARGUMENTS,
                        "Empty channel key",
                        "${Definitions.DETAILED_INVALID_ARGUMENTS}.channel.key")
                } else {
                    result.success(core.removeChannel(key))
                }
            }

            // 0.12.1 badge counter.
            "getBadgeCount" -> result.success(BadgeManager.get(appContext))
            "setBadgeCount" -> {
                val count = MapUtils.getInstance().getInt(call.arguments) ?: -1
                if (count < 0) {
                    result.error(
                        Definitions.CODE_INVALID_ARGUMENTS,
                        "Invalid Badge value",
                        "${Definitions.DETAILED_INVALID_ARGUMENTS}.badge.value")
                } else {
                    BadgeManager.set(appContext, count)
                    result.success(true)
                }
            }
            "incBadgeCount" -> result.success(BadgeManager.increment(appContext))
            "decBadgeCount" -> result.success(BadgeManager.decrement(appContext))
            "resetBadge" -> {
                BadgeManager.reset(appContext)
                result.success(null)
            }

            "setNotificationChannel" -> {
                (call.arguments as? Map<String, Any?>)?.let { core.setChannel(it) }
                result.success(true)
            }

            "createNewNotification" -> {
                val data = call.arguments as? Map<String, Any?>
                if (data == null) {
                    result.success(false)
                } else {
                    // Async: builds off the main thread; the result comes back on it.
                    // A decorator may reject the model (e.g. an invalid schedule).
                    core.createNotification(
                        data,
                        onError = { code, message, details -> result.error(code, message, details) }
                    ) { created -> result.success(created) }
                }
            }

            "dismissNotification" -> {
                MapUtils.getInstance().getInt(call.arguments)?.let { core.dismiss(it) }
                result.success(true)
            }

            "cancelNotification" -> {
                MapUtils.getInstance().getInt(call.arguments)?.let { core.cancel(it) }
                result.success(true)
            }

            "dismissNotificationsByChannelKey" -> {
                (call.arguments as? String)?.let { core.dismissByChannelKey(it) }
                result.success(true)
            }
            "cancelNotificationsByChannelKey" -> {
                (call.arguments as? String)?.let { core.cancelByChannelKey(it) }
                result.success(true)
            }
            "dismissNotificationsByGroupKey" -> {
                (call.arguments as? String)?.let { core.dismissByGroupKey(it) }
                result.success(true)
            }
            "cancelNotificationsByGroupKey" -> {
                (call.arguments as? String)?.let { core.cancelByGroupKey(it) }
                result.success(true)
            }

            "isNotificationActive" -> {
                val id = MapUtils.getInstance().getInt(call.arguments)
                if (id == null) result.error(
                    Definitions.CODE_MISSING_ARGUMENTS,
                    "Id is required",
                    Definitions.DETAILED_REQUIRED_ARGUMENTS)
                else result.success(core.isActiveOnStatusBar(id))
            }
            "getAllActiveNotificationIds" -> result.success(core.activeIdsOnStatusBar())

            "dismissAllNotifications" -> { core.dismissAll(); result.success(true) }
            "cancelAllNotifications" -> { core.cancelAll(); result.success(true) }

            "getPlatformVersion" -> result.success("Android ${Build.VERSION.RELEASE}")

            else -> {
                // Let registered decorators (e.g. localization) answer their methods.
                val handled = AwesomeMethodHandlerRegistry.handle(
                    call.method,
                    call.arguments,
                    { value -> result.success(value) },
                    { code, message, details -> result.error(code, message, details) }
                )
                if (!handled) result.notImplemented()
            }
        }
    }

    /**
     * 0.12.1 `channelMethodGetPermissionStatuses`: args `channelKey` (String?)
     * and `permissions` (permission names); answers a map permission name →
     * `granted` / `denied` / `notDetermined` / `notSupported`. Missing args
     * fail with MISSING_ARGUMENTS, an empty list with INVALID_ARGUMENTS, an
     * unknown channel with INVALID_ARGUMENTS (`arguments.invalid.channel.key`),
     * anything else with UNKNOWN_EXCEPTION, as 0.12.1 did.
     */
    internal fun getPermissionStatuses(arguments: Any?, result: Result) =
        permissionCall(arguments, result) { key, permissions ->
            core.getPermissionStatuses(key, permissions)
        }

    /** The validation and errors of 0.12.1's permission calls around [answer]. */
    @Suppress("UNCHECKED_CAST")
    private fun permissionCall(
        arguments: Any?,
        result: Result,
        answer: (channelKey: String?, permissions: List<String>) -> Any
    ) {
        try {
            val args = arguments as? Map<String, Any?>
                ?: throw AwesomeNotificationsException(
                    Definitions.CODE_MISSING_ARGUMENTS,
                    "Arguments are missing",
                    Definitions.DETAILED_REQUIRED_ARGUMENTS)
            val channelKey = args[Definitions.NOTIFICATION_CHANNEL_KEY] as String?
            val permissions = args[Definitions.NOTIFICATION_PERMISSIONS] as List<String>?
            if (permissions.isNullOrEmpty())
                throw AwesomeNotificationsException(
                    Definitions.CODE_INVALID_ARGUMENTS,
                    "Permission list is required",
                    Definitions.DETAILED_REQUIRED_ARGUMENTS + ".permissionList")
            result.success(answer(channelKey, permissions))
        } catch (e: AwesomeNotificationsException) {
            result.error(e.code, e.message, e.detailedCode)
        } catch (e: Exception) {
            result.error(
                Definitions.CODE_UNKNOWN_EXCEPTION,
                "${e.localizedMessage}",
                Definitions.DETAILED_UNEXPECTED_ERROR + "." + e.javaClass.simpleName)
        }
    }

    // Dart expects back the list of permissions still MISSING after the request
    // (empty list = everything granted). 0.12 `requestUserPermissions`: the
    // system dialog while Android lets it show, else the settings page; the
    // answer comes when the dialog answers or the app is back in front.
    private fun requestNotifications(arguments: Any?, result: Result) {
        try {
            // 0.12.1: the arguments map and a non-empty permission list are required.
            val args = arguments as? Map<String, Any?>
                ?: throw AwesomeNotificationsException(
                    Definitions.CODE_MISSING_ARGUMENTS,
                    "Arguments are missing",
                    Definitions.DETAILED_REQUIRED_ARGUMENTS)
            val requested = args[Definitions.NOTIFICATION_PERMISSIONS] as? List<String>
            if (requested.isNullOrEmpty())
                throw AwesomeNotificationsException(
                    Definitions.CODE_INVALID_ARGUMENTS,
                    "Permission list is required",
                    Definitions.DETAILED_REQUIRED_ARGUMENTS + ".permissionList")
            PermissionManager.requestUserPermissions(
                activity, appContext,
                args[Definitions.NOTIFICATION_CHANNEL_KEY] as? String,
                requested,
                args[Definitions.NOTIFICATION_OPEN_SETTINGS_WHEN_DENIED] as? Boolean ?: false
            ) { missing ->
                mainHandler.post { result.success(missing) }
            }
        } catch (e: AwesomeNotificationsException) {
            result.error(e.code, e.message, e.detailedCode)
        } catch (e: Exception) {
            result.error(
                Definitions.CODE_UNKNOWN_EXCEPTION,
                "${e.localizedMessage}",
                Definitions.DETAILED_UNEXPECTED_ERROR + "." + e.javaClass.simpleName)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean = PermissionManager.onDialogResult(requestCode)

    /** Back from a settings page: the waiting permission requests answer. */
    private val foregroundCallbacks = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityResumed(resumed: Activity) {
            if (resumed === activity) PermissionManager.onForeground()
        }
        override fun onActivityCreated(a: Activity, state: Bundle?) {}
        override fun onActivityStarted(a: Activity) {}
        override fun onActivityPaused(a: Activity) {}
        override fun onActivityStopped(a: Activity) {}
        override fun onActivitySaveInstanceState(a: Activity, state: Bundle) {}
        override fun onActivityDestroyed(a: Activity) {}
    }

    private fun watchForeground(attached: Activity?) {
        activity?.application?.unregisterActivityLifecycleCallbacks(foregroundCallbacks)
        activity = attached
        attached?.application?.registerActivityLifecycleCallbacks(foregroundCallbacks)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        AwesomeEventsReceiver.unsubscribe(this)
    }

    // MARK: - Notification tap (defaultAction)

    override fun onNewIntent(intent: Intent): Boolean {
        handleNotificationIntent(intent)
        return false
    }

    /**
     * Emits an action event when the app is (re)opened by tapping a notification
     * or one of its foreground (`Default`) action buttons. Non-foreground buttons
     * never reach here — they broadcast to NotificationButtonReceiver instead.
     */
    private fun handleNotificationIntent(intent: Intent, isLaunch: Boolean = false) {
        val action = intent.action ?: return
        val isTap = action == Definitions.SELECT_NOTIFICATION
        val isButton = action.startsWith(Definitions.NOTIFICATION_BUTTON_ACTION_PREFIX)
        if (!isTap && !isButton) return

        val builder = NotificationBuilder.getNewBuilder()
        val model = builder.notificationModel(intent) ?: return
        var content = builder.contentMap(model)

        val buttonKey =
            if (isButton) intent.getStringExtra(Definitions.NOTIFICATION_BUTTON_KEY_PRESSED) ?: ""
            else ""
        val button = builder.findButton(model, buttonKey)

        if (isButton) {
            // Carry the pressed key + any typed reply back to Dart.
            content = content + (Definitions.NOTIFICATION_BUTTON_KEY_PRESSED to buttonKey)
            RemoteInput.getResultsFromIntent(intent)
                ?.getCharSequence(Definitions.NOTIFICATION_BUTTON_KEY_INPUT)
                ?.let {
                    content = content + (Definitions.NOTIFICATION_BUTTON_KEY_INPUT to it.toString())
                }
            if (builder.shouldButtonAutoDismiss(button)) {
                CancelInterceptorRegistry.onActionDismiss(appContext, content)
                builder.readId(content)?.let { core.dismiss(it) }
            }
        }

        if (isTap && builder.shouldAutoDismiss(content)) {
            CancelInterceptorRegistry.onActionDismiss(appContext, content)
        }

        val isDismiss =
            if (isButton) builder.buttonActionType(button) == ActionType.DismissAction
            else builder.isDismissAction(content)

        if (isDismiss) {
            // A notification-level DismissAction tap also removes the notification
            // (button dismissals were already handled by the auto-dismiss above).
            if (!isButton) builder.readId(content)?.let { core.dismiss(it) }
            AwesomeEventsReceiver.notifyAwesomeEvent(
                Definitions.EVENT_NOTIFICATION_DISMISSED,
                builder.registerDismissedEvent(content, AppLifeCycle.current(appContext))
            )
        } else {
            val actionType = if (isButton) builder.buttonActionType(button) else ActionType.Default
            // A cold start from a notification tap is the initial action: capture it
            // (terminated lifecycle) so getInitialAction() can return it. Otherwise
            // 0.12.1: the app's lifecycle when the tap arrives (Background when it
            // brings the app back, as the activity hasn't resumed yet).
            val lifeCycle =
                if (isLaunch) NotificationLifeCycle.Terminated else AppLifeCycle.current(appContext)
            val actionEvent = builder.registerActionEvent(content, lifeCycle, actionType)
            if (isLaunch) initialAction = actionEvent
            AwesomeEventsReceiver.notifyAwesomeEvent(
                Definitions.EVENT_DEFAULT_ACTION,
                actionEvent
            )
        }
        // Consume so it is not re-emitted on the next attach / config change.
        intent.removeExtra(Definitions.NOTIFICATION_JSON)
        intent.removeExtra(Definitions.NOTIFICATION_BUTTON_KEY_PRESSED)
        intent.action = null
    }

    // MARK: - ActivityAware

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        watchForeground(binding.activity)
        binding.addRequestPermissionsResultListener(this)
        binding.addOnNewIntentListener(this)
        // Cold start: the app may have been launched by tapping a notification.
        activity?.intent?.let { handleNotificationIntent(it, isLaunch = true) }
    }

    override fun onDetachedFromActivityForConfigChanges() {
        watchForeground(null)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        watchForeground(binding.activity)
        binding.addRequestPermissionsResultListener(this)
        binding.addOnNewIntentListener(this)
    }

    override fun onDetachedFromActivity() {
        watchForeground(null)
    }
}
