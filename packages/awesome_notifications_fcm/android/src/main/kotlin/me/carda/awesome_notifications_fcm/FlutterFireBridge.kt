package me.carda.awesome_notifications_fcm

import android.content.Context
import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * firebase_messaging (FlutterFire) in the same app, reached through its public
 * classes when they are there (nothing happens without them).
 *
 * Firebase starts one messaging service: [AwnFcmService] wins (its intent
 * filter has a higher priority), so FlutterFire's own service never runs. The
 * bridge hands FlutterFire what that service would have received (tokens and
 * the installation's registration), and keeps the data pushes this plugin
 * displays where FlutterFire looks for the push a tap opened (the tap's intent
 * carries the push's message id, see [FcmPushExtras]).
 */
internal object FlutterFireBridge {
    private const val TAG = "AwnFcmFlutterFire"
    private const val PACKAGE = "io.flutter.plugins.firebase.messaging"

    // Settable for tests.
    internal var serviceClassName = "$PACKAGE.FlutterFirebaseMessagingService"
    internal var storeClassName = "$PACKAGE.FlutterFirebaseMessagingStore"
    internal var contextHolderClassName = "$PACKAGE.ContextHolder"

    private var service: FirebaseMessagingService? = null

    /** Whether firebase_messaging is in the app. */
    val isPresent: Boolean get() = findClass(serviceClassName) != null

    /** FlutterFire's messaging service, which only hands these on to its Dart side. */
    @Synchronized
    private fun service(): FirebaseMessagingService? {
        service?.let { return it }
        val created = try {
            findClass(serviceClassName)?.getDeclaredConstructor()?.newInstance()
                as? FirebaseMessagingService
        } catch (e: Exception) {
            Log.w(TAG, "firebase_messaging's service could not be created", e)
            null
        }
        service = created
        return created
    }

    fun onNewToken(token: String) = deliver { it.onNewToken(token) }

    fun onRegistered(installationId: String) = deliver { it.onRegistered(installationId) }

    fun onUnregistered(installationId: String) = deliver { it.onUnregistered(installationId) }

    private fun deliver(call: (FirebaseMessagingService) -> Unit) {
        val target = service() ?: return
        try {
            call(target)
        } catch (e: Exception) {
            Log.w(TAG, "firebase_messaging did not take the callback", e)
        }
    }

    /**
     * Keeps [message] where firebase_messaging finds the push a tap opened.
     * Its receiver already keeps the ones with a notification block; a data
     * message this plugin displays is kept here.
     */
    fun keepForTap(context: Context, message: RemoteMessage) {
        if (message.notification != null || message.messageId == null) return
        try {
            val holder = findClass(contextHolderClassName) ?: return
            if (holder.getMethod("getApplicationContext").invoke(null) == null) {
                holder.getMethod("setApplicationContext", Context::class.java)
                    .invoke(null, context.applicationContext)
            }
            val storeClass = findClass(storeClassName) ?: return
            val store = storeClass.getMethod("getInstance").invoke(null)
            storeClass.getMethod("storeFirebaseMessage", RemoteMessage::class.java)
                .invoke(store, message)
        } catch (e: Exception) {
            Log.w(TAG, "firebase_messaging could not keep the push", e)
        }
    }

    private fun findClass(name: String): Class<*>? = try {
        Class.forName(name)
    } catch (e: ClassNotFoundException) {
        null
    } catch (e: LinkageError) {
        null
    }

    /** Test-only: forgets the created service. */
    internal fun resetForTest() {
        service = null
    }
}
