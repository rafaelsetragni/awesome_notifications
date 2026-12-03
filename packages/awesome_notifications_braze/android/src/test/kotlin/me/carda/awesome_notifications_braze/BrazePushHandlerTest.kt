package me.carda.awesome_notifications_braze

import me.carda.android_awn_core.NotificationBuilder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BrazePushHandlerTest {

    private val push = mapOf("_ab" to "true", "t" to "Title", "a" to "Body", "n" to "5")
    private val posted = mutableListOf<Map<String, Any?>>()
    private var answer: Boolean? = true
    private var default: String? = "default"
    private var first: String? = "first"
    private val existing = mutableSetOf("default", "first", "news", "promo")

    private val handler = BrazePushHandler(
        BrazePushParser(), { default }, { it in existing }, { first },
        NotificationPoster { posted.add(it); answer }
    )

    @Suppress("UNCHECKED_CAST")
    private fun channelPosted() = (posted.single()["content"] as Map<String, Any?>)["channelKey"]

    @Test fun `the core shows a supported push`() {
        val ids = mutableListOf<Int>()
        assertEquals(BrazePushHandler.Outcome.Shown, handler.handle(push, emptyMap()) { ids.add(it) })
        assertEquals(listOf(5), ids)
        assertEquals("default", channelPosted())
        // The push's own keys go with it, for the notification and its tap.
        assertEquals(push, posted.single()[NotificationBuilder.PUSH_EXTRAS])
    }

    @Test fun `push stories stay with Braze`() {
        assertEquals(BrazePushHandler.Outcome.ShownByBraze, handler.handle(push + ("ab_c" to "1"), emptyMap()))
        assertTrue(posted.isEmpty())
    }

    @Test fun `without any channel Braze shows it`() {
        existing.clear()
        assertEquals(BrazePushHandler.Outcome.ShownByBraze, handler.handle(push, emptyMap()))
        assertTrue(posted.isEmpty())
    }

    @Test fun `refused or unanswered - not shown`() {
        answer = false
        assertEquals(BrazePushHandler.Outcome.NotShown, handler.handle(push, emptyMap()))
        answer = null
        assertEquals(BrazePushHandler.Outcome.NotShown, handler.handle(push, emptyMap()))
    }

    @Test fun `channel order - sections, Braze's, default, first`() {
        assertEquals("promo", handler.channelOf(push + ("ab_nc" to "news"), mapOf("content.channelKey" to "promo")))
        assertEquals("news", handler.channelOf(push + ("ab_nc" to "news"), mapOf("content.channelKey" to "gone")))
        assertEquals("default", handler.channelOf(push + ("ab_nc" to "gone"), emptyMap()))
        default = null
        assertEquals("first", handler.channelOf(push, emptyMap()))
        default = " "
        first = null
        assertNull(handler.channelOf(push, emptyMap()))
    }
}
