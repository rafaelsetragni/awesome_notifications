package me.carda.awesome_notifications_braze

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import com.braze.Braze
import me.carda.android_awn_core.NotificationBuilderRegistry

/**
 * Installs the notification factory when the process starts (providers start
 * before the Application), so the pushes that start a terminated app are
 * shown by the core too. It holds no data.
 */
class AwnBrazeInitProvider : ContentProvider() {

    override fun onCreate(): Boolean {
        install()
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

    companion object {
        val factory by lazy { AwnBrazeNotificationFactory() }
        private var decoratorRegistered = false

        /**
         * Makes the core show Braze's pushes (unless the app set a factory of
         * its own), and Braze see the actions on them.
         */
        @Synchronized
        fun install() {
            if (Braze.customBrazeNotificationFactory == null) {
                Braze.customBrazeNotificationFactory = factory
            }
            if (!decoratorRegistered) {
                decoratorRegistered = true
                NotificationBuilderRegistry.register(BrazeTapDecorator.PRIORITY) { BrazeTapDecorator(it) }
            }
        }
    }
}
