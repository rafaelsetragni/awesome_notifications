package me.carda.awesome_notifications.core.services

import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.IBinder
import android.util.Log
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.AwesomeEventsReceiver
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.JsonUtils
import me.carda.android_awn_core.NotificationBuilder
import me.carda.awesome_notifications_foreground_service.ForegroundRequest
import me.carda.awesome_notifications_foreground_service.ForegroundServiceType
import me.carda.awesome_notifications_foreground_service.ForegroundStartMode
import me.carda.awesome_notifications_foreground_service.ForegroundStarter

/**
 * The foreground service (0.12.1 `ForegroundService`, same class name: the app's
 * manifest may declare it). Everything runs on the main thread.
 */
class ForegroundService : Service() {

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val id = intent?.getIntExtra(EXTRA_ID, NO_ID) ?: NO_ID
        val request = requests.remove(id)
        if (request != null) return show(request)

        // The system restarted the service after ending the app: only a
        // redelivered intent says what to show.
        val started = intent?.let { restore(it) } ?: false
        if (started) return ForegroundStartMode.redeliverIntent.android
        if (services.values.none { it === this }) stopSelf(startId)
        return START_NOT_STICKY
    }

    private fun show(request: ForegroundRequest): Int {
        try {
            goForeground(this, request)
        } catch (e: Exception) {
            // A type missing in the manifest, its permission not granted…
            services.remove(request.id)
            stopSelf()
            request.answer(ForegroundStarter.unexpected(e))
            return START_NOT_STICKY
        }
        services[request.id] = this
        emitShown(request)
        request.answer(null)
        return request.startMode.android
    }

    private fun emitShown(request: ForegroundRequest) {
        val builder = NotificationBuilder.getNewBuilder()
        val content = builder.contentMap(request.model)
        val lifeCycle = AppLifeCycle.current(this)
        AwesomeEventsReceiver.notifyAwesomeEvent(
            Definitions.EVENT_NOTIFICATION_CREATED,
            builder.registerCreatedEvent(content, lifeCycle), applicationContext)
        AwesomeEventsReceiver.notifyAwesomeEvent(
            Definitions.EVENT_NOTIFICATION_DISPLAYED,
            builder.registerDisplayedEvent(content, lifeCycle), applicationContext)
    }

    /** Shows again the notification of a redelivered [intent]; false when it has none. */
    private fun restore(intent: Intent): Boolean {
        val json = intent.getStringExtra(EXTRA_MODEL) ?: return false
        val type = ForegroundServiceType.from(intent.getStringExtra(EXTRA_TYPE)) ?: return false
        val model = try {
            JsonUtils.getInstance().fromJson(json)
        } catch (_: Exception) {
            return false
        }
        ForegroundStarter(applicationContext).start(
            model, ForegroundStartMode.redeliverIntent, type
        ) { failure -> if (failure != null) stopSelf() }
        return true
    }

    /** Android 14+: a shortService ended its time (about 3 minutes). */
    override fun onTimeout(startId: Int) = timedOut(startId)

    /** Android 15+: a dataSync or mediaProcessing service ended its time (6 hours). */
    override fun onTimeout(startId: Int, fgsType: Int) = timedOut(startId)

    private fun timedOut(startId: Int) {
        Log.w(TAG, "Foreground service timed out (startId: $startId), stopping...")
        stopSelf(startId)
    }

    override fun onDestroy() {
        services.values.removeAll { it === this }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val TAG = "ForegroundService"
        private const val NO_ID = -1

        /** 0.12.1 `AWESOME_FOREGROUND_ID`. */
        private const val EXTRA_ID =
            "me.carda.awesome_notifications.notifications.system.services.ForegroundService\$StartParameter"
        private const val EXTRA_MODEL = "awn.foreground.model"
        private const val EXTRA_TYPE = "awn.foreground.type"

        /** The running service of each notification id. */
        private val services = HashMap<Int, ForegroundService>()

        /** The requests the system hasn't delivered yet. */
        private val requests = HashMap<Int, ForegroundRequest>()

        /** Shows the notification; the system refuses it by throwing (replaceable by the tests). */
        internal var goForeground: (Service, ForegroundRequest) -> Unit = ::startForeground

        private fun startForeground(service: Service, request: ForegroundRequest) {
            val type = request.serviceType
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && type != ForegroundServiceType.none) {
                service.startForeground(request.id, request.notification, type.android)
            } else {
                service.startForeground(request.id, request.notification)
            }
        }

        internal fun start(context: Context, request: ForegroundRequest) {
            val intent = Intent(context, ForegroundService::class.java).putExtra(EXTRA_ID, request.id)
            if (request.startMode == ForegroundStartMode.redeliverIntent) {
                intent.putExtra(EXTRA_MODEL, JsonUtils.getInstance().toJson(request.model))
                    .putExtra(EXTRA_TYPE, request.serviceType.name)
            }
            requests[request.id] = request
            try {
                startService(context, intent)
            } catch (e: Exception) {
                // Android 12+: not allowed from the background.
                requests.remove(request.id)
                request.answer(ForegroundStarter.unexpected(e))
            }
        }

        /**
         * `startForegroundService` gives the service a few seconds to show its
         * notification and ends the app when the system refuses it (a type or a
         * permission missing). `startService` has no such limit, so it comes
         * first; the system only refuses it from the background.
         */
        private fun startService(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                context.startService(intent)
                return
            }
            try {
                context.startService(intent)
            } catch (_: IllegalStateException) {
                context.startForegroundService(intent)
            }
        }

        /** Whether the app's manifest declares the [type] of the service (Android 10+). */
        internal fun declares(context: Context, type: ForegroundServiceType): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || type.android <= 0) return true
            return try {
                val declared = context.packageManager.getServiceInfo(
                    ComponentName(context, ForegroundService::class.java), 0).foregroundServiceType
                declared and type.android == type.android
            } catch (_: PackageManager.NameNotFoundException) {
                true // The system tells what is missing.
            }
        }

        /** Whether a service shows the notification [notificationId]. */
        fun serviceIsRunning(notificationId: Int): Boolean = services.containsKey(notificationId)

        /** Stops the service of [notificationId]; nothing when there is none. */
        fun stop(notificationId: Int) {
            services.remove(notificationId)?.stopSelf()
        }
    }
}
