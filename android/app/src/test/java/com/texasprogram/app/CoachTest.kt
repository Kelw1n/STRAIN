package com.texasprogram.app

import com.texasprogram.app.model.Coach
import com.texasprogram.app.model.CoachAction
import com.texasprogram.app.model.CoachMessage
import com.texasprogram.app.model.CompletionRecord
import com.texasprogram.app.model.ProgramInput
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.ui.plainMarkdown
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/// ИИ-тренер: разбор ответа, проверка и применение действий, данные для тренера.
class CoachTest {
    @Test
    fun markdownBecomesPlainTextWithBullets() {
        assertEquals(
            "Итог недели — 3 тренировки.\n\n• Присед: застой\n• Жим растёт на 6,3% веса",
            plainMarkdown("**Итог недели** — 3 тренировки.\n\n* Присед: *застой*\n- Жим растёт на 6,3% веса")
        )
    }

    private fun profile(): ProgramProfile {
        val base = ProgramProfile.texas(ProgramInput.demo)
        val squat = base.workoutPlan.weeks[0].days[0].exercises[0]
        val logged = base.recordSet(1, 1, squat, 0, reps = 5, weight = 100.0)
        return logged.copy(
            completionLog = listOf(CompletionRecord(logged.dayKey(1, 1), LocalDate.now().minusDays(1).toEpochDay(), 1, 1, effort = "Тяжело"))
        )
    }

    @Test
    fun parsesJsonAndPlainText() {
        val reply = Coach.parse("```json {\"reply\": \"Сбрось жим.\", \"actions\": [{\"type\": \"stall_reset\", \"lift\": \"bench\"}, {\"type\": \"weight_step\", \"exercise\": \"Приседания\", \"step\": \"1,25\"}]} ```")
        assertEquals("Сбрось жим.", reply.text)
        assertEquals(2, reply.actions.size)
        assertEquals(1.25, reply.actions[1].step!!, 0.0)
        assertEquals("Просто текст", Coach.parse("Просто текст").text)
        assertTrue(Coach.parse("Просто текст").actions.isEmpty())
    }

    @Test
    fun onlySupportedActionsResolveAndApply() {
        var profile = profile()
        val bench = profile.bench5RM
        val reset = CoachAction("stall_reset", lift = "bench")
        assertNotNull(Coach.resolve(reset, profile))
        profile = Coach.apply(reset, profile)
        assertTrue(profile.bench5RM < bench)
        assertTrue(profile.bench5RM >= bench * 0.85)

        val name = profile.loggedExerciseNames.first()
        val step = CoachAction("weight_step", exercise = name.uppercase(), step = 1.25)
        assertNotNull("название сверяется без учёта регистра", Coach.resolve(step, profile))
        profile = Coach.apply(step, profile)
        assertEquals(1.25, profile.weightStep(name), 0.0)
        assertNull("тот же шаг второй раз не предлагается", Coach.resolve(step, profile))

        assertNull("шаг не из списка", Coach.resolve(CoachAction("weight_step", exercise = name, step = 3.0), profile))
        assertNull(Coach.resolve(CoachAction("weight_step", exercise = "Выдуманное", step = 5.0), profile))
        assertNull(Coach.resolve(CoachAction("delete_program"), profile))
        assertNull(Coach.resolve(CoachAction("stall_reset", lift = "curl"), profile))
    }

    @Test
    fun contextHasProgramAndSets() {
        val text = Coach.context(profile(), null)
        assertTrue(text, text.contains("Программа: Техасский метод"))
        assertTrue(text, text.contains("100×5"))
        assertTrue(text, text.contains("тяжесть: Тяжело"))
        assertTrue(text, text.contains("Вес тела не записан"))
    }

