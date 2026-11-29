package me.carda.android_awn_core

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * Flutter-free notification engine for Android.
 *
 * Intentionally free of any Flutter dependency so it can be shared by the Flutter
 * plugin (app side) and background/headless entry points later. Delegates
 * building/payload-injection/event-stamping to `NotificationBuilder` and
 * broadcasts lifecycle events through `AwesomeEventsReceiver`.
 *
 * The [executor] runs the build off the main thread (image loading does I/O); it
 * is injectable so tests can drive `createNotification` synchronously.
 */
class AwesomeNotifications(
    private val context: Context,
    private val executor: Executor = Executors.newSingleThreadExecutor()
) {

    // For event stamping / content extraction. The build itself goes through the
    // decorator chain composed by NotificationBuilderRegistry (see createNotification).
    private val builder = NotificationBuilder.getNewBuilder()

    private val mainHandler = Handler(Looper.getMainLooper())

    // MARK: - Initialization

    /**
     * 0.12 `initialize`: stores the [defaultIcon] (the small icon of every
     * notification without its own; null clears it), sets the channel groups
     * and then the channels (so a channel can join its group).
     */
    fun initialize(
        channelList: List<Map<String, Any?>>,
        defaultIcon: String? = null,
        channelGroups: List<Map<String, Any?>> = emptyList()
    ) {
        DefaultsManager.setDefaultIcon(context, defaultIcon)
        channelGroups.forEach { ChannelManager.setChannelGroup(context, it) }
        channelList.forEach { setChannel(it) }
    }

    /**
     * Keeps the channel and creates its Android channel (sound with its
     * `defaultRingtoneType`, critical alerts' DnD bypass — see [ChannelManager]).
     */
    fun setChannel(channelData: Map<String, Any?>) {
        ChannelManager.setChannel(context, channelData)
    }

    /** 0.12.1 `removeChannel`. */
    fun removeChannel(channelKey: String): Boolean = ChannelManager.removeChannel(context, channelKey)

    /**
     * 0.12.1 `getDrawableData`: the resource's image as PNG, decoded off the
     * main thread and answered on it.
     */
    fun getDrawableData(
        reference: String,
        onError: (code: String, message: String, details: String) -> Unit,
        callback: (ByteArray) -> Unit
    ) {
        executor.execute {
            val bytes = BitmapUtils.getInstance().getResourcePng(context, reference)
            mainHandler.post {
                if (bytes != null) callback(bytes)
                else onError(
                    Definitions.CODE_BACKGROUND_EXECUTION_EXCEPTION,
                    "File '$reference' not found or invalid",
                    "${Definitions.DETAILED_INVALID_ARGUMENTS}.bitmap.reference")
            }
        }
    }

    // MARK: - Permissions

    /** 0.12.1 `arePermissionsAllowed`: the [permissions] allowed now. */
    fun checkPermissions(channelKey: String?, permissions: List<String>): List<String> =
        PermissionManager.arePermissionsAllowed(context, channelKey, permissions)

    /** 0.12.1 `shouldShowRationale`: the [permissions] the user must be asked for again. */
    fun shouldShowRationale(channelKey: String?, permissions: List<String>): List<String> =
        PermissionManager.shouldShowRationale(context, channelKey, ArrayList(permissions))

    fun isNotificationAllowed(): Boolean =
        NotificationManagerCompat.from(context).areNotificationsEnabled()

    /**
     * 0.12.1 `getPermissionStatuses`: each permission's status, for the app or
     * for [channelKey]. See [PermissionManager.getPermissionStatuses].
     *
     * @throws AwesomeNotificationsException when [channelKey] does not exist.
     */
    fun getPermissionStatuses(channelKey: String?, permissions: List<String>): Map<String, String> =
        PermissionManager.getPermissionStatuses(context, channelKey, permissions)

    // MARK: - Create / display

    /**
     * Builds and posts a notification from a serialized `NotificationModel`. Runs
     * on a background thread (image loading does I/O) and reports the result on
     * the main thread. When a decorator rejects the model ([BuildOutcome.Failed])
     * [onError] is called instead of [callback] (or [callback] with false when no
     * [onError] is given).
     */
    fun createNotification(
        rawNotification: Map<String, Any?>,
        onError: ((code: String, message: String, details: String?) -> Unit)? = null,
        callback: (Boolean) -> Unit
    ) {
        executor.execute {
            val model = withChannelGroupKey(rawNotification)
            var failure: BuildOutcome.Failed? = null
            val created = try {
                // Run the builder decorator chain (localization transforms the
                // model, scheduling may take over delivery, …). In the bare core
                // this is just the base builder, which posts immediately.
                when (val outcome = NotificationValidator.failureOf(context, model)
                    ?: NotificationBuilderRegistry.makeBuilder().build(context, model)) {
                    is BuildOutcome.Post -> {
                        NotificationManagerCompat.from(context)
                            .notify(outcome.id, outcome.notification)
                        val content = builder.contentMap(outcome.model)
                        val lifeCycle = AppLifeCycle.current(context)
                        AwesomeEventsReceiver.notifyAwesomeEvent(
                            Definitions.EVENT_NOTIFICATION_CREATED,
                            builder.registerCreatedEvent(content, lifeCycle),
                            context
                        )
                        AwesomeEventsReceiver.notifyAwesomeEvent(
                            Definitions.EVENT_NOTIFICATION_DISPLAYED,
                            builder.registerDisplayedEvent(content, lifeCycle),
                            context
                        )
                        true
                    }
                    is BuildOutcome.Hidden -> {
                        val content = builder.contentMap(outcome.model)
                        val lifeCycle = AppLifeCycle.current(context)
                        AwesomeEventsReceiver.notifyAwesomeEvent(
                            Definitions.EVENT_NOTIFICATION_CREATED,
                            builder.registerCreatedEvent(content, lifeCycle),
                            context
                        )
                        if (outcome.displayed) {
                            AwesomeEventsReceiver.notifyAwesomeEvent(
                                Definitions.EVENT_NOTIFICATION_DISPLAYED,
                                builder.registerDisplayedEvent(content, lifeCycle),
                                context
                            )
                        }
                        true
                    }
                    // A decorator took over delivery (e.g. scheduled it for later).
                    BuildOutcome.Handled -> true
                    // ...and answers the create call itself.
                    is BuildOutcome.Answered -> outcome.created
                    is BuildOutcome.Failed -> {
                        failure = outcome
                        false
                    }
                    BuildOutcome.Invalid -> false
                }
            } catch (_: SecurityException) {
                // POST_NOTIFICATIONS not granted (Android 13+).
                false
            }
            val error = failure
            mainHandler.post {
                if (error != null && onError != null) onError(error.code, error.message, error.details)
                else callback(created)
            }
        }
    }

    // MARK: - Dismiss / cancel

    // dismiss* only removes the visible notification from the status bar (keeps
    // any pending scheduled creation). cancel* also notifies the registered
    // CancelInterceptors, so a decorator (e.g. scheduling) can drop its own state.

    fun dismiss(id: Int) {
        CancelInterceptorRegistry.onDismiss(context, id)
        NotificationManagerCompat.from(context).cancel(id)
    }

    fun dismissAll() {
        CancelInterceptorRegistry.onDismissAll(context)
        NotificationManagerCompat.from(context).cancelAll()
    }

    fun dismissByChannelKey(channelKey: String) {
        CancelInterceptorRegistry.onDismissByChannelKey(context, channelKey)
        cancelMatching { channelIdOf(it) == channelKey }
    }

    fun dismissByGroupKey(groupKey: String) {
        CancelInterceptorRegistry.onDismissByGroupKey(context, groupKey)
        cancelMatching { it.notification.group == groupKey }
    }

    fun cancel(id: Int) {
        CancelInterceptorRegistry.onCancel(context, id)
        dismiss(id)
    }

    fun cancelAll() {
        CancelInterceptorRegistry.onCancelAll(context)
        dismissAll()
    }

    fun cancelByChannelKey(channelKey: String) {
        CancelInterceptorRegistry.onCancelByChannelKey(context, channelKey)
        dismissByChannelKey(channelKey)
    }

    fun cancelByGroupKey(groupKey: String) {
        CancelInterceptorRegistry.onCancelByGroupKey(context, groupKey)
        dismissByGroupKey(groupKey)
    }

    // MARK: - Helpers

    /**
     * 0.12: a notification without a group key takes its channel's, so it is
     * grouped (and, for the messaging layouts, threaded) with the channel.
     */
    private fun withChannelGroupKey(model: Map<String, Any?>): Map<String, Any?> {
        val content = builder.contentMap(model)
        if (!(content[Definitions.NOTIFICATION_GROUP_KEY] as? String).isNullOrEmpty()) return model
        val channelKey = content[Definitions.NOTIFICATION_CHANNEL_KEY] as? String ?: return model
        val groupKey = ChannelManager.getChannel(channelKey)?.get(Definitions.NOTIFICATION_GROUP_KEY) as? String
        if (groupKey.isNullOrEmpty()) return model
        return model.toMutableMap().apply {
            this[Definitions.NOTIFICATION_CONTENT] =
                content.toMutableMap().apply { this[Definitions.NOTIFICATION_GROUP_KEY] = groupKey }
        }
    }

    /** Whether the app's notification [id] is shown in the status bar (0.12.1). */
    fun isActiveOnStatusBar(id: Int): Boolean =
        notificationManager().activeNotifications.any { it.id == id }

    /** The ids of the app's notifications shown in the status bar (0.12.1). */
    fun activeIdsOnStatusBar(): List<Int> =
        notificationManager().activeNotifications.map { it.id }

    private fun notificationManager(): NotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Cancels the app's active notifications matching [predicate]. */
    private fun cancelMatching(predicate: (StatusBarNotification) -> Boolean) {
        val manager = notificationManager()
        manager.activeNotifications
            .filter(predicate)
            .forEach { manager.cancel(it.id) }
    }

    private fun channelIdOf(sbn: StatusBarNotification): String? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) sbn.notification.channelId
        else null
}
