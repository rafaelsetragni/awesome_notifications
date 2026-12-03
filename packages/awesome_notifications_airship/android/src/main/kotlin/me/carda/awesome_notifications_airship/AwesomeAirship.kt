package me.carda.awesome_notifications_airship

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import com.urbanairship.android.framework.proxy.AirshipPluginExtender
import me.carda.android_awn_core.CancelInterceptorRegistry

/**
 * Installs this package into Airship. [AwnAirshipPluginExtender] calls it once
 * Airship is ready; an app with its own `AirshipPluginExtender` calls
 * [install] from its `onAirshipReady`.
 */
object AwesomeAirship {

    @Volatile
    private var reporter: AirshipResponseReporter? = null

    /** Makes the core show Airship's pushes, and Airship see their responses. */
    @JvmStatic
    @JvmOverloads
    fun install(context: Context, sdk: AirshipSdk = AirshipSdk.Default) {
        startReporting(context, sdk)
        sdk.setNotificationProvider(AwnAirshipNotificationProvider.create(context, sdk))
    }

    /** Whether Airship shows its pushes through the core now. */
    @JvmStatic
    @JvmOverloads
    fun isActive(sdk: AirshipSdk = AirshipSdk.Default): Boolean =
        sdk.isReady() && sdk.notificationProvider() is AwnAirshipNotificationProvider

    /**
     * Reports the user's responses to the core's notifications of Airship
     * pushes (once per process: at its start, see [AwnAirshipInitializer]).
     */
    @Synchronized
    @JvmStatic
    @JvmOverloads
    fun startReporting(context: Context, sdk: AirshipSdk = AirshipSdk.Default) {
        if (reporter != null) return
        reporter = AirshipResponseReporter(context.applicationContext, sdk).also {
            CancelInterceptorRegistry.register(it)
        }
    }

    /** Forgets the reporter (tests share one process). */
    @Synchronized
    internal fun resetForTest() {
        reporter?.let { CancelInterceptorRegistry.unregister(it) }
        reporter = null
    }
}

/**
 * The extender airship_flutter's autopilot creates (declared in this package's
 * manifest): runs when Airship is ready, in every app state, before Airship
 * handles a push.
 */
class AwnAirshipPluginExtender : AirshipPluginExtender {
    override fun onAirshipReady(context: Context) = AwesomeAirship.install(context)
}

/**
 * Starts reporting the responses at the process start: a tap may launch the
 * app (or a button may wake it) before Airship or Flutter start.
 */
class AwnAirshipInitializer : ContentProvider() {
    override fun onCreate(): Boolean {
        context?.let { AwesomeAirship.startReporting(it) }
        return true
    }

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?
    ): Cursor? = null

    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(
        uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?
    ): Int = 0
}
