package com.texasprogram.app.model

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID

/// Что пользователь сделал с упражнением в дне программы.
/// Имена в файле совпадают с iOS-версией, чтобы копия читалась на обеих платформах.
@Serializable
enum class PlanEditKind {
    /// Своё упражнение добавлено в конец дня.
    @SerialName("add") ADD,

    /// Упражнение программы заменено своим — на том же месте в списке.
    @SerialName("replace") REPLACE,

    /// Упражнение программы убрано из дня.
    @SerialName("hide") HIDE,

    /// Свой порядок упражнений внутри дня.
    @SerialName("order") ORDER,
    @SerialName("superset") SUPERSET
}

/// Насколько далеко расходится правка.
enum class PlanEditScope(val title: String) {
    /// Одна конкретная тренировка: эта неделя, этот день.
    SINGLE("Только эта"),

    /// Этот день во всех неделях программы.
    EVERY_WEEK("Каждую неделю");

    val explanation: String
        get() = when (this) {
            SINGLE -> "Изменится только эта тренировка. Остальные недели останутся как были."
            EVERY_WEEK -> "Изменится этот день начиная с выбранной недели. Завершённые тренировки и их записи сохранятся."
        }
}

/** Commit only upcoming occurrences of a draft operation; retain past edits and all recorded sets. */
fun ProgramProfile.hasSamePlanSettings(other: ProgramProfile): Boolean {
    fun key(profile: ProgramProfile) = with(profile) {
        listOf(programKind, cycleNumber, cycleStartedEpochDay, squat5RM, bench5RM, deadlift5RM, level, pull, arms, core,
            back, press, isPeaking, peakSquat5RM, peakBench5RM, peakDeadlift5RM, cycleWeeks, customProgram, fullBodyLevel,
            euthanasiaInput, autoregulationEnabled, liftReports, weightSteps, defaultWeightStep, skipped, deloadWeek)
    }
    return key(this) == key(other)
}

fun ProgramProfile.restrictedPlanEdits(before: List<PlanEdit>, after: List<PlanEdit>, week: Int, day: Int, scope: PlanEditScope): List<PlanEdit> {
    val allWeeks = if (cycleWeeks != null && flexibleCycle) (1..52).toList() else generatedPlan.weeks.map { it.number }
    val affected = allWeeks.filter {
        (if (scope == PlanEditScope.SINGLE) it == week else it >= week) && !isCompleted(it, day)
    }.toSet()
    if (affected.isEmpty()) return before
    val retained = before.mapNotNull { edit ->
        if (edit in after) edit else {
            val weeks = allWeeks.filter { edit.matches(it, edit.day, edit.isPeaking) && it !in affected }
            if (weeks.isEmpty()) null else edit.copy(includedWeeks = weeks)
        }
    }
    val added = after.filterNot { it in before }.mapNotNull { edit ->
        val weeks = allWeeks.filter { it in affected && edit.matches(it, day, isPeaking) }
        if (weeks.isEmpty()) null else edit.copy(includedWeeks = weeks)
    }
    return retained + added
}

fun ProgramProfile.updatingAddition(old: PlanEdit, value: PlanEdit, week: Int, scope: PlanEditScope): List<PlanEdit> {
    if (old.scope == scope && old.name == value.name && old.sets == value.sets && old.reps == value.reps &&
        old.kilograms == value.kilograms && old.loadText == value.loadText) return planEdits
    val rowID = old.addedRowID ?: old.id
    val weeks = if (cycleWeeks != null && flexibleCycle) (1..52).toList() else generatedPlan.weeks.map { it.number }
    val affected = weeks.filter { (if (scope == PlanEditScope.SINGLE) it == week else it >= week) && !isCompleted(it, old.day) }
    if (affected.isEmpty()) return planEdits
    val result = mutableListOf<PlanEdit>()
    for (edit in planEdits) {
        if (edit.kind != PlanEditKind.ADD || edit.day != old.day || edit.isPeaking != old.isPeaking ||
            (edit.addedRowID ?: edit.id) != rowID) {
            result.add(edit)
            continue
        }
        val active = weeks.filter { edit.matches(it, old.day, old.isPeaking) }
        val remaining = active.filterNot { it in affected }
        if (remaining.size == active.size) result.add(edit)
        else if (remaining.isNotEmpty()) result.add(edit.copy(includedWeeks = remaining))
        if (edit.id == old.id) result.add(value.copy(addedRowID = rowID, includedWeeks = affected))
    }
    return result
}

