package me.carda.awesome_notifications_onesignal

import me.carda.android_awn_core.NotificationLifeCycle
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The OneSignal push (the SDK's rawPayload) as the core's model. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@Suppress("UNCHECKED_CAST")
class OneSignalPushParserTest {

    private val known = setOf("orders", "push")
    private val parser = OneSignalPushParser { it in known }

    /** A push as the SDK hands it: `custom` is a JSON string. */
    private fun push(
        fields: Map<String, Any?> = mapOf("title" to "Hi", "alert" to "Body"),
        custom: Map<String, Any?> = mapOf("i" to "os-1")
    ): String = JSONObject(fields + ("custom" to JSONObject(custom).toString())).toString()

    private fun parse(raw: String, channel: String? = "push") =
        parser.parse(raw, channel, NotificationLifeCycle.Terminated)

    private fun content(model: Map<String, Any?>?) = model!!["content"] as Map<String, Any?>
    private fun payload(model: Map<String, Any?>?) = content(model)["payload"] as Map<String, Any?>

    @Test fun theStandardFieldsMakeTheContent() {
        val model = parse(push(
            fields = mapOf(
                "title" to "Hi", "alert" to "Body", "bicon" to "https://img/big.png",
                "licon" to "https://img/large.png", "sicon" to "ic_stat", "grp" to "chat",
                "oth_chnl" to "orders"
            ),
            custom = mapOf("i" to "os-1", "u" to "https://site", "a" to mapOf("k" to "v", "n" to 3))
        ))
        val content = content(model)
        assertEquals("Hi", content["title"])
        assertEquals("Body", content["body"])
        assertEquals("orders", content["channelKey"])
        assertEquals("https://img/big.png", content["bigPicture"])
        assertEquals("BigPicture", content["notificationLayout"])
        assertEquals("https://img/large.png", content["largeIcon"])
        assertEquals("resource://drawable/ic_stat", content["icon"])
        assertEquals("chat", content["groupKey"])
        assertEquals("os-1".hashCode() and 0x7fffffff, content["id"])
        assertEquals("OneSignal", content["createdSource"])
        assertEquals("Terminated", content["createdLifeCycle"])
        assertNotNull(content["createdDate"])
        assertEquals(
            mapOf("k" to "v", "n" to "3", "onesignalId" to "os-1", "onesignalLaunchUrl" to "https://site"),
            payload(model)
        )
        assertNull(model!!["actionButtons"])
    }

    @Test fun anUnknownAndroidChannelFallsBackToTheDefault() {
        val model = parse(push(fields = mapOf("alert" to "Body", "oth_chnl" to "unknown")))
        assertEquals("push", content(model)["channelKey"])
        val none = parse(push(fields = mapOf("alert" to "Body")), channel = " ")
        assertFalse(content(none).containsKey("channelKey"))
        assertFalse(content(parse(push(), channel = null)).containsKey("channelKey"))
    }

    @Test fun aSmallIconUrlAndALargeIconNameAreIgnored() {
        val content = content(parse(push(fields = mapOf(
            "alert" to "B", "sicon" to "https://x/icon.png", "licon" to "ic_large"
        ))))
        assertFalse(content.containsKey("icon"))
        assertFalse(content.containsKey("largeIcon"))
    }

    @Test fun oneSignalButtonsBecomeAwesomeButtons() {
        val buttons = JSONArray()
            .put(JSONObject(mapOf("id" to "yes", "text" to "Yes", "icon" to "ic")))
            .put(JSONObject(mapOf("text" to "Later")))
        val model = parse(push(custom = mapOf(
            "i" to "os-1",
            "a" to mapOf("actionButtons" to buttons, "actionId" to "__DEFAULT__", "k" to "v")
        )))
        assertEquals(
            listOf(mapOf("key" to "yes", "label" to "Yes"), mapOf("key" to "Later", "label" to "Later")),
            model!!["actionButtons"]
        )
        assertEquals(mapOf("k" to "v", "onesignalId" to "os-1"), payload(model))
    }

    @Test fun theAwesomeSectionsWin() {
        val model = parse(push(custom = mapOf(
            "i" to "os-1",
            "a" to mapOf(
                "content" to mapOf("id" to 7, "title" to "Awesome", "channelKey" to "orders",
                    "payload" to mapOf("mine" to "1", "n" to 2)),
                "actionButtons" to listOf(mapOf("key" to "OK", "label" to "Ok")),
                "schedule" to JSONObject(mapOf("interval" to 60)).toString(),
                "localizations" to "not json",
                "Android" to mapOf("content" to mapOf("body" to "Android body")),
                "iOS" to mapOf("content" to mapOf("body" to "iOS body")),
                "extra" to "x"
            )
        )))!!
        val content = content(model)
        assertEquals(7, content["id"])
        assertEquals("Awesome", content["title"])
        assertEquals("Android body", content["body"])
        assertEquals("orders", content["channelKey"])
        assertEquals(listOf(mapOf("key" to "OK", "label" to "Ok")), model["actionButtons"])
        assertEquals(mapOf("interval" to 60), model["schedule"])
        assertFalse(model.containsKey("localizations"))
        assertEquals(
            mapOf("extra" to "x", "onesignalId" to "os-1", "mine" to "1", "n" to "2"),
            payload(model)
        )
    }

    @Test fun anAwesomeContentAsJsonStringShowsWithoutAlert() {
        val model = parse(push(
            fields = emptyMap(),
            custom = mapOf("i" to "os-1", "a" to mapOf(
                "content" to """{"id":"12","title":"T","createdDate":"2024-01-01 00:00:00"}""",
                "actionButtons" to """[{"key":"A","label":"a"}]"""
            ))
        ))
        val content = content(model)
        assertEquals(12, content["id"])
        assertEquals("2024-01-01 00:00:00", content["createdDate"])
        assertFalse(content.containsKey("createdSource"))
        assertEquals(listOf(mapOf("key" to "A", "label" to "a")), model!!["actionButtons"])
    }

    @Test fun aNonNumericContentIdUsesOneSignals() {
        val model = parse(push(custom = mapOf("i" to "os-2", "a" to mapOf("content" to mapOf("id" to "x")))))
        assertEquals("os-2".hashCode() and 0x7fffffff, content(model)["id"])
    }

    @Test fun mixedButtonsAreNotOneSignals() {
        // An awesome list (with keys) and a broken list stay awesome sections.
        val withKeys = parse(push(custom = mapOf("i" to "1", "a" to mapOf(
            "actionButtons" to listOf(mapOf("key" to "K", "text" to "t"))))))!!
        assertEquals(listOf(mapOf("key" to "K", "text" to "t")), withKeys["actionButtons"])
        val noText = parse(push(custom = mapOf("i" to "1", "a" to mapOf(
            "actionButtons" to listOf(mapOf("id" to "K"))))))!!
        assertEquals(listOf(mapOf("id" to "K")), noText["actionButtons"])
        val notObjects = parse(push(custom = mapOf("i" to "1", "a" to mapOf(
            "actionButtons" to listOf("a", mapOf("text" to "b"))))))!!
        assertEquals(listOf("a", mapOf("text" to "b")), notObjects["actionButtons"])
        val empty = parse(push(custom = mapOf("i" to "1", "a" to mapOf("actionButtons" to emptyList<Any>()))))!!
        assertEquals(emptyList<Any>(), empty["actionButtons"])
    }

    @Test fun nothingToShowOrNotOneSignalIsNull() {
        assertNull(parse("not json"))
        assertNull(parse("""{"title":"x"}"""))
        assertNull(parse("""{"title":"x","custom":"{}"}"""))
        assertNull(parse(push(custom = mapOf("i" to " "))))
        assertNull(parse(push(fields = mapOf("title" to " ", "alert" to ""))))
        assertNull(parse(push(fields = mapOf("alert" to 3))))
    }

    @Test fun aTitleAloneIsShown() {
        val model = parse(push(fields = mapOf("title" to "Only")))
        assertTrue(content(model).containsKey("title"))
        assertFalse(content(model).containsKey("body"))
    }

    @Test fun deepMergeMergesNestedMaps() {
        val merged = OneSignalPushParser.deepMerge(
            mapOf("a" to mapOf("x" to 1, "y" to 2), "b" to 1),
            mapOf("a" to mapOf("y" to 3), "b" to mapOf("z" to 1))
        )
        assertEquals(mapOf("a" to mapOf("x" to 1, "y" to 3), "b" to mapOf("z" to 1)), merged)
    }

    @Test fun theIdIsTheSameOnIos() {
        // OneSignalPushParserTests (Swift) asserts the same number.
        assertEquals(3_418_760, OneSignalPushParser.idOf(null, "os-1"))
    }

    @Test fun idOfReadsNumbersAndText() {
        assertEquals(5, OneSignalPushParser.idOf(5L, "x"))
        assertEquals(6, OneSignalPushParser.idOf("6", "x"))
        assertEquals("x".hashCode() and 0x7fffffff, OneSignalPushParser.idOf(null, "x"))
    }
}
