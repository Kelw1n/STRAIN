package com.texasprogram.app.model

data class LiftProgress(
    val rule: PersonalRule, val stages: List<PersonalStage>, val finishWeek: Int?,
    val available: Int, val paused: Boolean
) {
    val name get() = when (rule.lift) {
        "bench" -> "Жим лёжа"
        "squat" -> "Приседания"
        else -> "Становая тяга"
    }
    val done get() = minOf(rule.completed.size, stages.size)
    val finished get() = stages.isNotEmpty() && done == stages.size
    val next get() = stages.getOrNull(done)
}

val ProgramProfile.flexibleCycle: Boolean
    get() = programKind == TrainingProgramKind.FULL_BODY || programKind == TrainingProgramKind.UPPER_LOWER ||
        (programKind == TrainingProgramKind.CUSTOM && customProgram != null)

val ProgramProfile.minimumCycleWeeks: Int
    get() {
        val records = (setLog.keys + setProgress.keys).map { it.substringBefore('|') }.toSet() +
            workoutNotes.keys + completedDayKeys + completionLog.map { it.key }
        var minimum = maxOf(currentWeek, activeSkips.maxOfOrNull { it.week } ?: 1)
        if (programKind == TrainingProgramKind.UPPER_LOWER)
            minimum = maxOf(minimum, ((completedBenchSessions.maxOrNull() ?: 0) + 1) / 2)
        for (week in workoutPlan.weeks) {
            if (week.number > minimum && (liftReports.any { it.key == reportKey(week.number) } ||
                    week.days.any { dayKey(week.number, it.number) in records })) minimum = week.number
        }
        return minOf(workoutPlan.weeks.size, minimum)
    }

fun ProgramProfile.extendedEdits(last: Int): List<PlanEdit> {
    if (cycleWeeks != null || last !in 1..51) return planEdits
    return planEdits.map { edit ->
        val weeks = edit.includedWeeks
        if (edit.week != null || edit.isPeaking || weeks == null) return@map edit
        val end = weeks.maxOrNull() ?: return@map edit
        if (end > last) return@map edit
        if (end < last) {
            if (edit.kind != PlanEditKind.ADD) return@map edit
            val row = edit.addedRowID ?: edit.id
            val overrides = planEdits.filter {
                it.kind == PlanEditKind.ADD && !it.isPeaking && it.day == edit.day && (it.addedRowID ?: it.id) == row
            }
            if (!((end + 1)..last).all { week ->
                overrides.any { it.week == week && it.matches(week, edit.day, false) }
            }) return@map edit
        }
        edit.copy(includedWeeks = weeks + ((last + 1)..52))
    }
}

fun ProgramProfile.resizeCycle(count: Int): ProgramProfile {
    if (!flexibleCycle || count !in 1..52 || count < minimumCycleWeeks) return this
    val old = workoutPlan.weeks.size
    if (old == count) return this
    val edits = extendedEdits(old)
    return if (programKind == TrainingProgramKind.CUSTOM)
        copy(cycleWeeks = count, planEdits = edits, customProgram = customProgram?.copy(weeks = count))
    else copy(planEdits = edits, cycleWeeks = count)
}

fun ProgramProfile.rulesToPause(program: CustomProgram?): List<PersonalRule>? {
    val saved = pausedRules.orEmpty().associateBy { it.lift }.toMutableMap()
    for (rule in customProgram?.liftRules.orEmpty()) {
        saved.remove(rule.lift)
        if (rule.completed.size < rule.stages().size) saved[rule.lift] = rule
    }
    program?.liftRules.orEmpty().forEach { saved.remove(it.lift) }
    return saved.values.toList().takeIf { it.isNotEmpty() }
}

fun ProgramProfile.withPlanRule(lift: String, value: PersonalRule?): ProgramProfile {
    val custom = customProgram ?: return this
    if (programKind != TrainingProgramKind.CUSTOM) return this
    val rules = custom.liftRules.orEmpty().filterNot { it.lift == lift } + listOfNotNull(value)
    return copy(customProgram = custom.copy(liftRules = rules.takeIf { it.isNotEmpty() }),
        pausedRules = pausedRules?.filterNot { it.lift == lift })
}

// Прогноз до 52-й недели учитывает разовые изменения и пропуски.
fun ProgramProfile.liftProgress(proposed: PersonalRule? = null): List<LiftProgress> {
    val program = customProgram ?: return emptyList()
    if (programKind != TrainingProgramKind.CUSTOM) return emptyList()
    val rules = program.liftRules.orEmpty().filterNot { it.lift == proposed?.lift } + listOfNotNull(proposed)
    val active = rules.map { it.lift }.toSet()
    val all = rules + pausedRules.orEmpty().filterNot { it.lift in active }
    if (all.isEmpty()) return emptyList()
    val floor = schedulingFloorWeek()
    val projection = applyEdits(program.copy(weeks = 52).plan, extendedEdits(program.weeks))
    val done = completedDayKeys.toSet()
    val slots = mutableMapOf<String, MutableList<Int>>()
    for (week in projection.weeks) {
        if (week.number < floor) continue
        for (day in week.days) {
            if (dayKey(week.number, day.number) in done || isSkipped(week.number, day.number)) continue
            for (lift in day.exercises.mapNotNull { PersonalRule.liftID(it.name) }.toSet())
                slots.getOrPut(lift) { mutableListOf() }.add(week.number)
        }
    }
    return all.map { rule ->
        val stages = rule.stages()
        val weeks = slots[rule.lift].orEmpty()
        LiftProgress(rule, stages, weeks.getOrNull(stages.size - rule.completed.size - 1), weeks.size, rule.lift !in active)
    }
}

val CustomProgram.suggestedCycle: Int?
    get() = liftRules.orEmpty().mapNotNull { rule ->
        val frequency = days.count { day -> day.exercises.any { PersonalRule.liftID(it.name) == rule.lift } }
        if (frequency == 0) return@mapNotNull null
        val left = (rule.stages().size - rule.completed.size).coerceAtLeast(0)
        (left + frequency - 1) / frequency
    }.maxOrNull()?.takeIf { it > weeks }

fun ProgramProfile.suggestedCycle(rule: PersonalRule? = null): Int? =
    liftProgress(rule).filter { !it.paused && !it.finished }.maxOfOrNull { it.finishWeek ?: 53 }
        ?.takeIf { it > workoutPlan.weeks.size }
