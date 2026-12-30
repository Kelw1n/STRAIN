package com.texasprogram.app.model

import com.texasprogram.app.service.*
import kotlinx.serialization.Serializable

// Ключи выполненных тренировок сохраняются вместе со своей программой.
// Расчёт нагрузок остаётся в калькуляторах исходных программ.
@Serializable
data class PersonalRule(
    val lift: String,
    val source: String,
    val maximum: Double,
    val level: Int,
    val completed: List<String> = emptyList()
) {
    companion object {
        val sources = listOf("TEXAS", "PRO_TEXAS", "FULL_BODY", "UPPER_LOWER")
        fun title(code: String) = TrainingProgramKind.entries.firstOrNull { it.name == code }?.title ?: "Своя нагрузка"

        fun liftID(name: String): String? = when (ProgramProfile.weightStepKey(name)) {
            "жим лежа", "жим штанги лежа", "жим лежа со штангой", "bench press", "barbell bench press" -> "bench"
            "присед", "приседания", "присед со штангой", "приседания со штангой", "присед классический", "squat", "back squat" -> "squat"
            "становая тяга", "становая", "становая тяга со штангой", "классическая становая тяга", "deadlift" -> "deadlift"
            else -> null
        }
    }

    fun stages(): List<PersonalStage> {
        if (maximum !in 20.0..600.0 || (source == "PRO_TEXAS" && maximum < 25.0)) return emptyList()
        val input = ProgramInput(maximum, maximum, maximum, TrainingLevel.INTERMEDIATE)
        var wave = emptyList<BenchSessionPlan>()
        val plan = when (source) {
            "TEXAS" -> ProgramCalculator.generate(input)
            "PRO_TEXAS" -> ProTexasCalculator.generate(input)
            "FULL_BODY" -> FullBodyCalculator.generate(input, FullBodyLevel.entries.getOrNull(level) ?: return emptyList())
            "UPPER_LOWER" -> {
                val maxes = UpperLowerInput(maximum, maximum, maximum)
                wave = UpperLowerCalculator.benchWave(maxes)
                UpperLowerCalculator.generate(maxes)
            }
            else -> return emptyList()
        }
        val result = mutableListOf<PersonalStage>()
        for (week in plan.weeks) for (day in week.days) {
            val sets = mutableListOf<BenchSetPlan>()
            for (row in day.exercises) {
                if (row.benchSession != null && lift == "bench") {
                    sets.addAll(wave.firstOrNull { it.id == row.benchSession }?.sets.orEmpty())
                } else if (liftID(row.name.substringBefore(" · ")) == lift && row.load is LoadPrescription.Kilograms) {
                    val weight = row.load.value
                    repeat(row.sets) {
                        sets.add(BenchSetPlan(sets.size + 1, weight / maximum, weight, row.reps, BenchSetKind.NORMAL))
                    }
                }
            }
            if (sets.isNotEmpty()) result.add(PersonalStage(source, week.number, day.number, sets))
        }
        return result
    }
}

@Serializable
data class PersonalStage(val source: String, val week: Int, val day: Int, val sets: List<BenchSetPlan>) {
    val mixed: Boolean get() = sets.any { it.kind.isSpecial || it.weight != sets.first().weight || it.reps != sets.first().reps }

    fun applying(row: ExercisePrescription): ExercisePrescription {
        val first = sets.firstOrNull() ?: return row
        return row.copy(sets = sets.size, reps = first.reps, load = LoadPrescription.Kilograms(first.weight), personal = this)
    }
}

fun ProgramProfile.personalRule(lift: String): PersonalRule? =
    if (programKind == TrainingProgramKind.CUSTOM) customProgram?.liftRules?.firstOrNull { it.lift == lift } else null

fun ProgramProfile.currentPersonal(rows: List<ExercisePrescription>, week: Int, day: Int): List<ExercisePrescription> {
    if (programKind != TrainingProgramKind.CUSTOM || week == ProgramProfile.FREE_WEEK ||
        customProgram?.liftRules.isNullOrEmpty() || isCompleted(week, day)) return rows
    val used = mutableSetOf<String>()
    return rows.map { row ->
        val lift = PersonalRule.liftID(row.name) ?: return@map row
        val rule = personalRule(lift) ?: return@map row
        if (!used.add(lift)) return@map row
        rule.stages().getOrNull(rule.completed.size)?.applying(row) ?: row
    }
}

fun ProgramProfile.applyingPersonal(plan: WorkoutPlan): WorkoutPlan {
    val rules = customProgram?.liftRules ?: return plan
    if (programKind != TrainingProgramKind.CUSTOM || rules.isEmpty()) return plan
    val stages = rules.associate { it.lift to it.stages() }
    val cursor = rules.associate { it.lift to it.completed.size }.toMutableMap()
    val completed = completedDayKeys.toSet()
    val firstWeek = plan.weeks.lastOrNull { week ->
        week.days.any { dayKey(week.number, it.number) in completed }
    }?.number ?: 1
    return plan.copy(weeks = plan.weeks.map { week ->
        week.copy(days = week.days.map { day ->
            val key = dayKey(week.number, day.number)
            val done = key in completed
            val used = mutableSetOf<String>()
            day.copy(exercises = day.exercises.map rows@{ row ->
                val lift = PersonalRule.liftID(row.name) ?: return@rows row
                val index = (if (done) personalRule(lift)?.completed?.indexOf(key) else cursor[lift]) ?: return@rows row
                val stage = stages[lift]?.getOrNull(index) ?: return@rows row
                if (!used.add(lift)) return@rows row
                if (!done && week.number >= firstWeek && !isSkipped(week.number, day.number)) cursor[lift] = index + 1
                stage.applying(row)
            })
        })
    })
}