    @Test
    fun contextIncludesPauseDeloadSkipsUpcomingAndNotes() {
        var profile = profile()
        profile = profile.startPause(com.texasprogram.app.model.SkipReason.VACATION)
        profile = profile.withDeloadWeek(profile.currentWeek)
        val pending = profile.schedule().allPending.drop(1).first()
        profile = profile.markSkipped(pending.week, pending.day.number, holdsProgression = false, reason = com.texasprogram.app.model.SkipReason.ILLNESS)
        profile = profile.withExerciseNote("Приседания", "Локти ближе к корпусу")
        profile = profile.copy(workoutNotes = profile.workoutNotes + (profile.dayKey(1, 1) to "Самочувствие бодрое"))

        val text = Coach.context(profile, null)
        assertTrue(text, text.contains("Статус: тренировочная пауза (отпуск / поездка)."))
        assertTrue(text, text.contains("Разгрузочная неделя активна"))
        assertTrue(text, text.contains("Ближайшая тренировка:"))
        assertTrue(text, text.contains("Пропуски за 6 недель:"))
        assertTrue(text, text.contains("болезнь / травма"))
        assertTrue(text, text.contains("Заметки к упражнениям: приседания: Локти ближе к корпусу"))
        assertTrue(text, text.contains("[заметка: Самочувствие бодрое]"))
    }

    @Test
    fun newActionsParseResolveAndApply() {
        val reply = Coach.parse(
            """
            {
              "reply": "План на неделю готов.",
              "actions": [
                {"type": "deload_week"},
                {"type": "swap_exercise", "exercise": "Приседания", "to": "Фронтальные приседания", "scope": "rest"},
                {"type": "create_template", "title": "Лёгкий верх", "exercises": [{"name": "Жим гантелей лёжа", "sets": 3, "reps": "10", "weight": "24,5"}]}
              ]
            }
            """.trimIndent()
        )
        assertEquals(3, reply.actions.size)
        assertEquals(24.5, reply.actions[2].exercises!!.first().weight!!, 0.001)

        var profile = profile()
        val deload = reply.actions[0]
        assertNotNull(Coach.resolve(deload, profile))
        profile = Coach.apply(deload, profile)
        assertTrue(profile.isDeloadActive)
        assertNull(Coach.resolve(deload, profile))

        val focus = profile.schedule().focus!!
        val firstEx = profile.exercises(focus).first()
        val swap = CoachAction("swap_exercise", exercise = firstEx.name, to = "Фронтальные приседания", scope = "rest")
        val resolvedSwap = Coach.resolve(swap, profile)!!
        assertTrue(resolvedSwap.detail.contains("Только на ближайшую тренировку"))
        profile = Coach.apply(swap, profile)
        assertTrue(profile.exercises(profile.schedule().focus!!).any { it.name == "Фронтальные приседания" })

        val create = reply.actions[2]
        assertNotNull(Coach.resolve(create, profile))
        profile = Coach.apply(create, profile)
        assertTrue(profile.workoutTemplates.any { it.name == "Лёгкий верх" && it.exercises.first().sets.first().weight == 24.5 })
        assertNull("повторный шаблон с тем же именем не предлагается", Coach.resolve(create, profile))
    }

    @Test
    fun weeklyReviewOnMondayOnce() {
        val monday = LocalDate.of(2026, 10, 26)
        val profile = ProgramProfile.texas(ProgramInput.demo).copy(
            completionLog = listOf(CompletionRecord("1-1", monday.minusDays(3).toEpochDay(), 1, 1))
        )
        assertTrue(Coach.needsReview(emptyList(), profile, monday))
        val done = CoachMessage(role = "coach", text = "Разбор", reviewWeek = Coach.reviewWeek(monday))
        assertFalse(Coach.needsReview(listOf(done), profile, monday))
        assertFalse("в четверг не предлагаем", Coach.needsReview(emptyList(), profile, monday.plusDays(3)))
    }

    @Test
    fun contextResolvesCustomExerciseIdsToNames() {
        val exercise = com.texasprogram.app.model.CustomExercise(id = "own-1234", name = "Жим гантелей", sets = 3, reps = "10", kilograms = 30.0)
        val program = com.texasprogram.app.model.CustomProgram(
            name = "Моя",
            weeks = 4,
            days = listOf(com.texasprogram.app.model.CustomDay(number = 1, title = "День 1", exercises = listOf(exercise)))
        )
        val base = ProgramProfile.custom(program)
        val prescription = base.workoutPlan.weeks[0].days[0].exercises[0]
        val logged = base.recordSet(1, 1, prescription, 0, reps = 10, weight = 30.0)
        val withLog = logged.copy(
            completionLog = listOf(CompletionRecord(logged.dayKey(1, 1), LocalDate.now().minusDays(1).toEpochDay(), 1, 1))
        )
        val text = Coach.context(withLog, null)
        assertTrue(text, text.contains("Жим гантелей 30×10"))
        assertFalse(text, text.contains("own-1234"))
    }
}
