package me.carda.awesome_notifications_fcm.fakeflutterfire

import android.content.Context
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Stand-ins for firebase_messaging's public classes (same members), which the
 * plugin reaches by name: FlutterFirebaseMessagingService, ContextHolder and
 * FlutterFirebaseMessagingStore.
 */
class FakeMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) { calls.add("token:$token") }
    override fun onRegistered(installationId: String) { calls.add("registered:$installationId") }
    override fun onUnregistered(installationId: String) { calls.add("unregistered:$installationId") }

    companion object {
        val calls = mutableListOf<String>()
    }
}

class FakeThrowingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = throw IllegalStateException("no")
}

/** A service class that can't be created (no public no-arg constructor). */
class FakeUncreatableService private constructor() : FirebaseMessagingService()

object FakeContextHolder {
    var context: Context? = null

    @JvmStatic fun getApplicationContext(): Context? = context
    @JvmStatic fun setApplicationContext(context: Context) { this.context = context }
}

class FakeStore {
    fun storeFirebaseMessage(message: RemoteMessage) { stored.add(message.messageId!!) }

    companion object {
        val stored = mutableListOf<String>()
        private val instance = FakeStore()
        @JvmStatic fun getInstance(): FakeStore = instance
    }
}
