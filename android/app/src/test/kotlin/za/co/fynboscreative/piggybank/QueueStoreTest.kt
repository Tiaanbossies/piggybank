package za.co.fynboscreative.piggybank

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

// Pure rules behind QueueStore: when a stored owner's data is wiped, and when a
// read or ack may proceed. Mirrors the sign-out and user-switch requirements (F-02).
class QueueStoreTest {
    @Test fun signOutWipesTheQueue() = assertTrue(QueueStore.wipeNeeded("user-a", null))

    @Test fun userSwitchWipesThePreviousUsersQueue() = assertTrue(QueueStore.wipeNeeded("user-a", "user-b"))

    @Test fun legacyUnownedQueueIsWipedAtFirstSignIn() = assertTrue(QueueStore.wipeNeeded(null, "user-a"))

    @Test fun sameUserKeepsTheirQueue() = assertFalse(QueueStore.wipeNeeded("user-a", "user-a"))

    @Test fun noOwnerBeforeOrAfterIsNoWipe() = assertFalse(QueueStore.wipeNeeded(null, null))

    @Test fun flushWithoutARequestedOwnerIsRefused() = assertFalse(QueueStore.ownerMatches("user-a", null))

    @Test fun flushForAnotherUserIsRefused() = assertFalse(QueueStore.ownerMatches("user-a", "user-b"))

    @Test fun flushForTheOwnerIsAllowed() = assertTrue(QueueStore.ownerMatches("user-a", "user-a"))

    @Test fun flushNeverMatchesWhenNoOwnerIsStored() = assertFalse(QueueStore.ownerMatches(null, "user-a"))

    @Test fun onlyACaptureVerdictIsPersisted() {
        assertTrue(DetectionFilter.persists(DetectionFilter.VERDICT_CAPTURE))
        assertFalse(DetectionFilter.persists(DetectionFilter.VERDICT_NO_AMOUNT_SHAPE))
        assertFalse(DetectionFilter.persists(DetectionFilter.VERDICT_SENDER_NOT_ALLOWED))
        assertFalse(DetectionFilter.persists(DetectionFilter.VERDICT_MESSAGING_NO_SENDERS))
    }

    @Test fun queueCapIsFifty() = assertEquals(50, DetectionNotificationListenerService.MAX_QUEUE_SIZE)

    @Test fun seenSendersAreCappedAtTenPerApp() =
        assertEquals(10, DetectionNotificationListenerService.MAX_SEEN_SENDERS_PER_PACKAGE)
}
