package com.texasprogram.app.service

import com.texasprogram.app.model.historyWeeks
import com.texasprogram.app.model.ProgramProfile

/// Выгрузка записанных подходов таблицей.
///
/// Резервная копия в JSON нужна, чтобы перенести всё на другой телефон, — глазами
/// её не почитаешь. Здесь наоборот: файл, который открывается в Excel и годится,
/// чтобы посчитать своё.
object CSVExport {

    const val FILE_NAME = "strain-log.csv"

    /// Разделитель — точка с запятой, а не запятая.
    ///
    /// В русской локали Excel запятая занята под десятичный знак, и файл с ней
    /// открывается одной колонкой. Вес пишем тоже с запятой — так его сразу
    /// видно числом, а не текстом.
    private const val SEPARATOR = ";"

    fun text(profiles: List<ProgramProfile>): String {
        val rows = mutableListOf(L("Профиль;Программа;Цикл;Неделя;День;Упражнение;Подход;Повторы;Вес;Тоннаж"))

        for (profile in profiles) {
            val groups = profile.setsByExercise.toMutableMap()
            fun append(entries: Map<Int, com.texasprogram.app.model.SetEntry>, program: String, cycle: String, week: Int, day: Int, name: String) {
                for ((index, entry) in entries) {
                    rows += listOf(escape(profile.name), escape(program), cycle, week.toString(), day.toString(),
                        escape(name), (index.toLong() + 1).toString(), entry.reps.toString(),
                        number(entry.weight), number(entry.tonnage)).joinToString(SEPARATOR)
                }
            }
            for (week in profile.historyWeeks) {
                for (day in week.days) {
                    for (exercise in day.exercises) {
                        val key = profile.dayKey(week.number, day.number) + "|" + exercise.key
                        val entries = groups.remove(key) ?: continue
                        append(entries, profile.programKind.title, profile.cycleNumber.toString(), week.number, day.number, exercise.name)
                    }
                }
            }
            for ((key, entries) in groups.toSortedMap()) {
                val dayKey = key.substringBefore('|')
                val (week, day) = profile.noteSlot(dayKey) ?: profile.previousDaySlot(dayKey) ?: continue
                val exercise = key.substringAfter('|')
                val prefix = dayKey.substringBefore('-')
                val cycle = if (prefix.startsWith('c')) prefix.drop(1) else "1"
                append(entries, "", cycle, week, day, profile.pastExerciseNames?.get(exercise) ?: exercise)
            }
        }

        return rows.joinToString("\r\n") + "\r\n"
    }

    /// Без метки кодировки Excel на Windows читает кириллицу как мусор.
    fun bytes(profiles: List<ProgramProfile>): ByteArray =
        byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()) + text(profiles).toByteArray(Charsets.UTF_8)

    private fun number(value: Double): String =
        String.format(java.util.Locale.ROOT, "%.2f", value).trimEnd('0').trimEnd('.').replace('.', ',')

    /// Точка с запятой, кавычки и ведущие символы формул нейтрализуются для Excel.
    private fun escape(text: String): String {
        val first = text.firstOrNull { it != ' ' }
        val safe = if (first != null && first in "=+-@\t\r\n") "'" + text else text
        if (!safe.contains(SEPARATOR) && !safe.contains("\"") && !safe.contains("\n") && !safe.contains("\r")) return safe
        return "\"" + safe.replace("\"", "\"\"") + "\""
    }
}
