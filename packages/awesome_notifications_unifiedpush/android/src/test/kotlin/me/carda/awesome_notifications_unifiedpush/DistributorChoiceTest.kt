package me.carda.awesome_notifications_unifiedpush

import me.carda.awesome_notifications_unifiedpush.AwesomeNotificationsUnifiedpushPlugin.Choice
import me.carda.awesome_notifications_unifiedpush.AwesomeNotificationsUnifiedpushPlugin.Companion.chooseDistributor
import org.junit.Assert.assertEquals
import org.junit.Test
import org.unifiedpush.android.connector.data.ResolvedDistributor

class DistributorChoiceTest {
    private val ntfy = "io.heckel.ntfy"
    private val other = "org.example.other"
    private val noDistributor = UnifiedPushDefinitions.REASON_NO_DISTRIBUTOR
    private val choose = UnifiedPushDefinitions.REASON_CHOOSE_DISTRIBUTOR

    private fun choice(
        requested: String? = null,
        installed: List<String> = listOf(ntfy, other),
        current: String? = null,
        resolved: ResolvedDistributor = ResolvedDistributor.ToSelect
    ) = chooseDistributor(requested, installed, { current }, { resolved })

    @Test fun theOneAskedFor() {
        assertEquals(Choice(other, null), choice(requested = other, current = ntfy))
        assertEquals(Choice(null, noDistributor), choice(requested = "gone"))
    }

    @Test fun theOneAlreadyChosen() {
        assertEquals(Choice(ntfy, null), choice(current = ntfy))
    }

    @Test fun theOnlyOneInstalled() {
        assertEquals(Choice(ntfy, null), choice(installed = listOf(ntfy), current = "gone"))
    }

    @Test fun theUsersDefault() {
        assertEquals(Choice(other, null), choice(resolved = ResolvedDistributor.Found(other)))
        assertEquals(Choice(null, choose), choice(resolved = ResolvedDistributor.Found("me")))
        assertEquals(Choice(null, choose), choice(resolved = ResolvedDistributor.ToSelect))
        assertEquals(Choice(null, noDistributor), choice(resolved = ResolvedDistributor.NoneAvailable))
    }

    @Test fun noneInstalled() {
        assertEquals(Choice(null, noDistributor), choice(installed = emptyList(), current = ntfy))
    }
}
