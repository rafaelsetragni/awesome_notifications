package me.carda.awesome_notifications_unifiedpush

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class UnifiedPushPayloadTest {
    private fun parse(text: String) = UnifiedPushPayload.parse(text.toByteArray())

    @Test fun aContentSectionIsANotification() {
        assertTrue(parse("""{"content":{"id":1,"channelKey":"basic"}}""").isNotification)
        assertTrue(parse(""" {"content":"{}","isSilentData":false}""").isNotification)
    }

    @Test fun silentDataOrNoContentIsData() {
        assertFalse(parse("""{"content":{},"isSilentData":true}""").isNotification)
        assertFalse(parse("""{"content":{},"isSilentData":"true"}""").isNotification)
        assertFalse(parse("""{"order":7}""").isNotification)
        assertFalse(parse("ping").isNotification)
        assertFalse(parse("[1,2]").isNotification)
        assertFalse(parse("{broken").isNotification)
        assertNull(parse("ping").json)
        assertEquals("ping", parse("ping").text)
    }

    @Test fun theIdempotencyKeyIsThePayloads() {
        assertEquals("k1", parse("""{"idempotencyKey":"k1"}""").idempotencyKey)
        assertNull(parse("""{"idempotencyKey":" "}""").idempotencyKey)
        assertNull(parse("""{"idempotencyKey":3}""").idempotencyKey)
        assertNull(parse("ping").idempotencyKey)
    }

    @Test fun sectionsAsJsonStringsBecomeObjects() {
        val model = parse(
            """{"content":"{\"id\":5,\"channelKey\":\"basic\",\"payload\":{\"a\":null}}",
               "actionButtons":"[{\"key\":\"OK\",\"label\":\"Ok\"}]",
               "localizations":{"pt":{"title":"Olá"}},
               "idempotencyKey":"k","other":"plain","broken":"{x","list":[1,"two"]}"""
        ).toNotificationModel()
        assertEquals(mapOf("id" to 5, "channelKey" to "basic", "payload" to mapOf("a" to null)), model["content"])
        assertEquals(listOf(mapOf("key" to "OK", "label" to "Ok")), model["actionButtons"])
        assertEquals(mapOf("pt" to mapOf("title" to "Olá")), model["localizations"])
        assertEquals("plain", model["other"])
        assertEquals("{x", model["broken"])
        assertEquals(listOf(1, "two"), model["list"])
        assertEquals(emptyMap<String, Any?>(), parse("ping").toNotificationModel())
    }
}
