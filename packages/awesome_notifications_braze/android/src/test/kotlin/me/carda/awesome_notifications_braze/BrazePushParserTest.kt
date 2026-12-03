package me.carda.awesome_notifications_braze

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Braze push format (Braze Android SDK 45 `Constants`) mapped to the core's model. */
class BrazePushParserTest {

    private val parser = BrazePushParser()
    private val push = mapOf("_ab" to "true", "t" to "Title", "a" to "Body", "cid" to "campaign-1")

    @Suppress("UNCHECKED_CAST")
    private fun Map<String, Any?>.content() = this["content"] as Map<String, Any?>

    @Suppress("UNCHECKED_CAST")
    private fun Map<String, Any?>.buttons() = this["actionButtons"] as List<Map<String, Any?>>

    @Suppress("UNCHECKED_CAST")
    private fun Map<String, Any?>.payload() = content()["payload"] as Map<String, String?>

    @Test fun `only Braze pushes the core can show are supported`() {
        assertTrue(parser.isSupported(push))
        assertTrue(parser.isSupported(push + ("_ab" to "TRUE")))
        assertFalse(parser.isSupported(push - "_ab"))
        assertFalse(parser.isSupported(push + ("ab_c" to "true")))
        assertFalse(parser.isSupported(push + ("ab_cp" to "true")))
    }

    @Test fun `the notification id is n, else Braze's hash of title and body`() {
        assertEquals(42, parser.notificationId(push + ("n" to " 42 ")))
        assertEquals("TitleBody".hashCode() and Int.MAX_VALUE, parser.notificationId(push))
        assertEquals("".hashCode(), parser.notificationId(mapOf("n" to "x")))
    }

    @Test fun `the requested channel, unless it is Braze's default`() {
        assertEquals("news", parser.requestedChannel(push + ("ab_nc" to "news")))
        assertNull(parser.requestedChannel(push + ("ab_nc" to "com_appboy_default_notification_channel")))
        assertNull(parser.requestedChannel(push + ("ab_nc" to " ")))
        assertNull(parser.requestedChannel(push))
    }

    @Test fun `the channel of the awesome sections`() {
        assertEquals("promo", parser.sectionChannel(mapOf("content" to """{"channelKey":"promo"}""")))
        assertEquals("promo", parser.sectionChannel(mapOf("content.channelKey" to "promo")))
        assertNull(parser.sectionChannel(mapOf("other" to "x")))
    }

    @Test fun `a plain push - title, body, expanded text, payload`() {
        val model = parser.toModel(push, mapOf("coupon" to "XYZ"), "push")
        val content = model.content()
        assertEquals("TitleBody".hashCode() and Int.MAX_VALUE, content["id"])
        assertEquals("push", content["channelKey"])
        assertEquals("Title", content["title"])
        assertEquals("Body", content["body"])
        assertEquals("BigText", content["notificationLayout"])
        assertEquals(mapOf("coupon" to "XYZ", "_ab" to "true", "cid" to "campaign-1"), model.payload())
        assertFalse(model.containsKey("actionButtons"))
    }

    @Test fun `every mapped Braze field`() {
        val raw = push + mapOf(
            "s" to "Summary", "ab_li" to "https://x/icon.png", "ac" to "4294901760", "ab_bc" to "3",
            "nd" to "5500", "ab_vs" to "-1", "ab_iu" to "https://x/image.png", "uri" to "app://deal",
            "ab_use_webview" to "false", "ab_nc" to "news"
        )
        val content = parser.toModel(raw, emptyMap(), null).content()
        assertFalse(content.containsKey("channelKey"))
        assertEquals("Summary", content["summary"])
        assertEquals("https://x/icon.png", content["largeIcon"])
        assertEquals(4294901760L.toInt(), content["color"])
        assertEquals(3, content["badge"])
        assertEquals(5, content["timeoutAfter"])
        assertEquals("Secret", content["privacy"])
        assertEquals("https://x/image.png", content["bigPicture"])
        assertEquals("BigPicture", content["notificationLayout"])
        @Suppress("UNCHECKED_CAST")
        val payload = content["payload"] as Map<String, String?>
        assertEquals("app://deal", payload["uri"])
        assertEquals("false", payload["ab_use_webview"])
        assertFalse(payload.containsKey("ab_nc"))
    }

