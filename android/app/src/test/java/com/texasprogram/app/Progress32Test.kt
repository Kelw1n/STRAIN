package com.texasprogram.app

import com.texasprogram.app.model.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class Progress32Test {
    private val sessions = (1..3).map { day ->
        LoadAdvice.Sample(day.toLong(), List(3) { SetEntry(5, 100.0) }, 9 - day)
    }

    @Test fun progressionRequiresThreeComparableDays() {
        fun suggestion(list: List<LoadAdvice.Sample>, today: Long = 4) =
            LoadAdvice.recommend(list, 3, 5, 2.5, today)
        assertEquals(LoadAdvice(100.0, 102.5, true), suggestion(sessions.reversed()))
        assertNull(suggestion(sessions.take(2)))
        assertNull(suggestion(sessions, 25))
        assertNull(suggestion(sessions + sessions.last()))
        assertNull(suggestion(sessions.dropLast(1) + sessions.last().copy(effort = 9)))
        assertNull(suggestion(sessions.dropLast(1) + sessions.last().copy(sets = List(3) { SetEntry(4, 100.0) })))
        assertNull(suggestion(sessions.dropLast(1) + sessions.last().copy(sets = List(3) { SetEntry(5, 90.0) })))
    }

    @Test fun leagueUsesSameCalendarAndCodesAsIPhone() {
        val start = LocalDate.of(2026, 1, 1)
        assertEquals(start, Season.start(start.plusDays(29)))
        assertEquals(start.plusDays(30), Season.start(start.plusDays(30)))
        assertEquals(160, Season.points((0..29).toSet(), true, true))
        assertEquals(30, Season.points((0..6).toSet(), false, false))
        assertEquals("Ира" to 40, Season.parse("STRAIN32|2026-01-01|40|Ира", start.toString()))
        assertNull(Season.parse("STRAIN32|2026-01-01|40|Ира", "2026-01-31"))
        assertNull(Season.parse("STRAIN32|2026-01-01|170|Ира", start.toString()))
    }
}
