package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import org.unifiedpush.android.connector.INSTANCE_DEFAULT
import org.unifiedpush.android.connector.UnifiedPush
import org.unifiedpush.android.connector.data.ResolvedDistributor

/** The calls of the official connector this package makes (one registration). */
interface UnifiedPushConnector {
    fun distributors(): List<String>
    fun currentDistributor(): String?
    fun resolveDefaultDistributor(): ResolvedDistributor
    fun saveDistributor(distributor: String)

    /** @throws UnifiedPush.VapidNotValidException when [vapid] isn't a P-256 public key. */
    fun register(description: String?, vapid: String?)
    fun unregister()

    /** The connector itself. */
    class Default(private val context: Context) : UnifiedPushConnector {
        /** The app's own package is a distributor only with an embedded one. */
        override fun distributors(): List<String> =
            UnifiedPush.getDistributors(context).filter { it != context.packageName }

        override fun currentDistributor(): String? =
            UnifiedPush.getAckDistributor(context) ?: UnifiedPush.getSavedDistributor(context)

        override fun resolveDefaultDistributor(): ResolvedDistributor =
            UnifiedPush.resolveDefaultDistributor(context)

        override fun saveDistributor(distributor: String) =
            UnifiedPush.saveDistributor(context, distributor)

        override fun register(description: String?, vapid: String?) =
            UnifiedPush.register(context, INSTANCE_DEFAULT, description, vapid)

        override fun unregister() = UnifiedPush.unregister(context, INSTANCE_DEFAULT)
    }
}
