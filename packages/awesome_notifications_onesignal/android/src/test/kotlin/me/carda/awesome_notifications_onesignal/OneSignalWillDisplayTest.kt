package me.carda.awesome_notifications_onesignal

import com.onesignal.notifications.IDisplayableNotification
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.mockito.Mockito.mock
import org.mockito.Mockito.`when`

class OneSignalWillDisplayTest {
    private val base = mock(IDisplayableNotification::class.java).also {
        `when`(it.title).thenReturn("Hi")
        `when`(it.notificationId).thenReturn("os-1")
    }

    @Test fun withoutListenersItIsShown() {
        assertTrue(OneSignalWillDisplay(base).shouldDisplay(10))
    }

    @Test fun theNotificationIsTheSdksOne() {
        val event = OneSignalWillDisplay(base)
        assertEquals("Hi", event.notification.title)
        assertEquals("os-1", event.notification.notificationId)
    }

    @Test fun preventedThenDisplayedIsShown() {
        val event = OneSignalWillDisplay(base)
        event.preventDefault()
        event.notification.display()
        assertTrue(event.shouldDisplay(10))
    }

    @Test fun preventedWithoutDisplayIsHidden() {
        val event = OneSignalWillDisplay(base)
        event.preventDefault()
        assertFalse(event.shouldDisplay(10))
    }

    @Test fun discardedIsHidden() {
        val event = OneSignalWillDisplay(base)
        event.preventDefault(true)
        assertFalse(event.shouldDisplay(10))
        // preventDefault(false) then (true), as the wrappers do: hidden for good.
        val twice = OneSignalWillDisplay(base)
        twice.preventDefault()
        twice.preventDefault(true)
        twice.notification.display()
        assertFalse(twice.shouldDisplay(10))
    }

    @Test fun displayedWithoutPreventIsShown() {
        val event = OneSignalWillDisplay(base)
        event.notification.display()
        assertTrue(event.shouldDisplay(10))
    }
}
