package com.texasprogram.app.model

import com.texasprogram.app.service.L
import com.texasprogram.app.service.RuDate
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal enum class ProgressPeriod(val title: String, val months: Long?) {
    WEEK("Эта неделя", null), MONTH("1 месяц", 1), QUARTER("3 месяца", 3),
    HALF("6 месяцев", 6), ALL("Всё время", null)
}

internal enum class VolumeScale(val title: String) {
    DAY("Объём по дням"), WEEK("Объём по неделям"), MONTH("Объём по месяцам"), YEAR("Объём по годам");

    fun start(date: LocalDate): LocalDate = when (this) {
        DAY -> date
        WEEK -> date.minusDays(date.dayOfWeek.value - 1L)
        MONTH -> date.withDayOfMonth(1)
        YEAR -> date.withDayOfYear(1)
    }

    fun next(date: LocalDate): LocalDate = when (this) {
        DAY -> date.plusDays(1)
        WEEK -> date.plusWeeks(1)
        MONTH -> date.plusMonths(1)
        YEAR -> date.plusYears(1)
    }

    fun label(date: LocalDate) = when (this) {
        YEAR -> date.year.toString()
        MONTH -> date.format(DateTimeFormatter.ofPattern("MM.yy", Locale.ROOT))
        else -> RuDate.shortDayMonth(date)
    }
}

internal data class ProgressOverview(
    val records: List<CompletionRecord>,
    val bars: List<Pair<LocalDate, Double>>,
    val scale: VolumeScale
) {
    val total = bars.sumOf { it.second }
    val seconds = records.sumOf { it.durationSeconds ?: 0 }

    val insight: String? get() {
        val times = records.mapNotNull { it.durationSeconds }.filter { it > 0 }
        if (times.size < 2) return null
        val minutes = Math.round(times.average() / 60).coerceAtLeast(1L)
        return L("Средняя тренировка") + " · $minutes " + L("мин")
    }

    companion object {
        fun build(log: List<CompletionRecord>, sets: Map<String, SetEntry>, period: ProgressPeriod,
                  today: LocalDate = LocalDate.now()): ProgressOverview {
            val from = when (period) {
                ProgressPeriod.WEEK -> VolumeScale.WEEK.start(today)
                ProgressPeriod.ALL -> minOf(today, log.minOfOrNull { LocalDate.ofEpochDay(it.epochDay) } ?: today)
                else -> today.minusMonths(requireNotNull(period.months))
            }
            val scale = when (period) {
                ProgressPeriod.WEEK -> VolumeScale.DAY
                ProgressPeriod.MONTH, ProgressPeriod.QUARTER -> VolumeScale.WEEK
                ProgressPeriod.HALF -> VolumeScale.MONTH
                ProgressPeriod.ALL -> if (from.plusYears(2) <= today) VolumeScale.YEAR else VolumeScale.MONTH
            }
            val range = from.toEpochDay()..today.toEpochDay()
            val records = log.filter { it.epochDay in range }
            val byDay = HashMap<String, Double>()
            for ((key, set) in sets) {
                val day = key.substringBefore('|')
                byDay[day] = (byDay[day] ?: 0.0) + set.tonnage
            }
            val volumes = HashMap<LocalDate, Double>()
            for (record in records) {
                val bucket = scale.start(LocalDate.ofEpochDay(record.epochDay))
                volumes[bucket] = (volumes[bucket] ?: 0.0) + (byDay[record.key] ?: 0.0)
            }
            val bars = generateSequence(scale.start(from), scale::next)
                .takeWhile { it <= today }
                .map { maxOf(from, it) to (volumes[it] ?: 0.0) }.toList()
            return ProgressOverview(records, bars, scale)
        }
    }
}

internal data class JournalEntry(
    val record: CompletionRecord, val title: String, val exercises: List<String>, val note: String
) {
    fun matches(query: String): Boolean {
        if (query.isBlank()) return true
        val term = query.replace('ё', 'е', ignoreCase = true)
        fun matchesTerm(value: String) = value.replace('ё', 'е', ignoreCase = true).contains(term, ignoreCase = true)
        return matchesTerm(title) || matchesTerm(note) || exercises.any { matchesTerm(it) }
    }

    companion object {
        fun entries(profile: ProgramProfile): List<JournalEntry> {
            val free = profile.freeWorkouts.associate { it.number to it.title }
            val names = PersonalRecords.names(profile)
            val index = HashMap<String, MutableSet<String>>()
            for (key in profile.setLog.keys) {
                val start = key.indexOf('|')
                val end = key.lastIndexOf('|')
                if (start < 0 || start == end) continue
                val id = key.substring(start + 1, end)
                index.getOrPut(key.substring(0, start)) { sortedSetOf() }.add(L(names[id] ?: id))
            }
            for ((key, count) in profile.setProgress) {
                val split = key.indexOf('|')
                if (split < 0 || count <= 0) continue
                val id = key.substring(split + 1)
                index.getOrPut(key.substring(0, split)) { sortedSetOf() }.add(L(names[id] ?: id))
            }
            return profile.completionLog.sortedByDescending { it.epochDay }.map { record ->
                val title = if (record.week == ProgramProfile.FREE_WEEK) free[record.day] ?: L("Своя тренировка")
                    else L("Неделя ${record.week} · день ${record.day}")
                JournalEntry(record, title, index[record.key].orEmpty().toList(), profile.workoutNotes[record.key].orEmpty())
            }
        }
    }
}
