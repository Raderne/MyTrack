package com.mytrack.mytrack

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetsTest {
    // What lib/habits/system.dart's widgetState() sends after "Smoking" (id 1) was deleted.
    private val afterDelete = """{"seconds":true,"habits":[
        {"id":2,"name":"Sugar","icon":59082,"last":0,"target":null,"base":0,"label":"Best"}]}"""

    @Test fun widgetPickedForADeletedHabitShowsAnotherHabitNotTheDeletedOne() {
        val h = pick(parseState(afterDelete).habits, chosen = 1)
        assertEquals("Sugar", h?.name)
    }

    @Test fun widgetShowsTheEmptyStateWhenTheLastHabitIsDeleted() {
        assertNull(pick(parseState("""{"seconds":true,"habits":[]}""").habits, chosen = 1))
    }

    @Test fun looksFollowTheHabit() {
        val hour = 3_600_000L; val last = 1_000 * hour
        fun h(target: Long?) = Habit(1, "nail", 0, last = last, target = target, base = 0, label = "Best")
        assertEquals(Look.FIRST, h(null).look(last + 1))
        assertEquals(Look.SLIPPED, h(4 * hour).look(last + hour - 1))
        assertEquals(Look.ON_THE_WAY, h(4 * hour).look(last + hour))
        assertEquals(Look.PAST, h(4 * hour).look(last + 4 * hour + 1))
        assertEquals(Look.PAST, h(hour / 2).look(last + hour / 2 + 1)) // a short bar beaten within the hour
        // The fill: none without a bar, part way, none again once the whole tile is bright.
        assertEquals(listOf(0, 250, 0), listOf(h(null).progress(last + hour), h(4 * hour).progress(last + hour), h(4 * hour).progress(last + 5 * hour)))
    }

    @Test fun afterASlipItSaysWhen() {
        val at = java.util.Calendar.getInstance().apply { set(2026, 10, 27, 19, 3, 0) }.timeInMillis
        val h = Habit(1, "nail", 0, last = at, target = 5 * 3_600_000L, base = 0, label = "Best")
        assertEquals("Slipped 7:03 PM", h.shortStatus(at + 60_000))
        assertEquals("Slipped at 7:03 PM", h.statusText(at + 60_000))
    }

    @Test fun listRowsFitTheWidget() {
        assertEquals(3 to 105, rows(3, 372))
        assertEquals(5 to 61, rows(9, 372)) // five at most
        assertEquals(4, rows(5, 260).first) // shorter widget: fewer rows, never squashed under the hand button
        assertEquals(rows(5, 372), rows(5, 0)) // height unknown
    }

    @Test fun shortStatusSaysHowFar() {
        val h = Habit(1, "nail", 0, last = 0, target = 5 * 24 * 3_600_000L, base = 1, label = "Best")
        assertEquals("1d 0h to go", h.shortStatus(4 * 24 * 3_600_000L))
        assertEquals("1d 0h past best", h.shortStatus(6 * 24 * 3_600_000L))
        assertEquals(2, h.streak(6 * 24 * 3_600_000L))
    }

    // The quick widget says what the app says (HabitView.statusText in lib/habits/logic.dart).
    @Test fun statusUsesTheAppsWords() {
        fun h(target: Long?, label: String) = Habit(1, "nail", 0, last = 0, target = target, base = 0, label = label)
        val hour = 3_600_000L
        assertEquals("First gap, this sets the bar", h(null, "Best").statusText(hour))
        assertEquals("1h 00m to a new best", h(2 * hour, "Best").statusText(hour))
        assertEquals("1h 00m to beat your last", h(2 * hour, "Last").statusText(hour))
        assertEquals("1h 00m past your best", h(2 * hour, "Best").statusText(3 * hour))
        assertEquals("1h 00m past your last gap", h(2 * hour, "Last").statusText(3 * hour))
    }

    // A bar beaten mid-minute redraws the widget then, not at the next minute.
    @Test fun widgetRedrawsTheMomentABarIsBeaten() {
        val h = Habit(1, "nail", 0, last = 10_000, target = 73_000, base = 1, label = "Last")
        assertEquals(83_001L, nextTick(listOf(h), now = 61_000)) // bar at 83 s comes before the 120 s tick
        assertEquals(60_000L, nextTick(listOf(h), now = 30_000)) // the minute comes first
        assertEquals(3_610_000L, nextTick(listOf(h), now = 3_605_000)) // the first hour after the slip ends
        assertEquals(120_000L, nextTick(listOf(h), now = 90_000)) // already beaten: back to the minute
    }

    @Test fun widgetKeepsItsPickedHabitWhenAnotherIsDeleted() {
        assertEquals(2, pick(parseState(afterDelete).habits, chosen = 2)?.id)
    }
}
