package com.texasprogram.app

import com.texasprogram.app.model.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class ProgressOverviewTest {
    private val today = LocalDate.of(2026, 3, 30) // Monday
    private val log = (-10..1).map {
        CompletionRecord(it.toString(), today.plusDays(it.toLong()).toEpochDay(), 1, 1, durationSeconds = 600)
    }
    private val sets = log.associate { it.key + "|Zercher squat|0" to SetEntry(5, 20.0) }

    @Test fun samePeriodForChartAndTotals() {
        val week = ProgressOverview.build(log, sets, ProgressPeriod.WEEK, today)
        assertEquals(listOf("0"), week.records.map { it.key })
        assertEquals(100.0, week.total, 0.001)
        val overview = ProgressOverview.build(log, sets, ProgressPeriod.QUARTER, today)
        assertEquals(11, overview.records.size)
        assertEquals(6600, overview.seconds)
        assertEquals(1100.0, overview.total, 0.001)
        assertTrue(overview.bars.any { it.second == 0.0 })
    }

    @Test fun journalMatchesOnlyTheRecordedDay() {
        val profile = ProgramProfile.texas(ProgramInput.demo).copy(
            completionLog = log, setLog = mapOf("0|Zercher squat|0" to SetEntry(5, 20.0)),
            workoutNotes = mapOf("-3" to "Стало проще")
        )
        val list = JournalEntry.entries(profile)
        assertEquals("0", list.single { it.matches("SQUAT") }.record.key)
        assertEquals("-3", list.single { it.matches("проще") }.record.key)
        assertTrue(list.none { it.matches("Жим") })
    }
}
