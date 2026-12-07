package me.carda.awesome_notifications_braze

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class JsonHelpersTest {
    @Test fun `tolerant JSON sections`() {
        assertEquals(mapOf("a" to listOf(1, null, mapOf("b" to true))), BrazeJson.parseObjectOrNull("""{"a":[1,null,{"b":true}]}"""))
        assertNull(BrazeJson.parseObjectOrNull(null))
        assertNull(BrazeJson.parseObjectOrNull(" "))
        assertNull(BrazeJson.parseObjectOrNull("[1]"))
        assertEquals(listOf(1, "x"), BrazeJson.parseListOrNull("""[1,"x"]"""))
        assertNull(BrazeJson.parseListOrNull(""))
        assertNull(BrazeJson.parseListOrNull("{"))
    }

    @Test fun `flattened keys`() {
        assertEquals(
            mapOf("content" to mapOf("a" to false), "list" to listOf("x", "y"), "map" to mapOf("0" to "x", "2" to "y")),
            JsonFlattener.decode(mapOf(
                "content.a" to "false", "content.b" to "null",
                "list.0" to "x", "list.1" to "y", "map.0" to "x", "map.2" to "y"
            ))
        )
    }
}