    @Test fun `privacy values and invalid numbers`() {
        fun privacy(value: String) = parser.toModel(push + ("ab_vs" to value), emptyMap(), "c").content()["privacy"]
        assertEquals("Private", privacy("0"))
        assertEquals("Public", privacy("1"))
        assertNull(privacy("7"))
        val content = parser.toModel(
            push + mapOf("ac" to "red", "ab_bc" to "x", "nd" to "900", "t" to " ", "s" to ""), emptyMap(), "c"
        ).content()
        assertFalse(content.containsKey("color"))
        assertFalse(content.containsKey("badge"))
        assertFalse(content.containsKey("timeoutAfter"))
        assertFalse(content.containsKey("title"))
        assertFalse(content.containsKey("summary"))
        assertEquals(null, parser.toModel(push + ("nd" to "y"), emptyMap(), "c").content()["timeoutAfter"])
    }

    @Test fun `the image in the key-value pairs (legacy key)`() {
        val model = parser.toModel(push, mapOf("appboy_image_url" to "https://x/legacy.png"), "c")
        assertEquals("https://x/legacy.png", model.content()["bigPicture"])
        assertFalse(model.payload().containsKey("appboy_image_url"))
    }

    @Test fun `Braze's buttons, keyed by their Braze id`() {
        val raw = push + mapOf(
            "ab_a0_t" to "Open", "ab_a0_a" to "ab_open", "ab_a0_id" to "open-id",
            "ab_a1_t" to "Close", "ab_a1_a" to "ab_none",
            "ab_a2_t" to " ", "ab_a2_a" to "ab_uri",
            "ab_android" to "not a button"
        )
        val model = parser.toModel(raw, emptyMap(), "c")
        val buttons = model.buttons()
        assertEquals(2, buttons.size)
        assertEquals(mapOf("key" to "open-id", "label" to "Open", "actionType" to "Default", "autoDismissible" to true), buttons[0])
        assertEquals("braze_button_1", buttons[1]["key"])
        assertEquals("SilentAction", buttons[1]["actionType"])
        val payload = model.payload()
        assertEquals("open-id", payload["ab_a0_id"])
        assertEquals("ab_none", payload["ab_a1_a"])
        assertFalse(payload.containsKey("ab_android"))
    }

    @Test fun `structured awesome sections take priority`() {
        val extras = mapOf(
            "content" to """{"id":"7","title":"Awesome","payload":{"extra":"1"}}""",
            "actionButtons" to """[{"key":"OK","label":"Ok"}]""",
            "schedule" to """{"interval":60}""",
            "localizations" to "not json",
            "Android" to """{"content":{"color":255}}""",
            "iOS" to """{"content":{"color":1}}""",
            "plain" to "value"
        )
        val model = parser.toModel(push + ("ab_a0_t" to "Braze"), extras, "c")
        val content = model.content()
        assertEquals(7, content["id"])
        assertEquals("Awesome", content["title"])
        assertEquals("Body", content["body"])
        assertEquals(255, content["color"])
        assertEquals(listOf(mapOf("key" to "OK", "label" to "Ok")), model["actionButtons"])
        assertEquals(mapOf("interval" to 60), model["schedule"])
        assertFalse(model.containsKey("localizations"))
        assertFalse(model.containsKey("Android"))
        assertFalse(model.containsKey("iOS"))
        assertEquals("1", model.payload()["extra"])
        assertEquals("value", model.payload()["plain"])
        assertFalse(model.payload().containsKey("content"))
    }

    @Test fun `flattened awesome sections`() {
        val extras = mapOf(
            "content.title" to "Flat", "content.id" to "9", "content.wakeUpScreen" to "true",
            "actionButtons.0.key" to "A", "actionButtons.0.label" to "a"
        )
        val model = parser.toModel(push, extras, "c")
        assertEquals("Flat", model.content()["title"])
        assertEquals(9, model.content()["id"])
        assertEquals(true, model.content()["wakeUpScreen"])
        assertEquals(listOf(mapOf("key" to "A", "label" to "a")), model["actionButtons"])
    }

    @Test fun `an invalid or missing id in the sections keeps the Braze one`() {
        val id = parser.notificationId(push)
        assertEquals(id, parser.toModel(push, mapOf("content.id" to "abc"), "c").content()["id"])
        assertEquals(id, parser.toModel(push, mapOf("content" to """{"id":null}"""), "c").content()["id"])
        assertEquals(3, parser.toModel(push, mapOf("content" to """{"id":3.0}"""), "c").content()["id"])
    }

    @Test fun `deep merge and button keys`() {
        assertEquals(
            mapOf("a" to mapOf("b" to 1, "c" to 2), "d" to 3),
            BrazePushParser.deepMerge(mapOf("a" to mapOf("b" to 1), "d" to 0), mapOf("a" to mapOf("c" to 2), "d" to 3))
        )
        assertEquals("x", BrazePushParser.buttonKey(mapOf("ab_a0_id" to "x"), 0))
        assertEquals("braze_button_0", BrazePushParser.buttonKey(mapOf("ab_a0_id" to ""), 0))
    }
}