/// Пользовательская правка дня программы.
///
/// Правки хранятся в профиле, а не в готовом плане: план пересчитывается заново
/// при каждом изменении максимумов, и всё, что лежало бы внутри него, терялось бы.
@Serializable
data class PlanEdit(
    /// Он же идентификатор упражнения, если правка добавляет своё. Префикс
    /// отделяет свои упражнения от программных, у которых ключ — имя.
    val id: String = "custom-" + UUID.randomUUID().toString(),
    val kind: PlanEditKind,
    /// Номер дня программы: 1…3 у «Техаса», 1…4 у «Верх / Низ».
    val day: Int,
    /// Неделя разовой правки. `null` — правка действует во всех неделях.
    val week: Int? = null,
    /// Пикирование нумерует недели с единицы, поэтому его правки лежат отдельно.
    val isPeaking: Boolean = false,
    /// Что заменяем или прячем — ключ упражнения программы, то есть его имя.
    @SerialName("targetID") val targetKey: String? = null,
    /// Своё упражнение. У HIDE не используется.
    val name: String = "",
    val sets: Int = 3,
    val reps: String = "8–12",
    /// Конкретный вес в килограммах, если он задан.
    val kilograms: Double? = null,
    /// Свободная подпись нагрузки, когда веса нет: «RPE 8», «до отказа».
    val loadText: String? = null,
    /// Порядок упражнений дня для правки вида ORDER. Ключи, которых в списке
    /// нет, остаются в конце: план мог измениться после перестановки.
    val order: List<String>? = null,
    val includedWeeks: List<Int>? = null,
    /// Общий ключ строки в порядке, суперсетах и журнале для разных версий по неделям.
    val addedRowID: String? = null
) {
    val scope: PlanEditScope
        get() = if (week == null) PlanEditScope.EVERY_WEEK else PlanEditScope.SINGLE

    /// Действует ли правка на конкретную тренировку.
    fun matches(week: Int, day: Int, isPeaking: Boolean): Boolean {
        if (this.day != day || this.isPeaking != isPeaking) return false
        if (includedWeeks != null && week !in includedWeeks) return false
        return this.week == null || this.week == week
    }

    /// Нагрузка: сначала точный вес, потом подпись, иначе RPE по умолчанию.
    val load: LoadPrescription
        get() {
            if (kilograms != null) return LoadPrescription.Kilograms(kilograms)
            if (!loadText.isNullOrBlank()) return LoadPrescription.RepRange(loadText)
            return LoadPrescription.Rpe("RPE 8")
        }

    /// Упражнение, которое встанет в план.
    val prescription: ExercisePrescription
        get() = ExercisePrescription(
            name = name,
            sets = sets,
            reps = reps,
            load = load,
            isOptional = true,
            id = if (kind == PlanEditKind.ADD) addedRowID ?: id else id
        )

    /// Короткое описание для списка правок.
    val summary: String
        get() = when (kind) {
            PlanEditKind.HIDE -> "Убрано"
            PlanEditKind.REPLACE -> "Заменено на «$name»"
            PlanEditKind.ADD -> "Добавлено «$name»"
            PlanEditKind.ORDER -> "Свой порядок"
            PlanEditKind.SUPERSET -> "Суперсет"
        }

    val detail: String
        get() = (if (sets > 0) "$sets × $reps" else reps) + " · " + load.displayText
}
