package com.mytrack.mytrack

import org.junit.Assert.assertEquals
import org.junit.Test

class BootTest {
    private val min = 60_000L
    private val now = 1_000 * min

    @Test fun keepsOnlyTheLatestOverdueOfEachKindAndAllFutureOnes() {
        val saved = listOf(
            Triple("mytrack://break?at=${now - 20 * min}#x", now - 20 * min, "old break"),
            Triple("mytrack://break?at=${now - 10 * min}#x", now - 5 * min, "follow-up"),
            Triple("mytrack://break?at=${now + 60 * min}#x", now + 60 * min, "next break"),
            Triple("mytrack://open?id=1", now - 90 * min, "habit 1 old"),
            Triple("mytrack://open?id=1", now - 30 * min, "habit 1"),
            Triple("mytrack://open?id=2", now - 90 * min, "habit 2"),
            Triple(null, now - 3 * min, "no link"),
        )
        assertEquals(listOf("follow-up", "next break", "habit 1", "habit 2", "no link"), BootReceiver.keepOnBoot(saved, now))
    }

    @Test fun dropsABreakAlreadyMissed() {
        val saved = listOf(Triple<String?, Long, String>("mytrack://break?at=1#x", now - 31 * min, "stale"))
        assertEquals(emptyList<String>(), BootReceiver.keepOnBoot(saved, now))
    }
}
