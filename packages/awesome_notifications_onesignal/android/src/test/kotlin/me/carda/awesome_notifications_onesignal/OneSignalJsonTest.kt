package me.carda.awesome_notifications_onesignal

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class OneSignalJsonTest {

    @Test fun objects() {
        val json = JSONObject().put("a", JSONArray().put(1).put(JSONObject.NULL)).put("b", JSONObject().put("c", true))
        val expected = mapOf("a" to listOf(1, null), "b" to mapOf("c" to true))
        assertEquals(expected, OneSignalJson.objectOf(json))
        assertEquals(expected, OneSignalJson.objectOf(json.toString()))
        assertEquals(mapOf("1" to mapOf("c" to 1)), OneSignalJson.objectOf(mapOf(1 to JSONObject().put("c", 1))))
        assertNull(OneSignalJson.objectOf("[1]"))
        assertNull(OneSignalJson.objectOf("{bad"))
        assertNull(OneSignalJson.objectOf("text"))
        assertNull(OneSignalJson.objectOf(3))
    }

    @Test fun lists() {
        assertEquals(listOf(1, "a"), OneSignalJson.listOf(JSONArray().put(1).put("a")))
        assertEquals(listOf(mapOf("k" to 1)), OneSignalJson.listOf("""[{"k":1}]"""))
        assertEquals(listOf(mapOf("k" to 1)), OneSignalJson.listOf(listOf(JSONObject().put("k", 1))))
        assertNull(OneSignalJson.listOf("{}"))
        assertNull(OneSignalJson.listOf(1))
    }

    @Test fun text() {
        assertNull(OneSignalJson.text(null))
        assertNull(OneSignalJson.text(JSONObject.NULL))
        assertEquals("s", OneSignalJson.text("s"))
        assertEquals("""{"a":1}""", OneSignalJson.text(mapOf("a" to 1)))
        assertEquals("[1,2]", OneSignalJson.text(listOf(1, 2)))
        assertEquals("true", OneSignalJson.text(true))
    }
}
