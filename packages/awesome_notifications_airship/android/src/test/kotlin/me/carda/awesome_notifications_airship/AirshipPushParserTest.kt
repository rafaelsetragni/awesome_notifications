package me.carda.awesome_notifications_airship

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Airship's push keys, as the core's model. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AirshipPushParserTest {

    private val parser = AirshipPushParser()
    private val sendId = "com.urbanairship.push.PUSH_ID"
    private val alert = "com.urbanairship.push.ALERT"

    @Suppress("UNCHECKED_CAST")
    private fun content(model: Map<String, Any?>) = model["content"] as Map<String, Any?>

    private fun build(
        data: Map<String, String>,
        buttons: List<AirshipPushParser.Button>? = null,
        channelKey: String? = "push"
    ) = parser.buildModel(data, 42, channelKey, buttons, "2026-12-03 10:00:00", "Terminated")

    @Test
    fun recognizesAirshipPushes() {
        assertTrue(parser.isAirshipPush(mapOf(sendId to "s")))
        assertTrue(parser.isAirshipPush(mapOf("com.urbanairship.push.CANONICAL_PUSH_ID" to "c")))
        assertTrue(parser.isAirshipPush(mapOf("com.urbanairship.metadata" to "m")))
        assertFalse(parser.isAirshipPush(mapOf("other" to "x")))
    }

    @Test
    fun displaysAnAlertOrAnAwesomeContent() {
        assertTrue(parser.isDisplayable(mapOf(alert to "Hi")))
        assertFalse(parser.isDisplayable(mapOf(alert to "")))
        assertTrue(parser.isDisplayable(mapOf("content" to "{}")))
        assertTrue(parser.isDisplayable(mapOf("content.title" to "Hi")))
        assertFalse(parser.isDisplayable(mapOf(sendId to "s")))
    }

    @Test
    fun theIdempotencyKeyIsTheServersElseTheSendId() {
        assertEquals("k", parser.idempotencyKey(mapOf("idempotencyKey" to "k", sendId to "s")))
        assertEquals("s", parser.idempotencyKey(mapOf("idempotencyKey" to " ", sendId to "s")))
        assertNull(parser.idempotencyKey(mapOf(sendId to "")))
    }

    @Test
    fun aTaggedPushKeepsOneIdPerTag() {
        val tagged = mapOf("com.urbanairship.notification_tag" to "score")
        assertEquals(parser.notificationId(tagged, 1), parser.notificationId(tagged, 2))
        assertTrue(parser.notificationId(tagged, 1) >= 0)
        assertEquals(7, parser.notificationId(mapOf("com.urbanairship.notification_tag" to ""), 7))
        assertEquals(7, parser.notificationId(emptyMap(), 7))
    }

    @Test
    fun mapsAirshipsKeys() {
        val data = mapOf(
            sendId to "send-1",
            "com.urbanairship.metadata" to "meta",
            alert to "Body",
            "com.urbanairship.title" to "Title",
            "com.urbanairship.summary" to "Summary",
            "com.urbanairship.icon" to "ic_push",
            "com.urbanairship.icon_color" to "#FF0000",
            "com.urbanairship.sound" to "chime",
            "com.urbanairship.visibility" to "-1",
            "com.urbanairship.category" to "msg",
            "custom" to "value"
        )
        val content = content(build(data))
        assertEquals(42, content["id"])
        assertEquals("push", content["channelKey"])
        assertEquals("Title", content["title"])
        assertEquals("Body", content["body"])
        assertEquals("Summary", content["summary"])
        assertEquals("resource://drawable/ic_push", content["icon"])
        assertEquals(0xFFFF0000.toInt(), content["color"])
        assertEquals("resource://raw/chime", content["customSound"])
        assertEquals("Secret", content["privacy"])
        assertEquals("Message", content["category"])
        assertEquals(true, content["autoDismissible"])
        assertEquals("Local", content["createdSource"])
        assertEquals("Terminated", content["createdLifeCycle"])
        assertEquals("2026-12-03 10:00:00", content["createdDate"])
        // Every Airship key travels in the payload, to report the response.
        assertEquals(data, content["payload"])
    }

    @Test
    fun skipsWhatIsEmptyOrUnknown() {
        val content = content(build(mapOf(
            alert to "Body",
            "com.urbanairship.sound" to "default",
            "com.urbanairship.icon_color" to "red",
            "com.urbanairship.category" to "unknown",
            "com.urbanairship.title" to ""
        ), channelKey = null))
        assertFalse(content.containsKey("channelKey"))
        assertFalse(content.containsKey("customSound"))
        assertFalse(content.containsKey("color"))
        assertFalse(content.containsKey("category"))
        assertFalse(content.containsKey("title"))
    }

    @Test
    fun parsesColorsAndPrivacy() {
        assertEquals(0x80112233.toInt(), AirshipPushParser.parseColor("#80112233"))
        assertEquals(0xFF112233.toInt(), AirshipPushParser.parseColor("112233"))
        assertNull(AirshipPushParser.parseColor("#123"))
        assertNull(AirshipPushParser.parseColor(null))
        assertEquals("Private", AirshipPushParser.privacyOf("0"))
        assertEquals("Public", AirshipPushParser.privacyOf("1"))
        assertEquals("Public", AirshipPushParser.privacyOf("5"))
        assertEquals("Secret", AirshipPushParser.privacyOf("-9"))
        assertNull(AirshipPushParser.privacyOf("x"))
        assertNull(AirshipPushParser.privacyOf(null))
    }

    @Test
    fun mapsTheBigTextStyle() {
        val content = content(build(mapOf(
            alert to "Short",
            "com.urbanairship.style" to
                """{"type":"big_text","big_text":"Long text","title":"Big title","summary":"Sum"}"""
        )))
        assertEquals("BigText", content["notificationLayout"])
        assertEquals("Long text", content["body"])
        assertEquals("Big title", content["title"])
        assertEquals("Sum", content["summary"])
    }

    @Test
    fun theStyleTitleDoesNotReplaceThePushTitle() {
        val content = content(build(mapOf(
            alert to "Short",
            "com.urbanairship.title" to "Title",
            "com.urbanairship.summary" to "Summary",
            "com.urbanairship.style" to """{"type":"big_text","title":"Big","summary":"S"}"""
        )))
        assertEquals("Title", content["title"])
        assertEquals("Summary", content["summary"])
        assertEquals("Short", content["body"])
    }

    @Test
    fun mapsTheBigPictureStyle() {
        val content = content(build(mapOf(
            alert to "Look",
            "com.urbanairship.style" to """{"type":"big_picture","big_picture":"https://x/y.png"}"""
        )))
        assertEquals("BigPicture", content["notificationLayout"])
        assertEquals("https://x/y.png", content["bigPicture"])
        val noUrl = content(build(mapOf(
            alert to "Look", "com.urbanairship.style" to """{"type":"big_picture"}""")))
        assertFalse(noUrl.containsKey("notificationLayout"))
    }

    @Test
    fun mapsTheInboxStyle() {
        val content = content(build(mapOf(
            alert to "3 messages",
            "com.urbanairship.style" to """{"type":"inbox","lines":["one","","two",3]}"""
        )))
        assertEquals("Inbox", content["notificationLayout"])
        assertEquals("one\ntwo", content["body"])
        val empty = content(build(mapOf(
            alert to "3 messages", "com.urbanairship.style" to """{"type":"inbox"}""")))
        assertEquals("Inbox", empty["notificationLayout"])
        assertEquals("3 messages", empty["body"])
    }

    @Test
    fun ignoresAnUnknownOrBrokenStyle() {
        for (style in listOf("""{"type":"other"}""", "not json")) {
            val content = content(build(mapOf(alert to "A", "com.urbanairship.style" to style)))
            assertFalse(content.containsKey("notificationLayout"))
        }
    }

    @Test
    fun mapsTheActionGroupButtons() {
        val model = build(mapOf(alert to "Hi"), buttons = listOf(
            AirshipPushParser.Button("yes", "Yes", foreground = true, requiresInput = false),
            AirshipPushParser.Button("reply", "Reply", foreground = false, requiresInput = true)
        ))
        assertEquals(listOf(
            mapOf("key" to "yes", "label" to "Yes", "actionType" to "Default", "requireInputText" to false),
            mapOf("key" to "reply", "label" to "Reply", "actionType" to "SilentAction", "requireInputText" to true)
        ), model["actionButtons"])
        assertFalse(build(mapOf(alert to "Hi"), buttons = emptyList()).containsKey("actionButtons"))
    }

    @Test
    fun theAwesomeSectionsTakePriority() {
        val model = build(mapOf(
            alert to "Airship body",
            sendId to "s",
            "content" to """{"id":"9","title":"Awesome","channelKey":"other","createdDate":"x"}""",
            "actionButtons" to """[{"key":"ok","label":"OK"}]""",
            "schedule" to """{"interval":60}""",
            "android" to """{"content":{"summary":"Android only"}}""",
            "ios" to """{"content":{"summary":"iOS only"}}""",
            "localizations" to "broken"
        ), buttons = listOf(AirshipPushParser.Button("yes", "Yes", true, false)))
        val content = content(model)
        assertEquals(9, content["id"])
        assertEquals("Awesome", content["title"])
        assertEquals("Airship body", content["body"])
        assertEquals("other", content["channelKey"])
        assertEquals("Android only", content["summary"])
        assertEquals("x", content["createdDate"])
        assertFalse(content.containsKey("createdSource"))
        assertEquals(listOf(mapOf("key" to "ok", "label" to "OK")), model["actionButtons"])
        assertEquals(mapOf("interval" to 60), model["schedule"])
        assertFalse(model.containsKey("ios"))
        assertFalse(model.containsKey("android"))
        assertFalse(model.containsKey("localizations"))
        // The sections stay out of the payload.
        assertEquals(mapOf(alert to "Airship body", sendId to "s"), content["payload"])
    }

    @Test
    fun readsDotFlattenedSections() {
        val model = build(mapOf(
            alert to "Hi",
            "content.title" to "Flat",
            "content.id" to "5",
            "actionButtons.0.key" to "a",
            "android.content.summary" to "Droid"
        ))
        val content = content(model)
        assertEquals("Flat", content["title"])
        assertEquals(5, content["id"])
        assertEquals("Droid", content["summary"])
        assertEquals(listOf(mapOf("key" to "a")), model["actionButtons"])
    }

    @Test
    fun anUnreadableIdKeepsTheGeneratedOne() {
        val content = content(build(mapOf("content" to """{"id":"abc"}""")))
        assertEquals(42, content["id"])
        assertFalse(content.containsKey("payload"))
    }

    @Test
    fun deepMergesMaps() {
        val merged = AirshipPushParser.deepMerge(
            mapOf("a" to mapOf("b" to 1, "c" to 2), "d" to 1),
            mapOf("a" to mapOf("b" to 3), "d" to mapOf("e" to 1))
        )
        assertEquals(mapOf("a" to mapOf("b" to 3, "c" to 2), "d" to mapOf("e" to 1)), merged)
    }
}
