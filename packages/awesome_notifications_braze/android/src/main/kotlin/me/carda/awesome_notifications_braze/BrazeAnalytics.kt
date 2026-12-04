package me.carda.awesome_notifications_braze

import android.content.Context
import android.os.Bundle
import android.util.Log
import com.braze.BrazeInternal
import com.braze.models.push.BrazeNotificationPayload
import com.braze.push.BrazeNotificationUtils
import java.util.concurrent.TimeUnit
import kotlin.random.Random

/** What Braze is told about the pushes the core shows. */
fun interface BrazeAnalytics {
    /** A push the core showed: what the Braze SDK does after showing one itself. */
    fun onDisplayed(payload: BrazeNotificationPayload)

    /** The Braze SDK itself. */
    class Default(private val context: Context) : BrazeAnalytics {

        /**
         * The steps of the SDK's `BrazePushReceiver` after posting a push: the
         * received broadcast and push event (braze_plugin's push event stream),
         * then the delivery event and the campaign log (its
         * `logNotificationMetadata`, through `BrazeInternal` as the SDK does).
         */
        override fun onDisplayed(payload: BrazeNotificationPayload) = guarded {
            BrazeNotificationUtils.sendPushMessageReceivedBroadcast(
                context, payload.notificationExtras ?: Bundle(), payload)
            val campaignId = payload.campaignId ?: return@guarded
            if (payload.isPushDeliveryEnabled) {
                val min = payload.flushMinMinutes.coerceAtLeast(0)
                val max = payload.flushMaxMinutes.coerceAtLeast(min)
                val minMillis = TimeUnit.MINUTES.toMillis(min)
                val wait = if (max > min) Random.nextLong(minMillis, TimeUnit.MINUTES.toMillis(max)) else minMillis
                BrazeInternal.logPushDelivery(context, campaignId, wait)
            }
            BrazeInternal.logPushCampaign(context, campaignId)
        }

        /** Braze's errors never reach the push (or the app). */
        private fun guarded(work: () -> Unit) {
            try {
                work()
            } catch (error: Throwable) {
                Log.w(BrazeDefinitions.TAG, "Braze could not be told about a push: $error")
            }
        }
    }
}
