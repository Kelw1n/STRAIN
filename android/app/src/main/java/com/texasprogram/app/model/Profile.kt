package com.texasprogram.app.model

import com.texasprogram.app.service.FullBodyCalculator
import com.texasprogram.app.service.EuthanasiaCalculator
import com.texasprogram.app.service.EuthanasiaInput
import com.texasprogram.app.service.FullBodyLevel
import com.texasprogram.app.service.ProTexasCalculator
import com.texasprogram.app.service.ProgramCalculator
import com.texasprogram.app.service.RuDate
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.UpperLowerCalculator
import com.texasprogram.app.service.WorkoutSchedule
import com.texasprogram.app.service.WorkoutScheduler
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.util.UUID

/// Кэш планов: кэшируется по ID профиля, чтобы смена профиля или просмотр друга не выбивали кэш.
private object PlanCache {
    private val cache = java.util.concurrent.ConcurrentHashMap<String, Pair<Any, WorkoutPlan>>()

    fun resolve(profileId: String, newKey: Any, build: () -> WorkoutPlan): WorkoutPlan {
        val entry = cache[profileId]
        if (entry != null && entry.first == newKey) return entry.second
        val built = build()
        cache[profileId] = Pair(newKey, built)
        return built
    }
}

@Serializable
data class ProgramProfile(
    val id: String = UUID.randomUUID().toString(),
    val name: String = "Профиль",
    val createdAtEpochDay: Long = LocalDate.now().toEpochDay(),
    val programKind: TrainingProgramKind = TrainingProgramKind.TEXAS,
    val squat5RM: Double = 100.0,
    val bench5RM: Double = 100.0,
    val deadlift5RM: Double = 100.0,
    val level: TrainingLevel = TrainingLevel.BEGINNER,
    val pull: String? = null,
    val arms: String? = null,
    val core: String? = null,
    val back: String? = null,
    val press: String? = null,
    val completedDayKeys: List<String> = emptyList(),
    val completedBenchSessions: List<Int> = emptyList(),
    /// Когда какая тренировка была отмечена и с какими весами — основа графика.
    val completionLog: List<CompletionRecord> = emptyList(),
    /// Сколько подходов закрыто: ключ «деньПлана|названиеУпражнения».
    val setProgress: Map<String, Int> = emptyMap(),
    /// Длительность отдыха, который запускается сам после отметки подхода.
    val defaultRestSeconds: Int = 180,
    /// Дни недели тренировок в нумерации Calendar (1 — воскресенье). Пусто — значения по умолчанию.
    val scheduleWeekdays: List<Int> = emptyList(),
    /// Привязка недели плана к календарю больше не используется: оба режима считают
    /// даты от сегодняшнего дня. Поля оставлены, чтобы не ломать сохранённые профили.
    val scheduleAnchorWeek: Int = 0,
    val scheduleAnchorEpochDay: Long? = null,
    /// Как план ложится на календарь. Поле новое: у сохранённых профилей подставится
    /// значение по умолчанию, то есть режим по дням недели.
    val scheduleMode: ScheduleMode = ScheduleMode.WEEKDAY,
    /// Дата последней отметки: по ней видно, что сегодня уже тренировались.
    val lastCompletionEpochDay: Long? = null,
    val cycleStartedEpochDay: Long = LocalDate.now().toEpochDay(),
    val peakingActive: Boolean = false,
    val peakSquat5RM: Double? = null,
    val peakBench5RM: Double? = null,
    val peakDeadlift5RM: Double? = null,
    /// Свои упражнения и правки дней. Поле новое: у сохранённых профилей
    /// подставится пустой список, и план останется прежним.
    val planEdits: List<PlanEdit> = emptyList(),
    /// Что реально сделано в подходе: ключ «деньПлана|упражнение|номерПодхода».
    val setLog: Map<String, SetEntry> = emptyMap(),
    /// Пропущенные тренировки.
    val skipped: List<SkippedWorkout> = emptyList(),
    /// Не гасить экран, пока открыта тренировка.
    val keepScreenOn: Boolean = true,
    /// Какой проход программы идёт. Первый цикл ключи не меняет.
    val cycleNumber: Int = 1,
    /// Своя программа, если выбран этот вид. У остальных не используется.
    val cycleWeeks: Int? = null,
    val pausedRules: List<PersonalRule>? = null,
    val customProgram: CustomProgram? = null,
    /// Стаж для фулбади: от него зависит схема прогрессии.
    val fullBodyLevel: FullBodyLevel = FullBodyLevel.ABOUT_YEAR,
    /// Вход «Эвтаназии»: три движения с тестами. У остальных программ не используется.
    val euthanasiaInput: EuthanasiaInput? = null,
    /// Подстраивать ли веса под то, как прошёл тяжёлый день.
    /// По умолчанию выключено: классический техас линеен по замыслу.
    val autoregulationEnabled: Boolean = false,
    /// Оценки тяжёлых дней по движениям.
    val liftReports: List<LiftReport> = emptyList(),
    /// Заметка к тренировке: ключ дня плана.
    val workoutNotes: Map<String, String> = emptyMap(),
    /// Липкие заметки к конкретным упражнениям (техника, настройки тренажёра), по нормализованному названию.
    val exerciseNotes: Map<String, String> = emptyMap(),
    val pastExerciseNames: Map<String, String>? = null,
    /// Замеры веса тела, по одному на дату.
    val bodyWeightLog: List<BodyWeightEntry> = emptyList(),
    /// Обхваты тела (талия, грудь, бицепс, бедро), по одному на дату.
    val bodyMeasurements: List<BodyMeasurementEntry> = emptyList(),
    /// Опыт за места в законченных челленджах: один раз за каждый челлендж.
    val challengeAwards: List<ChallengeAward> = emptyList(),
    /// Свои упражнения библиотеки.
    val customExercises: List<LibraryExercise> = emptyList(),
    /// «Мои тренировки» — шаблоны, которые запускаются в любой день.
    val workoutTemplates: List<WorkoutTemplate> = emptyList(),
    /// Тренировки вне программы: по шаблону, из каталога или пустые.
    val freeWorkouts: List<FreeWorkoutDay> = emptyList(),
    /// Вести ли рабочий вес подсобки по записям прошлых тренировок.
    val accessoryProgressionEnabled: Boolean = true,
    /// Шаг прибавки по упражнениям: ключ — нормализованное название.
    /// Нет записи — общий шаг зала. Нужен там, где мелких блинов нет
    /// (жим лёжа, тренажёр с плитками по 5 кг) или, наоборот, шаг мельче.
    val weightSteps: Map<String, Double> = emptyMap(),
    /// Шаг для всех упражнений без своего: зависит от самых мелких блинов в зале.
    /// По умолчанию 2,5 кг — пара блинов по 1,25.
    val defaultWeightStep: Double = AccessoryHint.STEP,
    /// Застой, который человек решил не сбрасывать: упражнение → вес.
    val stallDismissed: Map<String, Double> = emptyMap(),
    /// Напоминание о тренировке в дни расписания.
    val reminderEnabled: Boolean = false,
    /// Время тренировки (и напоминания «в начале») по умолчанию — для всех дней.
    val reminderHour: Int = 18,
    val reminderMinute: Int = 0,
    /// Своё время у каждого дня: номер дня недели строкой → минуты от полуночи.
    val trainingTimes: Map<String, Int> = emptyMap(),
    /// За сколько минут до тренировки напоминать: 0 — в её начале. До трёх.
    val reminderOffsets: List<Int> = listOf(0),
    /// Срок цели: с какого дня и на сколько месяцев. 0 месяцев — без срока.
    val goalStartEpochDay: Long? = null,
    val goalMonths: Int = 0,
    /// Режим паузы (отпуск / болезнь): замораживает серию недель и отключает напоминания.
    val pauseStartEpochDay: Long? = null,
    val pauseReason: SkipReason? = null,
    val frozenWeeks: List<String> = emptyList(),
    /// Номер недели текущего цикла в разгрузке (−20% весов).
    val deloadWeek: Int? = null,
    val deloadAccessoryWeights: Map<String, Double>? = null,
    /// Перенос сегодняшней тренировки на следующий день.
    val deferredEpochDay: Long? = null
) {

    // MARK: - Входные данные и план

    val input: ProgramInput
        get() = ProgramInput(squat5RM, bench5RM, deadlift5RM, level, pull, arms, core, back, press)

    val upperLowerInput: UpperLowerInput
        get() = UpperLowerInput(squat5RM, bench5RM, deadlift5RM)

    /// Идёт ли пиковый цикл. Только «Техас» — у «Верх / Низ» пикирования нет.
    val isPeaking: Boolean
        get() = programKind == TrainingProgramKind.TEXAS && peakingActive

    /// План программы с наложенными пользовательскими правками.
    /// Правки входят в ключ кэша: иначе добавленное упражнение не появилось бы,
    /// пока не поменяются максимумы.
    ///
    /// Профиль неизменяемый, поэтому план считается один раз на экземпляр:
    /// раньше ключ кэша из двадцати полей собирался и сравнивался при каждом
    /// обращении, а экраны обращаются к плану десятки раз за перерисовку.
    /// Общий кэш остаётся — новый экземпляр с теми же входными данными
    /// (поменяли, например, время отдыха) берёт готовый план.
    val workoutPlan: WorkoutPlan by lazy(LazyThreadSafetyMode.PUBLICATION) {
        val key = listOf(programKind, cycleNumber, cycleStartedEpochDay, squat5RM, bench5RM, deadlift5RM, level, pull, arms, core, back, press, isPeaking, peakSquat5RM, peakBench5RM, peakDeadlift5RM, planEdits, skipped, cycleWeeks, customProgram, if (!customProgram?.liftRules.isNullOrEmpty()) completedDayKeys else null, fullBodyLevel, euthanasiaInput, autoregulationEnabled, liftReports, weightSteps, defaultWeightStep, deloadWeek, deferredEpochDay)
        // Порядок обязателен: сначала задержка подменяет неделю расчёта, потом
        // правки подставляют свои упражнения. Наоборот задержка стёрла бы
        // то, что пользователь вписал руками.
        PlanCache.resolve(id, key) { applyingPersonal(applySteps(applyDeload(applyEdits(applyAutoregulation(applyHolds(generatedPlan)))))) }
    }

    /// Расписание на сегодня — тоже один раз на экземпляр и дату.
    @kotlinx.serialization.Transient
    private var scheduleMemo: Pair<LocalDate, WorkoutSchedule>? = null

    /// История движений: экран тренировки и истории спрашивают её на каждое упражнение.
    @kotlinx.serialization.Transient
    private val historyMemo = java.util.concurrent.ConcurrentHashMap<String, List<ExerciseHistoryPoint>>()

    /// Чистый расчёт без правок — нужен экрану настройки, чтобы показать,
    /// что именно программа предлагала до вмешательства.
    val generatedPlan: WorkoutPlan
        get() = when (programKind) {
            TrainingProgramKind.TEXAS ->
                if (isPeaking) ProgramCalculator.generatePeaking(peakingInput)
                else ProgramCalculator.generate(input)
            TrainingProgramKind.UPPER_LOWER -> UpperLowerCalculator.generate(upperLowerInput, cycleWeeks ?: 7)
            TrainingProgramKind.FULL_BODY -> FullBodyCalculator.generate(input, fullBodyLevel, cycleWeeks ?: 12)
            TrainingProgramKind.PRO_TEXAS -> ProTexasCalculator.generate(input)
            TrainingProgramKind.EUTHANASIA ->
                euthanasiaInput?.let { EuthanasiaCalculator.generate(it) } ?: WorkoutPlan(emptyList(), false)
            TrainingProgramKind.CUSTOM -> customProgram?.plan ?: WorkoutPlan(emptyList(), false)
        }

    // MARK: - Шаг прибавки

    fun weightStep(name: String): Double = weightSteps[weightStepKey(name)] ?: defaultWeightStep

    /// Свой ли шаг у упражнения.
    fun hasOwnWeightStep(name: String): Boolean = weightSteps.containsKey(weightStepKey(name))

    /// Шаг, совпадающий с общим, не храним: поменяешь общий — упражнение пойдёт за ним.
    fun setWeightStep(step: Double, name: String): ProgramProfile {
        val key = weightStepKey(name)
        val next = if (step == defaultWeightStep || step <= 0) weightSteps - key else weightSteps + (key to step)
        return copy(weightSteps = next)
    }

    /// Веса программы для упражнений со своим шагом: 82,5 в жиме при шаге 5 кг
    /// не повесить, поэтому план показывает 80.
    private fun applySteps(plan: WorkoutPlan): WorkoutPlan {
        // Обычный зал и ни одного своего шага — план ровно тот, что посчитала программа.
        if (weightSteps.isEmpty() && defaultWeightStep == AccessoryHint.STEP) return plan
        return plan.copy(weeks = plan.weeks.map { week ->
            week.copy(days = week.days.map { day ->
                day.copy(exercises = day.exercises.map { exercise ->
                    val load = exercise.load as? LoadPrescription.Kilograms ?: return@map exercise
                    val step = weightStep(exercise.name)
                    // Программа считает с шагом 2,5 — такие веса и так вешаются.
                    if (step == AccessoryHint.STEP) return@map exercise
                    val rounded = roundWeight(load.value, step)
                    if (rounded == load.value) exercise else exercise.copy(load = LoadPrescription.Kilograms(rounded))
                })
            })
        })
    }

    internal fun applyEdits(plan: WorkoutPlan, planEdits: List<PlanEdit> = this.planEdits): WorkoutPlan {
        // Быстрый выход: у профиля без правок расчёт остаётся прежним.
        if (planEdits.isEmpty()) return plan
        val peaking = isPeaking
        return plan.copy(weeks = plan.weeks.map { week ->
            week.copy(days = week.days.map { day ->
                val edits = planEdits.filter { it.matches(week.number, day.number, peaking) }
                if (edits.isEmpty()) return@map day
                val list = day.exercises.toMutableList()
                // Порядок важен: сначала убираем и заменяем упражнения программы,
                // и только потом дописываем свои — иначе замена могла бы попасть
                // на только что добавленное упражнение.
                edits.filter { it.kind == PlanEditKind.HIDE }.forEach { edit ->
                    list.removeAll { it.key == edit.targetKey }
                }
                edits.filter { it.kind == PlanEditKind.REPLACE }.forEach { edit ->
                    val index = list.indexOfFirst { it.key == edit.targetKey }
                    if (index >= 0) list[index] = edit.prescription
                }
                edits.filter { it.kind == PlanEditKind.ADD }.forEach { list.add(it.prescription) }
                // Своё добавленное меняют прямо в тренировке («тренажёр занят») —
                // такая замена находит цель только теперь. Уже применённые
                // свою цель здесь не найдут и ничего не тронут.
                edits.filter { it.kind == PlanEditKind.REPLACE }.forEach { edit ->
                    val index = list.indexOfFirst { it.key == edit.targetKey }
                    if (index >= 0) list[index] = edit.prescription
                }
                edits.filter { it.kind == PlanEditKind.HIDE }.forEach { edit -> list.removeAll { it.key == edit.targetKey } }
                // Порядок применяем последним: к этому моменту состав дня уже
                // окончательный. Упражнения вне списка идут в конец — их могли
                // добавить после перестановки. sortedBy устойчива, поэтому свой
                // ряд они сохранят.
                val order = edits.lastOrNull { it.kind == PlanEditKind.ORDER }?.order
                val sorted = if (order != null) {
                    val rank = order.withIndex().associate { (index, key) -> key to index }
                    list.sortedBy { rank[it.key] ?: Int.MAX_VALUE }
                } else list
                day.copy(exercises = sorted.map { exercise ->
                    val group = edits.lastOrNull { it.kind == PlanEditKind.SUPERSET && exercise.key in it.order.orEmpty() &&
                        sorted.count { member -> member.key in it.order.orEmpty() } >= 2 }
                    if (group == null) exercise else exercise.copy(supersetID = group.id)
                })
            })
        })
    }

    /// Время и усилие уже отмеченной тренировки. День мог закрыться раньше —
    /// отметкой на «Сегодня» или последним подходом, — а итог пришёл с экрана
    /// завершения; без этого он терялся, и в истории не было ни времени, ни усилия.
    fun withWorkoutSummary(week: Int, day: Int, durationSeconds: Int?, effort: String?): ProgramProfile {
        val key = dayKey(week, day)
        if (completionLog.none { it.key == key }) {
            val today = LocalDate.now()
            val base = if (week == FREE_WEEK || isCompleted(week, day)) this else setDayCompleted(week, day, true)
            return base.copy(
                lastCompletionEpochDay = maxOf(base.lastCompletionEpochDay ?: today.toEpochDay(), today.toEpochDay()),
                deferredEpochDay = null
            ).recordCompletion(week, day, today, durationSeconds, effort)
        }
        return copy(completionLog = completionLog.map {
            if (it.key == key) it.copy(durationSeconds = durationSeconds ?: it.durationSeconds, effort = effort ?: it.effort) else it
        })
    }

    /// Обновляет запись истории, если день уже отмечен: факт мог появиться позже.
    /// Дату оставляем исходную — тренировка была тогда, а не в момент правки.
    private fun refreshCompletion(week: Int, day: Int): ProgramProfile {
        if (week == FREE_WEEK || !isCompleted(week, day)) return this
        val key = dayKey(week, day)
        if (completionLog.none { it.key == key }) return this
        val actualSquat = actualWeight(week, day, listOf("Приседания", "Приседания со штангой"))
        val actualBench = actualWeight(week, day, listOf("Жим лёжа"))
        val actualDeadlift = actualWeight(week, day, listOf("Становая тяга"))
        return copy(completionLog = completionLog.map { record ->
            if (record.key == key) record.copy(actualSquat = actualSquat, actualBench = actualBench, actualDeadlift = actualDeadlift)
            else record
        })
    }

    // MARK: - Пространство имён отметок

    /// Номер цикла и пиковый режим. Первый цикл ничего не добавляет —
    /// ключи сохранённых профилей остаются прежними, миграция не нужна.
    val keyPrefix: String
        get() {
            val cycle = if (cycleNumber > 1) "c$cycleNumber-" else ""
            return if (isPeaking) cycle + "peak-" else cycle
        }

    /// Принадлежит ли ключ текущему пространству.
    ///
    /// Одной проверки префикса мало: у пустого префикса «peak-1-1» тоже
    /// начинается с него, а у «c2-» внутри может лежать пиковый ключ.
    fun isOwnKey(key: String): Boolean {
        if (key.startsWith("free-") || !key.startsWith(keyPrefix)) return false
        val rest = key.removePrefix(keyPrefix)
        return !rest.contains("peak-") && !rest.startsWith("c")
    }

    // MARK: - Авторегуляция

    /// Умеет ли программа подстраиваться. Механизм завязан на тяжёлый день,
    /// поэтому работает там, где он есть: у обоих техасов.
    val supportsAutoregulation: Boolean
        get() = programKind == TrainingProgramKind.TEXAS || programKind == TrainingProgramKind.PRO_TEXAS

    private val autoregulationActive: Boolean get() = autoregulationEnabled && supportsAutoregulation

    /// Ключ оценки: то же пространство имён, что у отметок, плюс номер недели.
    fun reportKey(week: Int): String = keyPrefix + week

    fun report(lift: MainLift, week: Int): LiftReport? =
        liftReports.firstOrNull { it.key == reportKey(week) && it.lift == lift }

    fun reports(week: Int): List<LiftReport> = liftReports.filter { it.key == reportKey(week) }

    fun setReport(lift: MainLift, week: Int, outcome: LiftOutcome, today: LocalDate = LocalDate.now()): ProgramProfile {
        val key = reportKey(week)
        return copy(
            liftReports = liftReports.filterNot { it.key == key && it.lift == lift } +
                LiftReport(key, lift, outcome, today.toEpochDay())
        )
    }

    fun clearReport(lift: MainLift, week: Int): ProgramProfile {
        val key = reportKey(week)
        return copy(liftReports = liftReports.filterNot { it.key == key && it.lift == lift })
    }

    /// Две неудачи подряд по движению — линейный рост кончился, пора сбрасывать цикл.
    fun isStalled(lift: MainLift, upTo: Int): Boolean {
        val recent = (1 until maxOf(upTo, 1)).mapNotNull { report(lift, it) }
        if (recent.size < 2) return false
        return recent.takeLast(2).all { it.outcome.isFailure }
    }

    val stalledLifts: List<MainLift>
        get() {
            if (!autoregulationActive) return emptyList()
            val weeks = generatedPlan.weeks.size + 1
            return MainLift.entries.filter { isStalled(it, weeks) }
        }

    /// Вес тяжёлого дня, каким его запланировал расчёт.
    private fun plannedIntensity(lift: MainLift, week: WorkoutWeekPlan): Double? {
        val day = week.days.lastOrNull() ?: return null
        val load = day.exercises.firstOrNull { it.name == lift.title }?.load
        return (load as? LoadPrescription.Kilograms)?.value
    }

    /// Вес тяжёлого дня с учётом того, как прошли прошлые недели.
    ///
    /// Недели без оценки идут с обычной прибавкой — поэтому включённый
    /// переключатель сам по себе план не меняет, пока не начнёшь отвечать.
    fun autoregulatedIntensity(lift: MainLift, week: Int, plan: WorkoutPlan): Double? {
        if ((1..maxOf(plan.weeks.size, 1)).none { report(lift, it) != null }) return null
        val first = plan.weeks.firstOrNull() ?: return null
        var value = plannedIntensity(lift, first) ?: return null
        for (earlier in 1 until maxOf(week, 1)) {
            val outcome = report(lift, earlier)?.outcome
            if (outcome != null) {
                value = outcome.next(value, lift.isUpper)
            } else {
                val prevPlan = plan.weeks.firstOrNull { it.number == earlier }?.let { plannedIntensity(lift, it) }
                val nextPlan = plan.weeks.firstOrNull { it.number == earlier + 1 }?.let { plannedIntensity(lift, it) }
                if (prevPlan != null && nextPlan != null) {
                    value = maxOf(0.0, value + (nextPlan - prevPlan))
                } else {
                    value += 2.5
                }
            }
        }
        return ProgramCalculator.roundToPlate(value)
    }

    /// Масштабирует веса недели так, чтобы тяжёлый день попал в нужное число.
    ///
    /// Остальные дни считаются процентами от тяжёлого, поэтому достаточно
    /// умножить их на то же отношение — арифметика остаётся в калькуляторе.
    private fun applyAutoregulation(plan: WorkoutPlan): WorkoutPlan {
        if (!autoregulationActive || liftReports.isEmpty()) return plan
        return plan.copy(weeks = plan.weeks.map { week ->
            val factors = mutableMapOf<String, Double>()
            for (lift in MainLift.entries) {
                val planned = plannedIntensity(lift, week) ?: continue
                if (planned <= 0) continue
                val target = autoregulatedIntensity(lift, week.number, plan) ?: continue
                if (target != planned) factors[lift.title] = target / planned
            }
            if (factors.isEmpty()) return@map week
            week.copy(days = week.days.map { day ->
                day.copy(exercises = day.exercises.map { exercise ->
                    val factor = factors[exercise.name]
                    val load = exercise.load
                    if (factor == null || load !is LoadPrescription.Kilograms) exercise
                    else exercise.copy(load = LoadPrescription.Kilograms(ProgramCalculator.roundToPlate(load.value * factor)))
                })
            })
        })
    }

    // MARK: - Заметки

    fun noteSlot(key: String): Pair<Int, Int>? {
        if (key.startsWith("free-")) {
            val day = key.removePrefix("free-").toIntOrNull() ?: return null
            return (FREE_WEEK to day).takeIf { key == freeKey(day) }
        }
        if (!isOwnKey(key)) return null
        val parts = key.removePrefix(keyPrefix).split("-")
        if (parts.size != 2) return null
        val week = parts[0].toIntOrNull() ?: return null
        val day = parts[1].toIntOrNull() ?: return null
        return (week to day).takeIf { key == dayKey(week, day) }
    }

    fun previousDaySlot(key: String): Pair<Int, Int>? {
        if (key.startsWith("free-") || isOwnKey(key)) return null
        val parts = key.split('-')
        if (parts.size < 2) return null
        val week = parts[parts.size - 2].toIntOrNull()?.takeIf { it > 0 } ?: return null
        val day = parts.last().toIntOrNull()?.takeIf { it > 0 } ?: return null
        return week to day
    }

    fun note(week: Int, day: Int): String = workoutNotes[dayKey(week, day)] ?: ""

    fun setNote(text: String, week: Int, day: Int): ProgramProfile {
        val key = dayKey(week, day)
        val trimmed = text.trim()
        return copy(workoutNotes = if (trimmed.isEmpty()) workoutNotes - key else workoutNotes + (key to trimmed))
    }

    fun exerciseNote(name: String): String = exerciseNotes[weightStepKey(name)] ?: ""

    fun withExerciseNote(name: String, text: String): ProgramProfile {
        val key = weightStepKey(name)
        val trimmed = text.trim()
        return copy(exerciseNotes = if (trimmed.isEmpty()) exerciseNotes - key else exerciseNotes + (key to trimmed))
    }

    /// Неделя, на которой человек сейчас: первая незакрытая неделя начиная с самой
    /// поздней недели, где уже есть выполненные тренировки.
    ///
    /// Если человек болел и пропустил дни в прошлой неделе без явной отметки пропуска,
    /// но уже тренируется на более поздней неделе (или полностью её закрыл) —
    /// старые дыры больше не держат текущую неделю.
    val currentWeek: Int
        get() {
            val weeks = workoutPlan.weeks
            if (weeks.isEmpty()) return 1
            val highestCompleted = weeks
                .filter { week -> week.days.any { isCompleted(week.number, it.number) } }
                .maxOfOrNull { it.number }
            val startWeek = highestCompleted ?: weeks.first().number
            val open = weeks.firstOrNull { week ->
                week.number >= startWeek &&
                    week.days.any { !isCompleted(week.number, it.number) && !isSkipped(week.number, it.number) }
            }
            return open?.number ?: weeks.last().number
        }

    /// Первая неделя, начиная с которой расписание подбирает невыполненные тренировки.
    ///
    /// Пропущенные без отметки дни в прошлых неделях (например, во время болезни) не
    /// перебивают текущую неделю. Если в самой текущей неделе уже выполнен финальный
    /// день (после него нет открытых дней) и это было в прошлой календарной неделе,
    /// расписание автоматически переходит к следующей неделе.
    fun schedulingFloorWeek(today: LocalDate = LocalDate.now()): Int {
        val weeks = workoutPlan.weeks
        if (weeks.isEmpty()) return 1
        val baseWeek = currentWeek
        val weekPlan = weeks.firstOrNull { it.number == baseWeek } ?: return baseWeek

        val hasOpenInBase = weekPlan.days.any { !isCompleted(baseWeek, it.number) && !isSkipped(baseWeek, it.number) }
        if (!hasOpenInBase) return baseWeek + 1

        val maxCompletedDay = weekPlan.days
            .filter { isCompleted(baseWeek, it.number) }
            .maxOfOrNull { it.number } ?: return baseWeek

        val hasOpenAfterLastDone = weekPlan.days.any {
            it.number > maxCompletedDay && !isCompleted(baseWeek, it.number) && !isSkipped(baseWeek, it.number)
        }
        if (hasOpenAfterLastDone) return baseWeek

        val currentWeekStart = RuDate.mondayOf(today)
        val lastDoneEpochDay = completionLog
            .filter { isOwnKey(it.key) && it.week == baseWeek }
            .maxOfOrNull { it.epochDay } ?: return baseWeek
        val lastDoneWeekStart = RuDate.mondayOf(LocalDate.ofEpochDay(lastDoneEpochDay))
        if (!lastDoneWeekStart.isBefore(currentWeekStart)) return baseWeek

        return weeks.firstOrNull { week ->
            week.number > baseWeek &&
                week.days.any { !isCompleted(week.number, it.number) && !isSkipped(week.number, it.number) }
        }?.number ?: (baseWeek + 1)
    }

    // MARK: - Пропущенные тренировки

    private fun isCurrentSkip(skip: SkippedWorkout): Boolean =
        skip.isPeaking == isPeaking && belongsToCurrentCycle(skip)

    private fun belongsToCurrentCycle(skip: SkippedWorkout): Boolean =
        skip.cycleNumber?.let { it == cycleNumber } ?: (cycleNumber == 1 || skip.epochDay >= cycleStartedEpochDay)

    fun isSkipped(week: Int, day: Int): Boolean =
        skipped.any { it.week == week && it.day == day && isCurrentSkip(it) }

    /// Сколько недель прогрессия стоит на месте к началу указанной недели.
    ///
    /// Считаем пропуски строго раньше этой недели: неделя, которую пропустили,
    /// должна остаться со своими весами, а замереть должна следующая.
    fun holdCount(before: Int): Int =
        skipped.filter { isCurrentSkip(it) && it.holdsProgression && it.week < before }
            .map { it.week }.toSet().size

    /// Какая неделя расчёта достаётся календарной неделе.
    fun effectiveWeek(week: Int): Int = maxOf(week - holdCount(week), 1)

    /// Задержка прогрессии: неделя берёт веса более ранней.
    ///
    /// Веса не пересчитываем формулой — подменяем упражнения нужной недели
    /// целиком. Так арифметика остаётся в одном месте, в самом калькуляторе.
    private fun applyHolds(plan: WorkoutPlan): WorkoutPlan {
        if (skipped.none { isCurrentSkip(it) && it.holdsProgression }) return plan
        val byNumber = plan.weeks.associateBy { it.number }
        return plan.copy(weeks = plan.weeks.map { week ->
            val source = effectiveWeek(week.number)
            val donor = byNumber[source]
            if (source == week.number || donor == null) return@map week
            val donorByNumber = donor.days.associateBy { it.number }
            // Номера и идентификаторы дней остаются своими: по ним считаются отметки.
            week.copy(days = week.days.map { own ->
                val borrowed = donorByNumber[own.number] ?: return@map own
                own.copy(exercises = borrowed.exercises)
            })
        })
    }

    private fun applyDeload(plan: WorkoutPlan): WorkoutPlan {
        val dw = deloadWeek ?: return plan
        return plan.copy(weeks = plan.weeks.map { week ->
            if (week.number != dw) return@map week
            week.copy(days = week.days.map { day ->
                day.copy(exercises = day.exercises.map { ex ->
                    val load = ex.load as? LoadPrescription.Kilograms ?: return@map ex
                    if (load.value <= 0) return@map ex
                    val light = deloadWeight(load.value, ex.name, week.number)
                    ex.copy(load = LoadPrescription.Kilograms(light))
                })
            })
        })
    }

    val isPaused: Boolean get() = pauseStartEpochDay != null
    val isDeloadActive: Boolean get() = deloadWeek == currentWeek

    fun deloadWeight(weight: Double, name: String, week: Int): Double {
        if (deloadWeek != week || weight <= 0) return weight
        val step = weightStep(name)
        return minOf(weight, maxOf(step, roundWeight(weight * 0.8, step)))
    }

    // Уже разгруженные подходы не становятся базой для повторного снижения.
    fun accessoryStartingWeight(name: String, week: Int, day: Int, fallback: Double): Double {
        if (deloadWeek == null) return fallback
        if (deloadWeek == week) deloadAccessoryWeights?.get(weightStepKey(name))?.let {
            return deloadWeight(it, name, week)
        }
        val previous = previousPoints(name, week, day)
        val regular = previous.filterNot { it.week == deloadWeek }
        val last = regular.lastOrNull() ?: previous.lastOrNull()
        val weight = last?.entries?.maxOfOrNull { it.weight } ?: fallback
        if (last?.week == deloadWeek) return deloadAccessoryWeights?.get(weightStepKey(name)) ?: weight
        return deloadWeight(weight, name, week)
    }

    private fun weekKey(date: LocalDate): String = RuDate.mondayOf(date).toString()

    fun isDeferredToday(today: LocalDate = LocalDate.now()): Boolean =
        deferredEpochDay?.let { it > today.toEpochDay() } ?: false

    fun deferTodayWorkout(today: LocalDate = LocalDate.now()): ProgramProfile =
        copy(
            deferredEpochDay = today.plusDays(1).toEpochDay(),
            scheduleMode = if (scheduleMode == ScheduleMode.WEEKDAY) ScheduleMode.QUEUE else scheduleMode
        )

    fun skippedOn(date: LocalDate = LocalDate.now()): Boolean {
        val dayEpoch = date.toEpochDay()
        return skipped.any { isCurrentSkip(it) && it.epochDay == dayEpoch }
    }

    fun skippedDayOn(dayNumber: Int, date: LocalDate = LocalDate.now()): Boolean {
        val dayEpoch = date.toEpochDay()
        return skipped.any { isCurrentSkip(it) && it.day == dayNumber && it.epochDay == dayEpoch }
    }

    fun allFrozenWeekKeys(today: LocalDate = LocalDate.now()): Set<String> {
        val set = frozenWeeks.toMutableSet()
        pauseStartEpochDay?.let { startEpoch ->
            var cursor = RuDate.mondayOf(LocalDate.ofEpochDay(startEpoch))
            val end = RuDate.mondayOf(today)
            var guardSteps = 0
            while (!cursor.isAfter(end) && guardSteps < 520) {
                set.add(cursor.toString())
                cursor = cursor.plusWeeks(1)
                guardSteps++
            }
        }
        return set
    }

    fun startPause(reason: SkipReason, today: LocalDate = LocalDate.now()): ProgramProfile {
        val updatedFrozen = (frozenWeeks + weekKey(today)).distinct().sorted()
        return copy(pauseStartEpochDay = today.toEpochDay(), pauseReason = reason, frozenWeeks = updatedFrozen)
    }

    fun endPause(withDeload: Boolean, today: LocalDate = LocalDate.now()): ProgramProfile {
        val frozen = allFrozenWeekKeys(today)
        val resumed = copy(
            pauseStartEpochDay = null,
            pauseReason = null,
            frozenWeeks = frozen.sorted(),
            deferredEpochDay = null
        )
        return if (withDeload) resumed.withDeloadWeek(resumed.currentWeek) else resumed
    }

    fun withDeloadWeek(week: Int?): ProgramProfile {
        if (week == null) return copy(deloadWeek = null, deloadAccessoryWeights = null)
        if (week == deloadWeek && deloadAccessoryWeights != null) return this
        val names = workoutPlan.weeks.firstOrNull { it.number == week }?.days.orEmpty()
            .flatMap { it.exercises }.filter { it.needsOwnWeight }.map { it.name }.distinct()
        val weights = names.mapNotNull { name ->
            history(name).lastOrNull { it.week != FREE_WEEK && it.week <= week }?.entries?.maxOfOrNull { it.weight }
                ?.takeIf { it > 0 }?.let { weightStepKey(name) to it }
        }.toMap()
        return copy(deloadWeek = week, deloadAccessoryWeights = weights)
    }

    /// «Не пришёл на тренировку». Пропуск не отмечает день выполненным —
    /// тренировка остаётся в расписании, её ещё можно закрыть.
    fun markSkipped(
        week: Int,
        day: Int,
        holdsProgression: Boolean,
        reason: SkipReason? = null,
        today: LocalDate = LocalDate.now()
    ): ProgramProfile {
        if (isCompleted(week, day) || isSkipped(week, day)) return this
        // Reserve the selected workout's date, even if it is weeks away.
        val target = schedule(today).allPending.firstOrNull { it.week == week && it.day.number == day } ?: return this
        return copy(skipped = skipped + SkippedWorkout(
            week = week, day = day, isPeaking = isPeaking,
            epochDay = target.date.toEpochDay(), holdsProgression = holdsProgression,
            cycleNumber = cycleNumber, reason = reason
        ))
    }

    fun removeSkip(item: SkippedWorkout): ProgramProfile =
        copy(skipped = skipped.filterNot { it.id == item.id })

    /// Пропуски текущего пространства имён — их показывают настройки.
    val activeSkips: List<SkippedWorkout>
        get() = skipped.filter { isCurrentSkip(it) }.sortedWith(compareBy({ it.week }, { it.day }))

    // MARK: - Фактически выполненные подходы

    private fun logKey(week: Int, day: Int, exercise: ExercisePrescription, index: Int): String =
        setKey(week, day, exercise) + "|" + index

    fun setEntry(week: Int, day: Int, exercise: ExercisePrescription, index: Int): SetEntry? =
        setLog[logKey(week, day, exercise, index)]

    /// Записывает факт подхода и заодно закрывает точку: отмечать дважды незачем.
    fun recordSet(
        week: Int,
        day: Int,
        exercise: ExercisePrescription,
        index: Int,
        reps: Int,
        weight: Double,
        today: LocalDate = LocalDate.now(),
        completedCount: Int? = null
    ): ProgramProfile {
        if (!weight.isFinite() || weight < 0 || reps < 0 || index < 0 || index == Int.MAX_VALUE) return this
        val key = setKey(week, day, exercise)
        val progress = setProgress.toMutableMap()
        progress[key] = completedCount ?: maxOf(progress[key] ?: 0, index + 1)
        return copy(
            setLog = setLog + (logKey(week, day, exercise, index) to SetEntry(reps, weight)),
            setProgress = progress
        ).refreshCompletion(week, day)
    }

    fun clearSetEntry(week: Int, day: Int, exercise: ExercisePrescription, index: Int, today: LocalDate = LocalDate.now()): ProgramProfile =
        copy(setLog = setLog - logKey(week, day, exercise, index)).refreshCompletion(week, day)

    /// Номера подходов, у которых факт записан.
    fun loggedSets(week: Int, day: Int, exercise: ExercisePrescription): Set<Int> =
        indexedEntries(week, day, exercise).keys

    internal val setsByExercise: Map<String, Map<Int, SetEntry>> by lazy(LazyThreadSafetyMode.PUBLICATION) {
        val groups = mutableMapOf<String, MutableMap<Int, SetEntry>>()
        for ((key, entry) in setLog) {
            val split = key.lastIndexOf('|')
            if (split < 0) continue
            val suffix = key.substring(split + 1)
            val index = suffix.toIntOrNull() ?: continue
            if (index < 0 || index.toString() != suffix) continue
            groups.getOrPut(key.substring(0, split)) { sortedMapOf() }[index] = entry
        }
        groups
    }

    fun indexedEntries(week: Int, day: Int, exercise: ExercisePrescription): Map<Int, SetEntry> =
        setsByExercise[setKey(week, day, exercise)].orEmpty()

    fun entries(week: Int, day: Int, exercise: ExercisePrescription): List<SetEntry> =
        indexedEntries(week, day, exercise).values.toList()

    // MARK: - История упражнения

    /// Названия упражнений, по которым есть хоть один записанный подход.
    ///
    /// Берём из плана, а не из ключей: в ключе лежит идентификатор, а показать
    /// нужно человеческое имя, и порядок должен совпадать с порядком в программе.
    /// Профиль неизменяемый — список считаем один раз на экземпляр.
    val loggedExerciseNames: List<String> by lazy(LazyThreadSafetyMode.PUBLICATION) {
        (collectHistory(null).map { it.first } + pastHistory.keys.sorted()).distinct()
    }

    fun fullHistory(name: String): List<ExerciseHistoryPoint> = pastHistory[name].orEmpty() + history(name)

    private val pastHistory: Map<String, List<ExerciseHistoryPoint>> by lazy(LazyThreadSafetyMode.PUBLICATION) {
        val dates = completionLog.associate { it.key to it.epochDay }
        val items = setsByExercise.mapNotNull { (key, entries) ->
            val divider = key.indexOf('|')
            if (divider < 0) return@mapNotNull null
            val dayKey = key.substring(0, divider)
            val (week, day) = previousDaySlot(dayKey) ?: return@mapNotNull null
            val exerciseKey = key.substring(divider + 1)
            val name = pastExerciseNames?.get(exerciseKey) ?: exerciseKey
            Triple(name, dates[dayKey] ?: Long.MIN_VALUE, ExerciseHistoryPoint(week, day, null, entries.values.toList(), key))
        }.sortedWith(compareBy({ it.second }, { it.third.archiveKey }))
        items.groupBy({ it.first }, { it.third })
    }

    /// Весь путь одного движения по текущему циклу и свободным тренировкам.
    fun history(exerciseName: String): List<ExerciseHistoryPoint> =
        historyMemo.getOrPut(exerciseName) { collectHistory(exerciseName).map { it.second } }

    /// Точки истории по времени. Дни программы идут по порядку плана, свободные
    /// тренировки встают между ними по дате: у дня программы дата — когда его
    /// закрыли, а незакрытый день стоит сразу за предыдущим. Как на iOS.
    private fun collectHistory(exerciseName: String?): List<Pair<String, ExerciseHistoryPoint>> {
        data class Item(val name: String, val point: ExerciseHistoryPoint, val day: Long, val order: Int)
        val dates = completionLog.associate { it.key to it.epochDay }
        val items = mutableListOf<Item>()
        var carried = Long.MIN_VALUE
        for (week in workoutPlan.weeks) {
            for (day in week.days) {
                dates[dayKey(week.number, day.number)]?.let { carried = maxOf(carried, it) }
                for (exercise in day.exercises) {
                    if (exerciseName != null && exercise.name != exerciseName) continue
                    val logged = entries(week.number, day.number, exercise)
                    if (logged.isEmpty()) continue
                    items += Item(
                        exercise.name,
                        ExerciseHistoryPoint(week.number, day.number, (exercise.load as? LoadPrescription.Kilograms)?.value, logged),
                        carried,
                        items.size
                    )
                }
            }
        }
        if (freeWorkouts.isEmpty()) return items.map { it.name to it.point }
        for (free in freeWorkouts.sortedBy { it.date }) {
            val date = dates[freeKey(free.number)] ?: free.epochDay()
            for (exercise in free.exercises.map { it.prescription }) {
                if (exerciseName != null && exercise.name != exerciseName) continue
                val logged = entries(FREE_WEEK, free.number, exercise)
                if (logged.isEmpty()) continue
                items += Item(exercise.name, ExerciseHistoryPoint(FREE_WEEK, free.number, null, logged), date, items.size)
            }
        }
        // Сортировка устойчивая: при равной дате порядок плана сохраняется.
        return items.sortedWith(compareBy<Item>({ it.day }, { it.order })).map { it.name to it.point }
    }

    // MARK: - Вес тела

    val bodyWeightSeries: List<BodyWeightEntry> get() = bodyWeightLog.sortedBy { it.epochDay }

    val latestBodyWeight: Double? get() = bodyWeightSeries.lastOrNull()?.weight

    /// Записывает замер. День — единица измерения: второй замер за сутки заменяет первый.
    fun recordBodyWeight(value: Double, today: LocalDate = LocalDate.now()): ProgramProfile {
        val day = today.toEpochDay()
        val rest = bodyWeightLog.filterNot { it.epochDay == day }
        return copy(bodyWeightLog = if (value > 0) rest + BodyWeightEntry(day, value) else rest)
    }

    /// Удаляет замер за этот день — ошибся цифрой, а второй замер за день уже не нужен.
    fun removeBodyWeight(epochDay: Long): ProgramProfile =
        copy(bodyWeightLog = bodyWeightLog.filterNot { it.epochDay == epochDay })

    val bodyMeasurementSeries: List<BodyMeasurementEntry>
        get() = bodyMeasurements.sortedBy { it.epochDay }

    val latestBodyMeasurement: BodyMeasurementEntry?
        get() = bodyMeasurementSeries.lastOrNull()

    fun recordBodyMeasurement(
        waist: Double?,
        chest: Double?,
        biceps: Double?,
        thigh: Double?,
        today: LocalDate = LocalDate.now(),
        shoulders: Double? = null
    ): ProgramProfile {
        val w = waist?.takeIf { it > 0 }
        val c = chest?.takeIf { it > 0 }
        val b = biceps?.takeIf { it > 0 }
        val t = thigh?.takeIf { it > 0 }
        val shoulder = shoulders?.takeIf { it.isFinite() && it > 0 }
        if (w == null && c == null && b == null && t == null && shoulder == null) return this
        val day = today.toEpochDay()
        val rest = bodyMeasurements.filterNot { it.epochDay == day }
        return copy(bodyMeasurements = rest + BodyMeasurementEntry(day, w, c, b, t, shoulder))
    }

    fun removeBodyMeasurement(epochDay: Long): ProgramProfile =
        copy(bodyMeasurements = bodyMeasurements.filterNot { it.epochDay == epochDay })

    /// Изменение веса за последние дни: от замера на начало окна (или самого
    /// раннего внутри него) до последнего. Один замер — сравнивать не с чем.
    fun bodyWeightChange(days: Int): Double? {
        val series = bodyWeightSeries
        val last = series.lastOrNull() ?: return null
        if (series.size < 2) return null
        val from = last.epochDay - days
        val base = series.lastOrNull { it.epochDay <= from } ?: series.firstOrNull { it.epochDay >= from } ?: return null
        if (base.epochDay == last.epochDay) return null
        return last.weight - base.weight
    }

    /// Отношение максимума к своему весу: на сушке штанга стоит,
    /// а это число растёт — и видно, что работа не впустую.
    fun relativeStrength(maximum: Double): Double? {
        val weight = latestBodyWeight ?: return null
        return if (weight > 0) maximum / weight else null
    }

    // MARK: - Прогрессия подсобки

    /// Что делать с весом подсобки на этой тренировке.
    ///
    /// Двойная прогрессия: сначала растут повторы внутри диапазона, и только
    /// когда верх диапазона закрыт во всех подходах — растёт вес. Так подсобка
    /// не встаёт на одном весе годами и не скачет через силу.
    fun accessoryHint(exercise: ExercisePrescription, week: Int, day: Int): AccessoryHint? {
        if (!accessoryProgressionEnabled || !exercise.needsOwnWeight) return null
        val top = exercise.topReps ?: return null

        // Прошлые разы этого движения — строго раньше текущего дня.
        val previous = previousPoints(exercise.name, week, day)
        val last = previous.lastOrNull { it.week != deloadWeek } ?: previous.lastOrNull()
        val working = last?.entries?.maxOfOrNull { it.weight }

        if (last == null || working == null || working <= 0) {
            return AccessoryHint(
                weight = null,
                isStepUp = false,
                text = "Запиши вес, с которым $top повторений идут впритык — дальше прибавку ведёт приложение."
            )
        }

        if (deloadWeek == week) {
            val baseline = deloadAccessoryWeights?.get(weightStepKey(exercise.name))
            val light = baseline?.let { deloadWeight(it, exercise.name, week) }
                ?: if (last.week == deloadWeek) working else deloadWeight(working, exercise.name, week)
            return AccessoryHint(
                weight = light, isStepUp = false,
                text = "Неделя разгрузки: снизь рабочий вес до ${formatWeight(light)} кг.",
                isDeload = true
            )
        }

        if (last.week == deloadWeek) deloadAccessoryWeights?.get(weightStepKey(exercise.name))?.let { baseline ->
            return AccessoryHint(weight = baseline, isStepUp = false,
                text = "Держи ${formatWeight(baseline)} кг и добери до $top в каждом подходе — тогда вес вырастет.")
        }

        // Верх диапазона должен быть закрыт во всех подходах, а не в одном.
        if (last.entries.size >= exercise.sets && last.entries.all { it.reps >= top }) {
            // Шаг — свой у упражнения: на блоке 2,5, на жиме без мелких блинов 5.
            // От рабочего веса, без округления к сетке: он уже реально висел на штанге.
            val next = Math.round((working + weightStep(exercise.name)) * 100) / 100.0
            return AccessoryHint(
                weight = next,
                isStepUp = next > working,
                text = "В прошлый раз $top во всех подходах — прибавь до ${formatWeight(next)} кг."
            )
        }

        stallDeload(exercise, top, working, week, day)?.let { deload ->
            return AccessoryHint(
                weight = deload,
                isStepUp = false,
                text = "Три тренировки подряд на ${formatWeight(working)} кг без роста. Сбрось до ${formatWeight(deload)} кг и набери $top заново — так вес снова пойдёт вверх.",
                isDeload = true,
                canDismissStall = true
            )
        }

        return AccessoryHint(
            weight = working,
            isStepUp = false,
            text = "Держи ${formatWeight(working)} кг и добери до $top в каждом подходе — тогда вес вырастет."
        )
    }

    /// Вес разгрузки, если движение встало: последние три раза один и тот же
    /// рабочий вес, ни разу не закрыт верх диапазона и повторов не прибавилось.
    /// Минус 10% под шаг — достаточно, чтобы снова пойти вверх.
    private fun stallDeload(exercise: ExercisePrescription, top: Int, working: Double, week: Int, day: Int): Double? {
        if (stallDismissed[weightStepKey(exercise.name)] == working) return null
        val recent = previousPoints(exercise.name, week, day)
            .filter { it.entries.isNotEmpty() }
            .takeLast(STALL_SESSIONS)
        if (recent.size < STALL_SESSIONS) return null
        val stuck = recent.all { point ->
            point.entries.maxOf { it.weight } == working &&
                !(point.entries.size >= exercise.sets && point.entries.all { it.reps >= top })
        }
        // Повторы растут на том же весе — двойная прогрессия идёт, это не застой.
        if (!stuck || recent.last().entries.sumOf { it.reps } > recent.first().entries.sumOf { it.reps }) return null
        val step = weightStep(exercise.name)
        var deload = roundWeight(working * 0.9, step)
        if (deload >= working) deload = working - step
        return deload.takeIf { it > 0 }
    }

    /// Прошлые разы движения до этого дня. Прогрессию программы ведут только её
    /// дни; свободной тренировке подходит любой прошлый раз — история уже по времени.
    private fun previousPoints(name: String, week: Int, day: Int): List<ExerciseHistoryPoint> =
        history(name).filter { point ->
            if (week == FREE_WEEK) !(point.week == week && point.day == day)
            else point.week != FREE_WEEK && (point.week < week || (point.week == week && point.day < day))
        }

    /// «Не сбрасывать»: застой на этом весе больше не предлагаем.
    fun dismissStall(name: String, weight: Double): ProgramProfile =
        copy(stallDismissed = stallDismissed + (weightStepKey(name) to weight))

    // MARK: - Закрыть день как по плану

    /// Упражнения дня ровно в том виде, в каком они были на экране:
    /// с правками, задержками и жимом из волны.
    fun plannedExercises(week: Int, day: Int, scheduledBench: Int? = null): List<ExercisePrescription> {
        val plan = workoutPlan.weeks.firstOrNull { it.number == week }
            ?.days?.firstOrNull { it.number == day } ?: return emptyList()
        return exercises(plan, scheduledBench ?: benchSession(week, day), week)
    }

    /// Записывает все подходы дня плановыми весами.
    ///
    /// Для упражнений без конкретного веса просто закрываем точки: придумывать
    /// за человека числа неправильно.
    fun completeAsPlanned(week: Int, day: Int, today: LocalDate = LocalDate.now(), scheduledBench: Int? = null): ProgramProfile {
        val plan = dayPlan(week, day) ?: return this
        val session = scheduledBench ?: completionLog.firstOrNull { it.key == dayKey(week, day) }?.benchSession
            ?: benchSession(week, day)
        var next = this
        for (exercise in currentPersonal(exercises(plan, session, week), week, day)) {
            if (exercise.sets <= 0) continue
            val wave = benchSets(exercise, week)
            val load = if (wave.isEmpty()) plannedLoad(exercise, week, day) else null
            val logged = loggedSets(week, day, exercise)
            val count = maxOf(completedSets(week, day, exercise), exercise.sets + logged.count { it >= exercise.sets })
            for (index in 0 until exercise.sets) {
                if (index in logged) continue
                val set = wave.getOrNull(index)
                val reps = if (set == null) exercise.plannedReps else set.reps.trim().toIntOrNull()
                val weight = set?.weight ?: load
                if (weight != null && reps != null && reps > 0) {
                    next = next.recordSet(week, day, exercise, index, reps, weight, today, completedCount = count)
                }
            }
            next = next.updateCompletedSets(week, day, exercise, count)
        }
        if (!next.isCompleted(week, day)) {
            next = next.toggleCompleted(week, day, today, scheduledBench = session, preserveSetProgress = true)
        }
        return next
    }

    fun benchSets(exercise: ExercisePrescription, week: Int): List<BenchSetPlan> {
        exercise.personal?.takeIf { it.mixed }?.let { return it.sets }
        val session = exercise.benchSession ?: return emptyList()
        val wave = benchWave.firstOrNull { it.id == session } ?: return emptyList()
        return if (deloadWeek == week) wave.deloaded(step = weightStep(wave.exerciseName)).sets else wave.sets
    }

    // MARK: - Восстановление дат тренировок

    data class UndatedWorkout(val id: String, val week: Int, val day: Int, val scheduleOffset: Long)

    val hasUndatedWorkoutMarks: Boolean
        get() {
            val datedKeys = completionLog.mapTo(hashSetOf()) { it.key }
            return completedDayKeys.any { isOwnKey(it) && it !in datedKeys }
        }

    val undatedWorkouts: List<UndatedWorkout>
        get() {
            if (!hasUndatedWorkoutMarks) return emptyList()
            val datedKeys = completionLog.mapTo(hashSetOf()) { it.key }
            val marked = completedDayKeys.toHashSet()
            return workoutPlan.weeks.flatMap { week ->
                week.days.mapNotNull { day ->
                    val key = dayKey(week.number, day.number)
                    if (key !in marked || key in datedKeys) return@mapNotNull null
                    val offset = 7L * (week.number - 1) + (weekday(day.number) + 5) % 7
                    UndatedWorkout(key, week.number, day.number, offset)
                }
            }.sortedWith(compareBy({ it.scheduleOffset }, { it.day }))
        }

    fun restoreWorkoutDates(dates: Map<String, LocalDate>, today: LocalDate = LocalDate.now()): ProgramProfile {
        var restored = this
        for (workout in undatedWorkouts) {
            val date = dates[workout.id]?.takeUnless { it.isAfter(today) } ?: continue
            restored = restored.recordCompletion(workout.week, workout.day, date, usePlanWeights = false)
            val last = maxOf(date.toEpochDay(), restored.lastCompletionEpochDay ?: Long.MIN_VALUE)
            restored = restored.copy(lastCompletionEpochDay = last)
        }
        return restored
    }

    /// Редактируемое упражнение завершённой тренировки.
    data class EditableWorkoutExercise(
        val id: String,
        val name: String,
        val sets: List<SetEntry>
    )

    /// Упражнения и записанные подходы завершённой тренировки для редактирования.
    fun editableExercises(record: CompletionRecord): List<EditableWorkoutExercise> {
        val prefix = "${record.key}|"
        val setsByExercise = linkedMapOf<String, MutableList<Pair<Int, SetEntry>>>()
        for ((key, entry) in setLog) {
            if (!key.startsWith(prefix)) continue
            val rest = key.removePrefix(prefix)
            val split = rest.lastIndexOf('|')
            if (split <= 0) continue
            val suffix = rest.substring(split + 1)
            val idx = suffix.toIntOrNull() ?: continue
            if (idx < 0 || idx.toString() != suffix) continue
            val exId = rest.substring(0, split)
            setsByExercise.getOrPut(exId) { mutableListOf() }.add(idx to entry)
        }

        val resolvedNames = PersonalRecords.names(this)
        val result = mutableListOf<EditableWorkoutExercise>()
        val seen = hashSetOf<String>()

        if (record.week == FREE_WEEK) {
            freeDay(record.day)?.exercises?.forEach { ex ->
                val ordered = setsByExercise[ex.id].orEmpty().sortedBy { it.first }.map { it.second }
                result += EditableWorkoutExercise(ex.id, ex.name, ordered)
                seen += ex.id
            }
        } else if (isOwnKey(record.key)) {
            plannedExercises(record.week, record.day).forEach { ex ->
                val ordered = setsByExercise[ex.key].orEmpty().sortedBy { it.first }.map { it.second }
                result += EditableWorkoutExercise(ex.key, ex.name, ordered)
                seen += ex.key
            }
        }

        for (exId in setsByExercise.keys.sorted()) {
            if (exId in seen) continue
            val ordered = setsByExercise[exId].orEmpty().sortedBy { it.first }.map { it.second }
            val displayName = resolvedNames[exId] ?: pastExerciseNames?.get(exId) ?: exId
            result += EditableWorkoutExercise(exId, displayName, ordered)
            seen += exId
        }
        return result
    }

    /// Сохраняет изменения завершённой тренировки: дату, длительность, заметку и подходы.
    fun updateCompletedWorkout(
        record: CompletionRecord,
        date: LocalDate,
        durationMinutes: Int?,
        note: String,
        exercises: List<EditableWorkoutExercise>,
        today: LocalDate = LocalDate.now()
    ): ProgramProfile {
        val clampedDay = if (date.isAfter(today)) today else date
        val newEpochDay = clampedDay.toEpochDay()
        val updatedLog = completionLog.toMutableList()
        val index = updatedLog.indexOfFirst { it.key == record.key && it.epochDay == record.epochDay }
        if (index < 0) return this
        val dur = if (durationMinutes != null && durationMinutes <= Int.MAX_VALUE / 60) {
            if (durationMinutes > 0) durationMinutes * 60 else null
        } else {
            updatedLog[index].durationSeconds
        }
        updatedLog[index] = updatedLog[index].copy(epochDay = newEpochDay, durationSeconds = dur)

        val trimmedNote = note.trim()
        val updatedNotes = if (trimmedNote.isEmpty()) workoutNotes - record.key else workoutNotes + (record.key to trimmedNote)

        val prefix = "${record.key}|"
        // Preserve sparse indices and count-only sets for every untouched exercise.
        val original = editableExercises(record).associate { it.id to it.sets }
        val edited = exercises.associate { it.id to it.sets }
        val changed = (original.keys + edited.keys).filterTo(mutableSetOf()) { original[it] != edited[it] }
        val updatedSetLog = setLog.filterKeys { key ->
            !key.startsWith(prefix) || key.removePrefix(prefix).substringBeforeLast('|') !in changed
        }.toMutableMap()
        val updatedProgress = setProgress.toMutableMap()
        changed.forEach { updatedProgress.remove(prefix + it) }
        var updatedFree = freeWorkouts
        val updatedPastNames = (pastExerciseNames ?: emptyMap()).toMutableMap()

        if (record.week == FREE_WEEK && newEpochDay != record.epochDay) {
            updatedFree = updatedFree.map { fw ->
                if (fw.number == record.day) {
                    val instant = clampedDay.atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toInstant()
                    fw.copy(date = instant)
                } else fw
            }
        }

        for (ex in exercises) {
            if (ex.id !in changed) continue
            val cleanedId = ex.id.trim()
            val cleanedName = ex.name.trim()
            val finalId = cleanedId.ifEmpty { cleanedName }
            if (finalId.isEmpty()) continue
            val validSets = ex.sets.filter { it.weight.isFinite() && it.weight >= 0.0 && it.reps >= 0 }
            validSets.forEachIndexed { idx, entry ->
                updatedSetLog["${record.key}|$finalId|$idx"] = entry
            }
            if (validSets.isNotEmpty()) {
                updatedProgress["${record.key}|$finalId"] = validSets.size
                if (record.week == FREE_WEEK) {
                    updatedFree = updatedFree.map { fw ->
                        if (fw.number == record.day && fw.exercises.none { it.id == finalId }) {
                            val topWeight = validSets.maxOfOrNull { it.weight } ?: 0.0
                            val targetReps = validSets.firstOrNull()?.reps ?: 8
                            fw.copy(
                                exercises = fw.exercises + FreeExercise(
                                    id = finalId,
                                    name = cleanedName.ifEmpty { finalId },
                                    sets = validSets.size,
                                    reps = "$targetReps",
                                    kilograms = topWeight.takeIf { it > 0.0 }
                                )
                            )
                        } else fw
                    }
                } else if (!isOwnKey(record.key) && cleanedName.isNotEmpty()) {
                    updatedPastNames[finalId] = cleanedName
                }
            }
        }

        val nextLast = if (isOwnKey(record.key)) latestProgramCompletion(updatedLog) else lastCompletionEpochDay
        var next = copy(
            completionLog = updatedLog,
            lastCompletionEpochDay = nextLast,
            workoutNotes = updatedNotes,
            setLog = updatedSetLog,
            setProgress = updatedProgress,
            freeWorkouts = updatedFree,
            pastExerciseNames = updatedPastNames
        )
        // Обновляем фактические веса базовых движений в истории, чтобы графики прогресса не застревали на старых числах.
        if (record.week != FREE_WEEK && changed.isNotEmpty()) {
            val actualSquat: Double?
            val actualBench: Double?
            val actualDeadlift: Double?
            if (isOwnKey(record.key)) {
                actualSquat = next.actualWeight(record.week, record.day, listOf("Приседания", "Приседания со штангой"))
                actualBench = next.actualWeight(record.week, record.day, listOf("Жим лёжа"))
                actualDeadlift = next.actualWeight(record.week, record.day, listOf("Становая тяга"))
            } else {
                fun editedActual(vararg names: String): Double? = exercises
                    .filter { it.name.trim() in names }
                    .flatMap { ex -> ex.sets.filter { it.weight.isFinite() && it.weight >= 0.0 && it.reps > 0 }.map { it.weight } }
                    .maxOrNull()
                actualSquat = editedActual("Приседания", "Приседания со штангой")
                actualBench = editedActual("Жим лёжа")
                actualDeadlift = editedActual("Становая тяга")
            }
            val refreshedLog = next.completionLog.toMutableList()
            refreshedLog[index] = refreshedLog[index].copy(
                actualSquat = actualSquat,
                actualBench = actualBench,
                actualDeadlift = actualDeadlift
            )
            next = next.copy(completionLog = refreshedLog)
        }
        return next
    }

    /// Удаляет завершённую тренировку из истории, очищая её подходы и заметку.
    fun deleteCompletedWorkout(record: CompletionRecord): ProgramProfile {
        val prefix = "${record.key}|"
        val cleanedSetLog = setLog.filterKeys { !it.startsWith(prefix) }
        val cleanedProgress = setProgress.filterKeys { !it.startsWith(prefix) }
        val cleanedNotes = workoutNotes - record.key

        if (record.week == FREE_WEEK) {
            return copy(
                completionLog = completionLog.filterNot { it.key == record.key && it.epochDay == record.epochDay },
                freeWorkouts = freeWorkouts.filterNot { it.number == record.day },
                setLog = cleanedSetLog,
                setProgress = cleanedProgress,
                workoutNotes = cleanedNotes
            )
        }

        var next = copy(
            setLog = cleanedSetLog,
            setProgress = cleanedProgress,
            workoutNotes = cleanedNotes
        )
        if (isOwnKey(record.key)) {
            next = next.setDayCompleted(record.week, record.day, false)
            record.benchSession?.let { next = next.setBenchCompleted(it, false) }
            next = next.removeProgramCompletion(record.key)
        } else {
            next = next.copy(
                completionLog = next.completionLog.filterNot { it.key == record.key && it.epochDay == record.epochDay }
            )
        }
        return next
    }

    /// Исправляет дату записи, сохраняя её привязку к дню плана и подходам.
    fun correctWorkoutDate(record: CompletionRecord, date: LocalDate, today: LocalDate = LocalDate.now()): ProgramProfile {
        val corrected = date.toEpochDay()
        if (record.week == FREE_WEEK || date.isAfter(today) || corrected == record.epochDay) return this
        val index = completionLog.indexOfFirst { it.key == record.key && it.epochDay == record.epochDay }
        if (index < 0) return this
        val log = completionLog.toMutableList()
        log[index] = log[index].copy(epochDay = corrected)
        val last = when {
            !isOwnKey(record.key) -> lastCompletionEpochDay
            lastCompletionEpochDay == null || lastCompletionEpochDay == record.epochDay -> latestProgramCompletion(log)
            else -> maxOf(lastCompletionEpochDay, corrected)
        }
        return copy(completionLog = log, lastCompletionEpochDay = last)
    }

    // MARK: - История по старым отметкам

    private data class BackfillRow(val exercise: ExercisePrescription, val count: Int, val reps: Int, val weight: Double)

    // A completed session can contain skipped exercises. Only legacy days without
    // per-set data or session duration may use the whole plan as a fallback.
    private fun backfillPlan(): Map<Pair<Int, Int>, List<BackfillRow>> {
        val detailed = setProgress.keys.mapTo(mutableSetOf()) { it.substringBefore('|') }
        setsByExercise.keys.mapTo(detailed) { it.substringBefore('|') }
        completionLog.filter { it.durationSeconds != null }.mapTo(detailed) { it.key }
        val result = mutableMapOf<Pair<Int, Int>, List<BackfillRow>>()
        for (week in workoutPlan.weeks) {
            for (day in week.days) {
                val key = dayKey(week.number, day.number)
                val legacy = key !in detailed && isCompleted(week.number, day.number)
                val rows = day.exercises.mapNotNull { exercise ->
                    val id = setKey(week.number, day.number, exercise)
                    val count = if (legacy) exercise.sets else minOf(exercise.sets, setProgress[id] ?: 0)
                    if (count <= 0 || id in setsByExercise || exercise.benchSession != null || exercise.personal?.mixed == true) return@mapNotNull null
                    val weight = (exercise.load as? LoadPrescription.Kilograms)?.value ?: return@mapNotNull null
                    val reps = exercise.plannedReps?.takeIf { it > 0 } ?: return@mapNotNull null
                    BackfillRow(exercise, count, reps, weight)
                }
                if (rows.isNotEmpty()) result[week.number to day.number] = rows
            }
        }
        return result
    }

    fun backfillTargets(): List<Pair<Int, Int>> = backfillPlan().keys.toList()

    val backfillableWorkouts: Int get() = backfillPlan().size

    fun backfillHistoryFromMarks(today: LocalDate = LocalDate.now()): Pair<ProgramProfile, Int> {
        val plan = backfillPlan()
        var next = this
        for ((target, rows) in plan) {
            for (row in rows) {
                for (index in 0 until row.count) {
                    next = next.recordSet(target.first, target.second, row.exercise, index, row.reps, row.weight, today)
                }
            }
        }
        return next to plan.size
    }

    /// Наибольший записанный вес движения за день — им факт попадает в график.
    fun actualWeight(week: Int, day: Int, names: List<String>): Double? {
        val exercises = workoutPlan.weeks.firstOrNull { it.number == week }
            ?.days?.firstOrNull { it.number == day }?.exercises.orEmpty()
        return exercises.filter { names.contains(it.name) }
            .flatMap { exercise -> entries(week, day, exercise).map { it.weight } }
            .maxOrNull()
    }

    /// Тоннаж по неделям: только записанные подходы, без догадок по плану.
    val weeklyTonnage: List<WeeklyTonnage>
        get() {
            val totals = mutableMapOf<Int, Pair<Double, Int>>()
            for ((key, entry) in setLog) {
                val day = SetKeyParts.dayKey(key)
                if (!isOwnKey(day)) continue
                val week = SetKeyParts.week(day, keyPrefix) ?: continue
                val current = totals[week] ?: (0.0 to 0)
                totals[week] = (current.first + entry.tonnage) to (current.second + 1)
            }
            return totals.map { WeeklyTonnage(it.key, it.value.first, it.value.second) }.sortedBy { it.week }
        }

    // MARK: - Серия без пропусков

    /// Серия как у REBRN: неделя (пн–вс) засчитана, если в ней была хотя бы одна
    /// тренировка. Начатая неделя серию не обрывает — до воскресенья есть время,
    /// поэтому пустую текущую неделю пропускаем и считаем от прошлой.
    fun calendarStreak(today: LocalDate = LocalDate.now()): CalendarStreak {
        val perWeek = completionLog.filter { it.epochDay <= today.toEpochDay() }.groupingBy { RuDate.mondayOf(LocalDate.ofEpochDay(it.epochDay)) }.eachCount()
        val frozen = allFrozenWeekKeys(today)
        var cursor = RuDate.mondayOf(today)
        if (perWeek[cursor] == null && cursor.toString() !in frozen) cursor = cursor.minusWeeks(1)
        val earliest = perWeek.keys.minOrNull()
        var weeks = 0
        var workouts = 0
        var scanned = 0
        var frozenRun = 0
        while (scanned < 1000 && frozenRun < 260) {
            scanned++
            val count = perWeek[cursor]
            if (count != null) {
                weeks++
                workouts += count
                frozenRun = 0
            } else if (cursor.toString() in frozen) {
                if (earliest != null && cursor.isBefore(earliest)) break
                frozenRun++
            } else {
                break
            }
            cursor = cursor.minusWeeks(1)
        }
        return CalendarStreak(weeks, workouts)
    }

    /// Цель недели: сколько разных дней тренировались с понедельника по сегодня
    /// и сколько дней запланировано в расписании.
    fun weekGoal(today: LocalDate = LocalDate.now()): Pair<Int, Int> {
        val weekToDate = RuDate.mondayOf(today).toEpochDay()..today.toEpochDay()
        val done = completionLog.asSequence()
            .map { it.epochDay }
            .filter { it in weekToDate }
            .distinct()
            .count()
        return done to maxOf(weekdays.size, 1)
    }

    /// Тоннаж дня по записанным подходам: ключ дня из истории отметок.
    fun tonnage(dayKey: String): Double {
        val prefix = "$dayKey|"
        return setLog.entries.sumOf { (key, entry) -> if (key.startsWith(prefix)) entry.reps * entry.weight else 0.0 }
    }

    /// Тоннаж последней завершённой тренировки с записями — для сравнения в итогах.
    val lastWorkoutTonnage: Double?
        get() {
            val ordered = completionLog.sortedByDescending { it.epochDay }
            for (item in ordered) {
                val total = tonnage(item.key)
                if (total > 0) return total
            }
            return null
        }

    /// Недели подряд, закрытые полностью.
    ///
    /// Считаем по отметкам, а не по календарю: тренировка, пропущенная и позже
    /// наверстанная, серию не рвёт. Незакрытая последняя неделя тоже не рвёт —
    /// она просто ещё идёт.
    val weekStreak: Pair<Int, Int>
        get() {
            val closed = workoutPlan.weeks.map { week -> week.days.all { isCompleted(week.number, it.number) } }
            if (closed.isEmpty()) return 0 to 0

            var best = 0
            var run = 0
            for (done in closed) {
                run = if (done) run + 1 else 0
                best = maxOf(best, run)
            }

            var index = closed.size - 1
            while (index >= 0 && !closed[index]) index--
            var current = 0
            while (index >= 0 && closed[index]) {
                current++
                index--
            }
            return current to best
        }

    // MARK: - Новый цикл

    /// Начинает программу заново с новыми максимумами.
    ///
    /// Отметки не стираются: они остаются под префиксом прошлого цикла и просто
    /// перестают быть видимыми. История и графики от этого сквозные.
    fun startNewCycle(squat: Double, bench: Double, deadlift: Double, today: LocalDate = LocalDate.now()): ProgramProfile {
        val archivedNames = workoutPlan.weeks.flatMap { it.days }.flatMap { it.exercises }
            .filter { it.key != it.name }.associate { it.key to it.name }
        return copy(
            skipped = skipped.map { if (it.cycleNumber == null && belongsToCurrentCycle(it)) it.copy(cycleNumber = cycleNumber) else it },
            pastExerciseNames = if (archivedNames.isEmpty()) pastExerciseNames else (pastExerciseNames.orEmpty() + archivedNames),
            cycleNumber = cycleNumber + 1,
            peakingActive = false,
            deloadWeek = null,
            deloadAccessoryWeights = null,
            deferredEpochDay = null,
            peakSquat5RM = null,
            peakBench5RM = null,
            peakDeadlift5RM = null,
            squat5RM = squat,
            bench5RM = bench,
            deadlift5RM = deadlift,
            // «Эвтаназия» считается от максимумов внутри своего входа — иначе новый цикл шёл бы со старыми.
            euthanasiaInput = euthanasiaInput?.let {
                it.copy(
                    squat = it.squat.copy(oneRepMax = squat),
                    press = it.press.copy(oneRepMax = bench),
                    pull = it.pull.copy(oneRepMax = deadlift)
                )
            },
            completedBenchSessions = emptyList(),
            lastCompletionEpochDay = null,
            cycleStartedEpochDay = today.toEpochDay(),
            scheduleAnchorWeek = 0,
            scheduleAnchorEpochDay = null
        )
    }

    /// Starts the selected program on the same profile with its existing journals.
    fun switchProgram(next: ProgramProfile, today: LocalDate = LocalDate.now()): ProgramProfile {
        val names = workoutPlan.weeks.flatMap { it.days }.flatMap { it.exercises }
            .filter { it.key != it.name }.associate { it.key to it.name }
        val switched = startNewCycle(next.squat5RM, next.bench5RM, next.deadlift5RM, today).copy(
            programKind = next.programKind,
            pastExerciseNames = pastExerciseNames.orEmpty() + names,
            level = next.level,
            fullBodyLevel = next.fullBodyLevel,
            pull = next.pull,
            arms = next.arms,
            core = next.core,
            back = next.back,
            press = next.press,
            cycleWeeks = next.cycleWeeks,
            pausedRules = rulesToPause(next.customProgram),
            customProgram = next.customProgram,
            euthanasiaInput = next.euthanasiaInput,
            planEdits = emptyList(),
            liftReports = emptyList()
        )
        return if (scheduleWeekdays.size == switched.trainingDayCount) switched else switched.copy(scheduleWeekdays = emptyList())
    }

    // MARK: - Свои упражнения

    /// Порядок упражнений дня. Пустой список убирает свою перестановку.
    fun setOrder(keys: List<String>, week: Int, day: Int, scope: PlanEditScope): ProgramProfile {
        val peaking = isPeaking
        val cleaned = planEdits.filterNot {
            it.kind == PlanEditKind.ORDER && it.day == day && it.isPeaking == peaking &&
                (scope == PlanEditScope.EVERY_WEEK || it.week == null || it.week == week)
        }
        if (keys.isEmpty()) return copy(planEdits = cleaned)
        return copy(
            planEdits = cleaned + PlanEdit(
                kind = PlanEditKind.ORDER,
                day = day,
                week = if (scope == PlanEditScope.SINGLE) week else null,
                isPeaking = peaking,
                order = keys
            )
        )
    }

    /// Правки, которые действуют на конкретную тренировку.
    fun edits(week: Int, day: Int): List<PlanEdit> =
        planEdits.filter { it.matches(week, day, isPeaking) }

    /// Упражнения дня, как их предлагает сама программа, без правок.
    fun generatedExercises(week: Int, day: Int): List<ExercisePrescription> =
        generatedPlan.weeks.firstOrNull { it.number == week }
            ?.days?.firstOrNull { it.number == day }?.exercises.orEmpty()

    fun addExercise(
        name: String,
        sets: Int,
        reps: String,
        kilograms: Double?,
        loadText: String?,
        week: Int,
        day: Int,
        scope: PlanEditScope
    ): ProgramProfile = copy(
        planEdits = planEdits + PlanEdit(
            kind = PlanEditKind.ADD,
            day = day,
            week = if (scope == PlanEditScope.SINGLE) week else null,
            isPeaking = isPeaking,
            name = name,
            sets = sets,
            reps = reps,
            kilograms = kilograms,
            loadText = loadText
        )
    )

    fun replaceExercise(
        target: ExercisePrescription,
        name: String,
        sets: Int,
        reps: String,
        kilograms: Double?,
        loadText: String?,
        week: Int,
        day: Int,
        scope: PlanEditScope
    ): ProgramProfile = dropEdits(target.key, day, week, scope).let { cleaned ->
        cleaned.copy(
            planEdits = cleaned.planEdits + PlanEdit(
                kind = PlanEditKind.REPLACE,
                day = day,
                week = if (scope == PlanEditScope.SINGLE) week else null,
                isPeaking = isPeaking,
                targetKey = target.key,
                name = name,
                sets = sets,
                reps = reps,
                kilograms = kilograms,
                loadText = loadText
            )
        )
    }

    fun hideExercise(
        target: ExercisePrescription,
        week: Int,
        day: Int,
        scope: PlanEditScope
    ): ProgramProfile = dropEdits(target.key, day, week, scope).let { cleaned ->
        cleaned.copy(
            planEdits = cleaned.planEdits + PlanEdit(
                kind = PlanEditKind.HIDE,
                day = day,
                week = if (scope == PlanEditScope.SINGLE) week else null,
                isPeaking = isPeaking,
                targetKey = target.key
            )
        )
    }

    /// Убирает правку и вместе с ней осиротевшие отметки подходов:
    /// упражнения больше нет, а его закрытые подходы остались бы в хранилище.
    fun removeEdit(edit: PlanEdit): ProgramProfile {
        val suffix = "|" + edit.id
        val logToken = suffix + "|"
        return copy(
            planEdits = planEdits.filterNot { it.id == edit.id },
            setProgress = setProgress.filterNot { it.key.endsWith(suffix) },
            setLog = setLog.filterNot { it.key.contains(logToken) }
        )
    }

    fun removeEdits(week: Int, day: Int): ProgramProfile =
        edits(week, day).fold(this) { profile, edit -> profile.removeEdit(edit) }

    /// Одно упражнение — одна правка. Иначе замена поверх замены накопила бы
    /// цепочку, из которой не выбраться кнопкой «вернуть как было».
    private fun dropEdits(targetKey: String, day: Int, week: Int, scope: PlanEditScope): ProgramProfile {
        val peaking = isPeaking
        val stale = planEdits.filter {
            it.targetKey == targetKey && it.day == day && it.isPeaking == peaking &&
                (scope == PlanEditScope.EVERY_WEEK || it.week == null || it.week == week)
        }
        return stale.fold(this) { profile, edit -> profile.removeEdit(edit) }
    }

    val maximumLabel: String get() = if (programKind.usesFiveRepMax) "5ПМ" else "1ПМ"

    val totalDays: Int get() = workoutPlan.weeks.sumOf { it.days.size }

    val peakingInput: ProgramInput
        get() = input.copy(
            squat5RM = peakSquat5RM ?: squat5RM,
            bench5RM = peakBench5RM ?: bench5RM,
            deadlift5RM = peakDeadlift5RM ?: deadlift5RM
        )

    // MARK: - Отметки дней

    /// Ключ отметки. У пикового цикла своё пространство имён: недели там тоже
    /// нумеруются с единицы и иначе накладывались бы на основную программу.
    fun dayKey(week: Int, day: Int): String =
        // Свободные тренировки — вне циклов и пикового режима: их история одна.
        if (week == FREE_WEEK) freeKey(day) else keyPrefix + "$week-$day"

    fun isCompleted(week: Int, day: Int): Boolean =
        if (week == FREE_WEEK) freeDay(day)?.completed ?: false
        else completedDayKeys.contains(dayKey(week, day))

    /// Считаем только текущий цикл.
    val completedDayCount: Int
        get() = completedDayKeys.filter { isOwnKey(it) }.toSet().size

    private fun latestProgramCompletion(log: List<CompletionRecord>): Long? =
        log.asSequence().filter { isOwnKey(it.key) }.maxOfOrNull { it.epochDay }

    private fun removeProgramCompletion(key: String): ProgramProfile {
        val removedLatest = completionLog.any { it.key == key && it.epochDay == lastCompletionEpochDay }
        val remaining = completionLog.filterNot { it.key == key }
        return copy(
            completionLog = remaining,
            lastCompletionEpochDay = if (removedLatest) latestProgramCompletion(remaining) else lastCompletionEpochDay
        )
    }

    /// Отметка дня. Верхний день двигает волну жима на одну тренировку:
    /// какая именно это тренировка, определяет счётчик волны, а не день недели.
    fun toggleCompleted(
        week: Int,
        day: Int,
        today: LocalDate = LocalDate.now(),
        durationSeconds: Int? = null,
        effort: String? = null,
        scheduledBench: Int? = null,
        preserveSetProgress: Boolean = false
    ): ProgramProfile {
        // Свободная тренировка программу не двигает: только история.
        if (week == FREE_WEEK) {
            val now = if (today == LocalDate.now()) java.time.Instant.now()
            else today.atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toInstant()
            return setFreeCompleted(day, !isCompleted(week, day), now, durationSeconds, effort)
        }
        val done = !isCompleted(week, day)
        var next = setDayCompleted(week, day, done, requireMarks = preserveSetProgress)
        // Возместил пропущенное — задержка и перенос снимаются сами.
        if (done) next = next.copy(
            skipped = next.skipped.filterNot { it.week == week && it.day == day && isCurrentSkip(it) },
            deferredEpochDay = null
        )
        val wave = if (!carriesBenchWave(day)) null else if (done) {
            scheduledBench ?: nextBenchSession
        } else {
            completionLog.firstOrNull { it.key == dayKey(week, day) }?.benchSession ?: benchSession(week, day)
        }
        if (wave != null) next = next.setBenchCompleted(wave, done)
        if (!done || !preserveSetProgress) next = next.syncSets(week, day, done)
        next = if (done) {
            val epochDay = today.toEpochDay()
            next.copy(lastCompletionEpochDay = maxOf(lastCompletionEpochDay ?: epochDay, epochDay))
                .recordCompletion(week, day, today, durationSeconds, effort, wave = wave)
        } else {
            val key = dayKey(week, day)
            next.removeProgramCompletion(key)
        }
        return next
    }

    /// Кладёт в историю дату и рабочие веса основных движений этого дня.
    /// Веса сохраняем на момент отметки: правка максимумов не должна менять прошлое.
    private fun recordCompletion(
        week: Int,
        day: Int,
        today: LocalDate,
        durationSeconds: Int? = null,
        effort: String? = null,
        usePlanWeights: Boolean = true,
        wave: Int? = null
    ): ProgramProfile {
        val key = dayKey(week, day)
        if (week == FREE_WEEK) {
            // У свободной тренировки нет весов программы — только дата, время и усилие.
            val previous = completionLog.firstOrNull { it.key == key }
            val record = previous?.copy(
                durationSeconds = durationSeconds ?: previous.durationSeconds,
                effort = effort ?: previous.effort
            ) ?: CompletionRecord(key, today.toEpochDay(), week, day, durationSeconds = durationSeconds, effort = effort)
            return copy(completionLog = completionLog.filterNot { it.key == key } + record)
        }
        val exercises = workoutPlan.weeks.firstOrNull { it.number == week }
            ?.days?.firstOrNull { it.number == day }?.exercises.orEmpty()

        fun weight(vararg names: String): Double? = if (!usePlanWeights) null else names.firstNotNullOfOrNull { name ->
            (exercises.firstOrNull { it.name == name }?.load as? LoadPrescription.Kilograms)?.value
        }

        val record = CompletionRecord(
            key = key,
            epochDay = today.toEpochDay(),
            week = week,
            day = day,
            squat = weight("Приседания", "Приседания со штангой"),
            bench = weight("Жим лёжа"),
            deadlift = weight("Становая тяга"),
            actualSquat = actualWeight(week, day, listOf("Приседания", "Приседания со штангой")),
            actualBench = actualWeight(week, day, listOf("Жим лёжа")),
            actualDeadlift = actualWeight(week, day, listOf("Становая тяга")),
            durationSeconds = durationSeconds,
            effort = effort,
            benchSession = wave ?: completionLog.firstOrNull { it.key == key }?.benchSession
        )
        return copy(completionLog = completionLog.filterNot { it.key == key } + record)
    }

    // MARK: - Отметка по подходам

    private fun setKey(week: Int, day: Int, exercise: ExercisePrescription): String =
        dayKey(week, day) + "|" + exercise.key

    fun completedSets(week: Int, day: Int, exercise: ExercisePrescription): Int =
        setProgress[setKey(week, day, exercise)] ?: 0

    private fun dotTarget(week: Int, day: Int, exercise: ExercisePrescription, index: Int, current: Int): Int {
        val through = index + 1 + loggedSets(week, day, exercise).count { it > index }
        return if (current == through) through - 1 else through
    }

    /// Добавит ли тап подход — по этому признаку запускается отдых.
    fun willAddSet(week: Int, day: Int, exercise: ExercisePrescription, index: Int): Boolean {
        val current = completedSets(week, day, exercise)
        val target = dotTarget(week, day, exercise, index, current)
        return target > current
    }

    /// Тап доводит счётчик до точки; повторный тап по последней закрытой — снимает её.
    fun toggleSet(week: Int, day: Int, exercise: ExercisePrescription, index: Int): ProgramProfile {
        val key = setKey(week, day, exercise)
        val current = setProgress[key] ?: 0
        val target = dotTarget(week, day, exercise, index, current)
        val updated = setProgress.toMutableMap()
        if (target > 0) updated[key] = target else updated.remove(key)
        return copy(setProgress = updated)
    }

    /// Обновляет количество выполненных подходов в упражнении.
    fun updateCompletedSets(week: Int, day: Int, exercise: ExercisePrescription, count: Int): ProgramProfile {
        val key = setKey(week, day, exercise)
        val updated = setProgress.toMutableMap()
        if (count <= 0) {
            updated.remove(key)
        } else {
            updated[key] = count
        }
        return copy(setProgress = updated)
    }

    /// Возвращает отметки дня к состоянию из `snapshot` (профиль на момент старта
    /// тренировки). Выполненность дня и история не трогаются: отмена сессии по уже
    /// закрытому дню раньше выбрасывала его из истории.
    fun restoreDay(snapshot: ProgramProfile, week: Int, day: Int, today: LocalDate = LocalDate.now()): ProgramProfile {
        val prefix = dayKey(week, day) + "|"
        return copy(
            setProgress = setProgress.filterNot { it.key.startsWith(prefix) } +
                snapshot.setProgress.filter { it.key.startsWith(prefix) },
            setLog = setLog.filterNot { it.key.startsWith(prefix) } +
                snapshot.setLog.filter { it.key.startsWith(prefix) }
        ).refreshCompletion(week, day)
    }

    /// Полный сброс подходов и записей дня (при отмене/удалении тренировки).
    fun resetDaySets(week: Int, day: Int): ProgramProfile {
        val prefix = dayKey(week, day) + "|"
        val updatedProgress = setProgress.filterNot { it.key.startsWith(prefix) }
        val updatedLog = setLog.filterNot { it.key.startsWith(prefix) }
        if (week == FREE_WEEK) {
            return setFreeCompleted(day, false).copy(
                setProgress = updatedProgress,
                setLog = updatedLog
            )
        }
        val dKey = dayKey(week, day)
        val wave = completionLog.firstOrNull { it.key == dKey }?.benchSession ?: benchSession(week, day)
        val base = if (wave != null && carriesBenchWave(day)) setBenchCompleted(wave, false) else this
        return base.setDayCompleted(week, day, false).removeProgramCompletion(dKey).copy(
            setProgress = updatedProgress,
            setLog = updatedLog
        )
    }

    /// Упражнения без подходов (тест 1ПМ) не считаются — там нечего отмечать.
    fun allSetsDone(workout: ScheduledWorkout): Boolean {
        val list = exercises(workout).filter { it.sets > 0 }
        if (list.isEmpty()) return false
        return list.all { completedSets(workout.week, workout.day.number, it) >= it.sets }
    }

    /// Точки и отметка дня не расходятся: закрыли день — загорелись все точки.
    private fun syncSets(week: Int, day: Int, filled: Boolean): ProgramProfile {
        val exercises = workoutPlan.weeks.firstOrNull { it.number == week }
            ?.days?.firstOrNull { it.number == day }?.exercises.orEmpty()
        val updated = setProgress.toMutableMap()
        for (exercise in exercises) {
            val key = setKey(week, day, exercise)
            if (filled && exercise.sets > 0) updated[key] = exercise.sets else updated.remove(key)
        }
        return copy(setProgress = updated)
    }

    /// Дни, которые несут волну жима: в «Верх / Низ» это верхние дни — первый и третий.
    fun carriesBenchWave(day: Int): Boolean =
        programKind.hasBenchWave && (day == 1 || day == 3)

    /// Упражнения тренировки: вспомогательные — из дня программы, жим — из волны.
    fun exercises(workout: ScheduledWorkout): List<ExercisePrescription> {
        return exercises(workout.day, workout.benchSession, workout.week)
    }

    fun exercises(day: WorkoutDayPlan, benchSession: Int? = null, week: Int? = null): List<ExercisePrescription> {
        val session = benchSession ?: return day.exercises
        val rawWave = benchWave.firstOrNull { it.id == session } ?: return day.exercises
        val resolvedWeek = week ?: day.id.substringBefore('-').toIntOrNull()
        val wave = if (deloadWeek != null && deloadWeek == resolvedWeek) {
            rawWave.deloaded(step = weightStep(rawWave.exerciseName))
        } else {
            rawWave
        }
        return day.exercises.map { exercise ->
            if (exercise.benchSession == null) exercise
            else exercise.copy(
                name = wave.exerciseName,
                sets = wave.sets.size,
                reps = wave.repsText,
                load = LoadPrescription.RepRange(wave.weightsText),
                benchSession = wave.id
            )
        }
    }

    private fun setDayCompleted(week: Int, day: Int, done: Boolean, requireMarks: Boolean = false): ProgramProfile {
        val key = dayKey(week, day)
        val keys = if (done) {
            if (completedDayKeys.contains(key)) completedDayKeys else completedDayKeys + key
        } else {
            completedDayKeys.filterNot { it == key }
        }
        val custom = customProgram
        if (programKind != TrainingProgramKind.CUSTOM || custom?.liftRules.isNullOrEmpty() || keys == completedDayKeys)
            return copy(completedDayKeys = keys)
        val rows = if (done) dayPlan(week, day)?.exercises.orEmpty() else emptyList()
        val rules = custom?.liftRules?.map { rule ->
            when {
                !done -> rule.copy(completed = rule.completed - key)
                key !in rule.completed && rows.any {
                    PersonalRule.liftID(it.name) == rule.lift && (!requireMarks || completedSets(week, day, it) > 0)
                } && rule.completed.size < rule.stages().size -> rule.copy(completed = rule.completed + key)
                else -> rule
            }
        }
        return copy(completedDayKeys = keys, customProgram = custom?.copy(liftRules = rules))
    }

    // MARK: - Волна «Жим 14»

    val cycleBenchCount: Int get() = (cycleWeeks ?: 7).coerceIn(1, 52) * 2

    val benchWave: List<BenchSessionPlan> by lazy(LazyThreadSafetyMode.PUBLICATION) {
        if (programKind == TrainingProgramKind.UPPER_LOWER)
            UpperLowerCalculator.benchWave(upperLowerInput, cycleWeeks ?: 7)
        else emptyList()
    }

    /// Номер тренировки волны для дня программы: понедельник и четверг — жимовые.
    fun benchSession(week: Int, day: Int): Int? {
        if (programKind != TrainingProgramKind.UPPER_LOWER) return null
        return when (day) {
            1 -> (week - 1) * 2 + 1
            3 -> (week - 1) * 2 + 2
            else -> null
        }
    }

    /// Обратное сопоставление: неделя и день программы для тренировки волны.
    fun dayForBenchSession(session: Int): Pair<Int, Int> =
        Pair((session + 1) / 2, if (session % 2 == 1) 1 else 3)

    fun isBenchCompleted(session: Int): Boolean = completedBenchSessions.contains(session)

    val completedBenchCount: Int get() = completedBenchSessions.toSet().size

    val nextBenchSession: Int?
        get() = (1..cycleBenchCount).firstOrNull { !isBenchCompleted(it) }

    /// Отметка жима синхронно двигает день программы.
    fun toggleBenchCompleted(session: Int, today: LocalDate = LocalDate.now()): ProgramProfile {
        val done = !isBenchCompleted(session)
        val owner = completionLog.firstOrNull { isOwnKey(it.key) && it.benchSession == session }
        val (week, day) = owner?.let { it.week to it.day } ?: dayForBenchSession(session)
        var next = setBenchCompleted(session, done).setDayCompleted(week, day, done).syncSets(week, day, done)
        val key = dayKey(week, day)
        if (!done) return next.removeProgramCompletion(key)
        val epochDay = today.toEpochDay()
        next = next.copy(
            skipped = next.skipped.filterNot { it.week == week && it.day == day && isCurrentSkip(it) },
            deferredEpochDay = null
        )
        if (next.completionLog.any { it.key == key }) {
            return next.copy(lastCompletionEpochDay = maxOf(lastCompletionEpochDay ?: epochDay, epochDay))
        }
        return next.copy(lastCompletionEpochDay = maxOf(lastCompletionEpochDay ?: epochDay, epochDay))
            .recordCompletion(week, day, today, wave = session)
    }

    private fun setBenchCompleted(session: Int, done: Boolean): ProgramProfile {
        val list = if (done) {
            if (completedBenchSessions.contains(session)) completedBenchSessions else completedBenchSessions + session
        } else {
            completedBenchSessions.filterNot { it == session }
        }
        return copy(completedBenchSessions = list)
    }

    // MARK: - Расписание по дням недели

    val trainingDayCount: Int
        get() = when (programKind) {
            TrainingProgramKind.TEXAS, TrainingProgramKind.FULL_BODY,
            TrainingProgramKind.PRO_TEXAS, TrainingProgramKind.EUTHANASIA -> 3
            TrainingProgramKind.UPPER_LOWER -> 4
            TrainingProgramKind.CUSTOM -> maxOf(customProgram?.days?.size ?: 3, 1)
        }

    /// «Верх / Низ» — понедельник, вторник, четверг, пятница. Техас — понедельник, среда, пятница.
    val defaultWeekdays: List<Int>
        get() = when (trainingDayCount) {
            1 -> listOf(2)
            2 -> listOf(2, 5)
            3 -> listOf(2, 4, 6)
            4 -> listOf(2, 3, 5, 6)
            5 -> listOf(2, 3, 4, 5, 6)
            6 -> listOf(2, 3, 4, 5, 6, 7)
            else -> RuDate.weekOrder.take(maxOf(trainingDayCount, 1))
        }

    val weekdays: List<Int>
        get() = if (scheduleWeekdays.size == trainingDayCount) scheduleWeekdays else defaultWeekdays

    fun weekday(day: Int): Int {
        val list = weekdays
        if (day < 1 || day > list.size) return list.firstOrNull() ?: 2
        return list[day - 1]
    }

    fun setWeekday(weekday: Int, day: Int): ProgramProfile {
        val list = weekdays.toMutableList()
        if (day < 1 || day > list.size) return this
        list[day - 1] = weekday
        return copy(scheduleWeekdays = list)
    }

    fun weekdayName(day: Int): String = RuDate.full(weekday(day))

    fun shortWeekdayName(day: Int): String = RuDate.short(weekday(day))

    /// Заголовок дня с реальным днём недели: «ПОНЕДЕЛЬНИК · ВЕРХ ТЯЖЁЛЫЙ».
    fun fullTitle(day: WorkoutDayPlan): String =
        weekdayName(day.number).uppercase() + " · " + day.title

    fun cycleStartedAtDate(): LocalDate = LocalDate.ofEpochDay(cycleStartedEpochDay)

    fun scheduleAnchorDate(): LocalDate? = scheduleAnchorEpochDay?.let { LocalDate.ofEpochDay(it) }

    fun lastCompletionDate(): LocalDate? = lastCompletionEpochDay?.let { LocalDate.ofEpochDay(it) }

    fun schedule(today: LocalDate = LocalDate.now()): WorkoutSchedule {
        scheduleMemo?.let { (date, cached) -> if (date == today) return cached }
        return WorkoutScheduler.build(this, workoutPlan, today).also { scheduleMemo = today to it }
    }

    /// Ближайшая дата, на которую попадёт тренировочный день с его днём недели.
    fun nextOccurrence(day: Int, today: LocalDate = LocalDate.now()): LocalDate {
        val candidate = RuDate.mondayOf(today).plusDays(RuDate.offsetFromMonday(weekday(day)))
        return if (candidate < today) candidate.plusWeeks(1) else candidate
    }

    /// Дата, на которую встанет день плана, если сделать его текущим.
    /// В режиме очереди это ближайший свободный тренировочный день, иначе — свой день недели.
    fun plannedStartDate(day: Int, today: LocalDate = LocalDate.now()): LocalDate =
        when (scheduleMode) {
            ScheduleMode.QUEUE -> WorkoutScheduler.nextTrainingSlot(this, today)
            ScheduleMode.WEEKDAY -> nextOccurrence(day, today)
        }

    /// «Я сейчас здесь»: всё до выбранного дня отмечается выполненным, выбранный день
    /// становится следующим.
    fun setCurrentWorkout(week: Int, day: Int, today: LocalDate = LocalDate.now()): ProgramProfile {
        val keys = mutableListOf<String>()
        // Волна остаётся непрерывной: сколько верхних дней закрыли, столько жимов и сделано.
        var benchDone = 0
        for (planWeek in workoutPlan.weeks) {
            for (planDay in planWeek.days) {
                val isBefore = planWeek.number < week || (planWeek.number == week && planDay.number < day)
                if (!isBefore || isSkipped(planWeek.number, planDay.number)) continue
                keys.add(dayKey(planWeek.number, planDay.number))
                if (carriesBenchWave(planDay.number)) benchDone++
            }
        }
        val benches = if (benchDone > 0) {
            (1..minOf(benchDone, cycleBenchCount)).toList()
        } else {
            emptyList()
        }
        // Привязка к календарной неделе не нужна: оба режима считают даты
        // от сегодняшнего дня и от того, что осталось невыполненным.
        // Даже при переходе вперёд этап засчитывается только за выполненное движение.
        val custom = customProgram
        val rules = custom?.liftRules
        val retained = keys.toSet()
        val updated = if (programKind == TrainingProgramKind.CUSTOM && custom != null && rules != null) {
            custom.copy(liftRules = rules.map { rule ->
                rule.copy(completed = rule.completed.filter { !isOwnKey(it) || it in retained })
            })
        } else custom
        return copy(
            customProgram = updated,
            completedDayKeys = completedDayKeys.filterNot(::isOwnKey) + keys,
            skipped = skipped.filterNot { skip ->
                isCurrentSkip(skip) && (skip.week > week || (skip.week == week && skip.day >= day))
            },
            completedBenchSessions = benches,
            deferredEpochDay = null,
            scheduleAnchorWeek = 0,
            scheduleAnchorEpochDay = null
        )
    }

    /// То же самое, но по номеру тренировки волны жима.
    fun setCurrentBenchSession(session: Int, today: LocalDate = LocalDate.now()): ProgramProfile {
        val (week, day) = dayForBenchSession(session)
        return setCurrentWorkout(week, day, today)
    }

    companion object {
        /// Неделя свободных тренировок. В программах недели начинаются с первой.
        const val FREE_WEEK = 0

        fun freeKey(number: Int): String = "free-$number"

        /// Сколько подходов сверх плана ищем в записях.

        /// Сколько тренировок подряд на одном весе без роста считаем застоем.
        const val STALL_SESSIONS = 3

        /// Варианты шага: от тренажёров с шагом 1 кг до плиток по 10 кг.
        val weightStepOptions = listOf(1.0, 1.25, 2.5, 5.0, 10.0)

        /// Ключ упражнения для шага: одно и то же движение во всех днях и неделях.
        fun weightStepKey(name: String): String = name.lowercase().replace('ё', 'е').trim()

        /// Подпись варианта: что это значит в зале.
        fun weightStepTitle(step: Double): String = when (step) {
            1.0 -> "1 кг — тренажёр"
            1.25 -> "1,25 кг"
            2.5 -> "2,5 кг — есть блины 1,25"
            5.0 -> "5 кг — мельче 2,5 нет"
            10.0 -> "10 кг — плитки по 10"
            else -> "${formatWeight(step)} кг"
        }

        fun weightStepHint(step: Double): String = when (step) {
            5.0 -> "Самые мелкие блины — 2,5 кг: вес растёт на 5 кг, а веса программы округляются до того, что можно повесить."
            2.5 -> "Есть блины по 1,25 кг: вес растёт на 2,5 кг — обычная прибавка."
            else -> "Вес растёт на ${formatWeight(step)} кг, веса программы округляются под этот шаг."
        }

        /// Округляет вес до того, что реально можно повесить при этом шаге.
        /// Ровно посередине — вниз: лишний вес на штанге хуже недостающего.
        fun roundWeight(value: Double, step: Double): Double {
            if (!value.isFinite() || step <= 0) return value
            val units = value / step
            val lower = kotlin.math.floor(units)
            val rounded = if (units - lower > 0.5 + 1e-9) lower + 1 else lower
            return Math.round(rounded * step * 100) / 100.0
        }

        fun texas(input: ProgramInput, name: String = "Профиль") = ProgramProfile(
            name = name,
            programKind = TrainingProgramKind.TEXAS,
            squat5RM = input.squat5RM,
            bench5RM = input.bench5RM,
            deadlift5RM = input.deadlift5RM,
            level = input.level,
            pull = input.pull,
            arms = input.arms,
            core = input.core,
            back = input.back,
            press = input.press
        )

        fun upperLower(input: UpperLowerInput, name: String = "Профиль") = ProgramProfile(
            name = name,
            programKind = TrainingProgramKind.UPPER_LOWER,
            squat5RM = input.squat1RM,
            bench5RM = input.bench1RM,
            deadlift5RM = input.deadlift1RM,
            level = TrainingLevel.BEGINNER
        )

        /// Фулбади считается от 5ПМ, как и техас: прогрессия там та же линейная.
        fun fullBody(input: ProgramInput, level: FullBodyLevel, name: String = "Профиль") =
            texas(input, name).copy(programKind = TrainingProgramKind.FULL_BODY, fullBodyLevel = level)

        /// Продвинутый техас считается от того же 5ПМ, что и классический.
        fun proTexas(input: ProgramInput, name: String = "Профиль") =
            texas(input, name).copy(programKind = TrainingProgramKind.PRO_TEXAS)

        /// «Эвтаназия»: максимумы каждого движения лежат внутри её собственного входа.
        fun euthanasia(input: EuthanasiaInput, name: String = "Профиль") = ProgramProfile(
            name = name,
            programKind = TrainingProgramKind.EUTHANASIA,
            squat5RM = input.squat.oneRepMax,
            bench5RM = input.press.oneRepMax,
            deadlift5RM = input.pull.oneRepMax,
            euthanasiaInput = input
        )

        /// Своя программа: максимумы ей не нужны, веса заданы прямо в упражнениях.
        fun custom(program: CustomProgram) = ProgramProfile(
            name = program.name.ifBlank { "Профиль" },
            programKind = TrainingProgramKind.CUSTOM,
            customProgram = program
        )
    }
}

/// Серия по календарю: недели подряд с тренировкой и сколько тренировок в них.
data class CalendarStreak(val weeks: Int, val workouts: Int)

// Записанные подходы занимают свои позиции, быстрые отметки — первые свободные.
fun isSetMarked(index: Int, done: Int, logged: Set<Int>): Boolean =
    index in logged || index - logged.count { it < index } < done - logged.size
