package me.carda.android_awn_core

import android.app.Notification
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Android-framework paths of [NotificationBuilder]: building a real
 * [Notification] and the decorator-chain entry point [NotificationBuilder.build]
 * (which stamps the created/displayed lifecycle on the immediate-delivery path).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class NotificationBuilderContentTest {

    private val context: Context = ApplicationProvider.getApplicationContext()
    private val builder = NotificationBuilder.getNewBuilder()

    private fun model(vararg content: Pair<String, Any?>): Map<String, Any?> =
        mapOf(Definitions.NOTIFICATION_CONTENT to mapOf(*content))

    @Test fun buildsNotificationWithTitleAndBody() {
        val notification = builder.createNotificationContent(
            context,
            model(
                Definitions.NOTIFICATION_ID to 1,
                Definitions.NOTIFICATION_CHANNEL_KEY to "ch",
                Definitions.NOTIFICATION_TITLE to "Title",
                Definitions.NOTIFICATION_BODY to "Body"
            )
        )
        assertNotNull(notification)
        // 0.12: the texts are HTML (a Spanned, not a String).
        assertEquals("Title", notification!!.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals("Body", notification.extras.getCharSequence(Notification.EXTRA_TEXT).toString())
    }

    @Test fun nullWhenIdMissing() {
        assertNull(
            builder.createNotificationContent(
                context, model(Definitions.NOTIFICATION_CHANNEL_KEY to "ch")
            )
        )
    }

    @Test fun nullWhenChannelKeyMissing() {
        assertNull(
            builder.createNotificationContent(
                context, model(Definitions.NOTIFICATION_ID to 1)
            )
        )
    }

    @Test fun buildPostsAndStampsLifecycle() {
        val outcome = builder.build(
            context,
            model(
                Definitions.NOTIFICATION_ID to 1,
                Definitions.NOTIFICATION_CHANNEL_KEY to "ch",
                Definitions.NOTIFICATION_TITLE to "T"
            )
        )
        assertTrue(outcome is BuildOutcome.Post)
        val post = outcome as BuildOutcome.Post
        assertEquals(1, post.id)
        // Immediate path bakes created + displayed into the stored model.
        val content = builder.contentMap(post.model)
        assertNotNull(content[Definitions.NOTIFICATION_CREATED_DATE])
        assertNotNull(content[Definitions.NOTIFICATION_DISPLAYED_DATE])
        assertEquals("Local", content[Definitions.NOTIFICATION_CREATED_SOURCE])
        // 0.12: no app listening (e.g. a schedule fired with the app killed).
        assertEquals("Terminated", content[Definitions.NOTIFICATION_CREATED_LIFECYCLE])
        assertEquals("Terminated", content[Definitions.NOTIFICATION_DISPLAYED_LIFECYCLE])
    }

    @Test fun buildStampsTheLifecycleOfTheListeningApp() {
        val app = object : AwesomeEventListener {
            override fun onNewAwesomeEvent(eventType: String, content: Map<String, Any?>) {}
        }
        AwesomeEventsReceiver.subscribe(app)
        try {
            val post = builder.build(context, model(
                Definitions.NOTIFICATION_ID to 2,
                Definitions.NOTIFICATION_CHANNEL_KEY to "ch",
                Definitions.NOTIFICATION_TITLE to "T"
            )) as BuildOutcome.Post
            val content = builder.contentMap(post.model)
            val expected = AppLifeCycle.current(context).name
            assertTrue(expected != "Terminated")
            assertEquals(expected, content[Definitions.NOTIFICATION_CREATED_LIFECYCLE])
            assertEquals(expected, content[Definitions.NOTIFICATION_DISPLAYED_LIFECYCLE])
        } finally {
            AwesomeEventsReceiver.unsubscribe(app)
        }
    }

    @Test fun buildInvalidWhenIdMissing() {
        val outcome = builder.build(
            context, model(Definitions.NOTIFICATION_CHANNEL_KEY to "ch")
        )
        assertEquals(BuildOutcome.Invalid, outcome)
    }

    // MARK: - Badge (0.12.1 setBadge)

    private fun show(id: Int, channel: String, badge: Any? = null) =
        builder.createNotificationContent(context, model(
            Definitions.NOTIFICATION_ID to id,
            Definitions.NOTIFICATION_CHANNEL_KEY to channel,
            Definitions.NOTIFICATION_TITLE to "T",
            Definitions.NOTIFICATION_BADGE to badge))

    private fun setChannel(key: String, showBadge: Boolean) = ChannelManager.setChannel(context, mapOf(
        Definitions.NOTIFICATION_CHANNEL_KEY to key,
        Definitions.NOTIFICATION_CHANNEL_NAME to key,
        Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE to showBadge))

    @Test fun aChannelShowingBadgesAddsOnePerNotification() {
        setChannel("badged", true)
        setChannel("plain", false)
        show(1, "badged"); show(2, "badged")
        assertEquals(2, BadgeManager.get(context))
        show(3, "plain")
        assertEquals(2, BadgeManager.get(context))
    }

    @Test fun theContentBadgeSetsTheCounter() {
        setChannel("badged", true)
        show(1, "badged", 7)
        assertEquals(7, BadgeManager.get(context))
        show(2, "badged", 0)
        assertEquals(0, BadgeManager.get(context))
    }

    @Test @Config(sdk = [25]) fun beforeAndroid8TheChannelModelDecides() {
        setChannel("badged", true)
        show(1, "badged")
        assertEquals(1, BadgeManager.get(context))
    }
}
