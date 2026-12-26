package com.texasprogram.app.model

import android.content.Context
import com.texasprogram.app.service.L
import java.time.LocalDate
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// Карта восстановления мышц и готовность дня (симметрично с iOS).

enum class BodyRegion(val id: String, val title: String, val isLarge: Boolean) {
    CHEST("chest", "Грудь", true),
    BACK("back", "Спина", true),
    SHOULDERS("shoulders", "Плечи", false),
    BICEPS("biceps", "Бицепс", false),
    TRICEPS("triceps", "Трицепс", false),
    FOREARMS("forearms", "Предплечья", false),
    QUADS("quads", "Квадрицепсы", true),
    HAMSTRINGS("hamstrings", "Бицепс бедра", true),
    GLUTES("glutes", "Ягодицы", true),
    CALVES("calves", "Икры", false),
    ABS("abs", "Пресс", false);

    val recoveryHours: Double get() = if (isLarge) 72.0 else 48.0
    val optimalWeeklyRange: IntRange get() = if (isLarge) 10..20 else 6..14

    companion object {
        fun fromLibraryId(id: String): BodyRegion? {
            val lower = id.lowercase()
            return entries.firstOrNull { it.id == lower }
        }
    }
}

enum class ReadinessMood(
    val rawValue: Int,
    val title: String,
    val emoji: String,
    val readinessDelta: Int
) {
    LOW(1, "Разбит", "😴", -14),
    TIRED(2, "Устал", "😐", -6),
    GOOD(3, "В тонусе", "🙂", 4),
    PEAK(4, "Заряжен", "🔥", 10);

    companion object {
        private const val PREFS = "strain_readiness"

        fun key(date: LocalDate = LocalDate.now()): String =
            String.format(java.util.Locale.ROOT, "strain_checkin_%04d-%02d-%02d", date.year, date.monthValue, date.dayOfMonth)

        fun today(context: Context, date: LocalDate = LocalDate.now()): ReadinessMood? {
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(key(date), 0)
            return entries.firstOrNull { it.rawValue == raw }
        }

        fun saveToday(context: Context, mood: ReadinessMood?, date: LocalDate = LocalDate.now()) {
            val editor = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            val storageKey = key(date)
            if (mood != null) editor.putInt(storageKey, mood.rawValue) else editor.remove(storageKey)
            editor.apply()
        }
    }
}

data class MuscleRecoveryState(
    val region: BodyRegion,
    val recoveryPercent: Int,
    val weeklySets: Double,
    val hoursSinceLastWork: Double?,
    val recentExercises: List<String>,
    val inTodayPlan: Boolean
) {
    val statusTitle: String
        get() = when {
            recoveryPercent >= 85 -> "Готова"
            recoveryPercent >= 55 -> "Восстанавливается"
            else -> "Пик нагрузки"
        }

    val weeklySetsRounded: Int get() = weeklySets.roundToInt()
}

data class BodyRecoverySnapshot(
    val muscles: Map<BodyRegion, MuscleRecoveryState>,
    val readinessScore: Int,
    val todayPrimary: Set<BodyRegion>,
    val todaySecondary: Set<BodyRegion>,
    val checkin: ReadinessMood?
) {
    val orderedStates: List<MuscleRecoveryState>
        get() = BodyRegion.entries.mapNotNull { muscles[it] }
            .sortedWith(
                compareBy<MuscleRecoveryState> { it.recoveryPercent }
                    .thenByDescending { it.weeklySets }
                    .thenBy { it.region.title }
            )

    val mostFatigued: List<MuscleRecoveryState>
        get() = orderedStates.filter { it.recoveryPercent < 95 }.take(3)

    val readyCount: Int
        get() = muscles.values.count { it.recoveryPercent >= 85 }

    val readinessLabel: String
        get() = when {
            readinessScore >= 82 -> "Отличная готовность"
            readinessScore >= 60 -> "Умеренная нагрузка"
            else -> "Нужно восстановление"
        }

    fun state(region: BodyRegion): MuscleRecoveryState =
        muscles[region] ?: MuscleRecoveryState(
            region = region,
            recoveryPercent = 100,
            weeklySets = 0.0,
            hoursSinceLastWork = null,
            recentExercises = emptyList(),
            inTodayPlan = region in todayPrimary || region in todaySecondary
        )
}

object MuscleRecoveryEngine {
    data class MappedRegions(val primary: List<BodyRegion>, val secondary: List<BodyRegion>)

    fun regions(exerciseName: String, custom: List<LibraryExercise> = emptyList()): MappedRegions {
        ExerciseLibrary.find(exerciseName, custom)?.let { entry ->
            val primary = BodyRegion.fromLibraryId(entry.group)?.let { listOf(it) }.orEmpty()
            val secondary = entry.secondary.mapNotNull(BodyRegion::fromLibraryId).filter { it !in primary }
            if (primary.isNotEmpty()) {
                return MappedRegions(primary, secondary)
            }
        }

        val name = exerciseName.lowercase().replace('ё', 'е')

        if (name.contains("присед") || name.contains("выпад") || name.contains("жим ног") ||
            name.contains("разгибание ног") || name.contains("разгибания ног") || name.contains("квадрицепс") ||
            name.contains("болгар") || name.contains("гакк")
        ) {
            return MappedRegions(listOf(BodyRegion.QUADS), listOf(BodyRegion.GLUTES, BodyRegion.HAMSTRINGS))
        }
        if (name.contains("румын") || name.contains("сгибание ног") || name.contains("сгибания ног") ||
            name.contains("мертв") || name.contains("гуд морнинг") || name.contains("бицепс бедр")
        ) {
            return MappedRegions(listOf(BodyRegion.HAMSTRINGS), listOf(BodyRegion.GLUTES, BodyRegion.BACK))
        }
        if (name.contains("ягодиц") || name.contains("мостик") || name.contains("отведени")) {
            return MappedRegions(listOf(BodyRegion.GLUTES), listOf(BodyRegion.HAMSTRINGS))
        }
        if (name.contains("икр") || name.contains("носк") || name.contains("голен")) {
            return MappedRegions(listOf(BodyRegion.CALVES), emptyList())
        }
        if (name.contains("пресс") || name.contains("планк") || name.contains("скручив") ||
            name.contains("подъем ног") || name.contains("ролик")
        ) {
            return MappedRegions(listOf(BodyRegion.ABS), emptyList())
        }
        if (name.contains("станов")) {
            return MappedRegions(
                listOf(BodyRegion.BACK, BodyRegion.HAMSTRINGS),
                listOf(BodyRegion.GLUTES, BodyRegion.FOREARMS)
            )
        }
        if ((name.contains("стоя") && name.contains("жим")) || name.contains("армейск") ||
            name.contains("мах") || name.contains("дельт") || name.contains("плеч") ||
            name.contains("протяжк") || name.contains("жим сидя") || name.contains("арнольд")
        ) {
            return MappedRegions(listOf(BodyRegion.SHOULDERS), listOf(BodyRegion.TRICEPS))
        }
        if (name.contains("бицепс") || name.contains("молот") || (name.contains("ez") && name.contains("сгиб")) ||
            name.contains("сгибания на") || name.contains("концентриров")
        ) {
            return MappedRegions(listOf(BodyRegion.BICEPS), listOf(BodyRegion.FOREARMS))
        }
        if (name.contains("предплеч") || name.contains("кист")) {
            return MappedRegions(listOf(BodyRegion.FOREARMS), emptyList())
        }
        if (name.contains("трицепс") || name.contains("француз") || name.contains("узким хват") ||
            name.contains("брус") || (name.contains("разгибан") && (name.contains("блок") || name.contains("канат") || name.contains("рук")))
        ) {
            return MappedRegions(listOf(BodyRegion.TRICEPS), listOf(BodyRegion.CHEST, BodyRegion.SHOULDERS))
        }
        if (name.contains("тяг") || name.contains("подтягив") || name.contains("широч") ||
            name.contains("гиперэкстенз") || name.contains("спин") || name.contains("пулловер") ||
            name.contains("шраг") || name.contains("трапец")
        ) {
            return MappedRegions(listOf(BodyRegion.BACK), listOf(BodyRegion.BICEPS, BodyRegion.FOREARMS))
        }
        if (name.contains("жим") || name.contains("груд") || name.contains("отжиман") ||
            name.contains("кроссовер") || name.contains("разведен") || name.contains("разводк") ||
            name.contains("бабочк") || name.contains("пекторал")
        ) {
            return MappedRegions(listOf(BodyRegion.CHEST), listOf(BodyRegion.TRICEPS, BodyRegion.SHOULDERS))
        }

        return MappedRegions(emptyList(), emptyList())
    }

    fun workedRegions(
        exerciseNames: List<String>,
        custom: List<LibraryExercise> = emptyList()
    ): Pair<Set<BodyRegion>, Set<BodyRegion>> {
        val primary = LinkedHashSet<BodyRegion>()
        val secondary = LinkedHashSet<BodyRegion>()
        for (name in exerciseNames) {
            val mapped = regions(name, custom)
            primary.addAll(mapped.primary)
            secondary.addAll(mapped.secondary)
        }
        secondary.removeAll(primary)
        return primary to secondary
    }

    fun snapshot(
        profile: ProgramProfile,
        today: LocalDate = LocalDate.now(),
        checkin: ReadinessMood? = null
    ): BodyRecoverySnapshot {
        val custom = profile.customExercises
        val nameMap = PersonalRecords.names(profile)
        val todayEpoch = today.toEpochDay()
        val cutoff = todayEpoch - 6

        val weeklySets = HashMap<BodyRegion, Double>()
        val fatigue = HashMap<BodyRegion, Double>()
        val minHours = HashMap<BodyRegion, Double>()
        val recentNames = HashMap<BodyRegion, MutableList<String>>()

        // Последняя запись по каждому дню за 7 суток.
        val recentDays = HashMap<String, CompletionRecord>()
        for (record in profile.completionLog) {
            if (record.epochDay < cutoff || record.epochDay > todayEpoch + 1) continue
            val existing = recentDays[record.key]
            if (existing == null || record.epochDay >= existing.epochDay) {
                recentDays[record.key] = record
            }
        }

        // Подходы, сгруппированные по ключу дня и имени упражнения.
        val setsByDayAndName = HashMap<String, HashMap<String, Int>>()
        for ((key, entry) in profile.setLog) {
            if (entry.reps <= 0) continue
            val parts = key.split("|")
            if (parts.size < 3) continue
            val dayKey = parts[0]
            if (dayKey !in recentDays) continue
            val rawId = parts[1]
            val resolved = nameMap[rawId] ?: rawId
            val dayMap = setsByDayAndName.getOrPut(dayKey) { HashMap() }
            dayMap[resolved] = (dayMap[resolved] ?: 0) + 1
        }

        val sortedDays = recentDays.values.sortedByDescending { it.epochDay }
        for (record in sortedDays) {
            val hoursAgo = max(6.0, (todayEpoch - record.epochDay) * 24.0)
            val effortMultiplier = effortFactor(record.effort)
            val dayExercises = HashMap<String, Int>(setsByDayAndName[record.key].orEmpty())
            if (dayExercises.isEmpty()) {
                profile.dayPlan(record.week, record.day)?.let { day ->
                    for (ex in profile.exercises(day, record.benchSession, record.week)) {
                        dayExercises[ex.name] = (dayExercises[ex.name] ?: 0) + max(ex.sets, 1)
                    }
                }
            }

            for ((exerciseName, count) in dayExercises) {
                if (count <= 0) continue
                val mapped = regions(exerciseName, custom)
                val setWeight = count.toDouble()

                for (region in mapped.primary) {
                    weeklySets[region] = (weeklySets[region] ?: 0.0) + setWeight
                    val prev = minHours[region] ?: Double.POSITIVE_INFINITY
                    if (hoursAgo < prev) minHours[region] = hoursAgo
                    val list = recentNames.getOrPut(region) { mutableListOf() }
                    if (list.size < 3 && exerciseName !in list) list.add(exerciseName)
                    if (hoursAgo <= 96.0) {
                        val decay = max(0.0, 1.0 - (hoursAgo / (region.recoveryHours * 1.15)))
                        val stress = min(1.0, setWeight / if (region.isLarge) 7.5 else 5.5)
                        fatigue[region] = (fatigue[region] ?: 0.0) + stress * effortMultiplier * decay * 78.0
                    }
                }

                for (region in mapped.secondary) {
                    weeklySets[region] = (weeklySets[region] ?: 0.0) + setWeight * 0.45
                    val prev = minHours[region] ?: Double.POSITIVE_INFINITY
                    if (hoursAgo < prev) minHours[region] = hoursAgo
                    if (hoursAgo <= 96.0) {
                        val decay = max(0.0, 1.0 - (hoursAgo / (region.recoveryHours * 0.95)))
                        val stress = min(0.75, (setWeight * 0.45) / if (region.isLarge) 7.5 else 5.5)
                        fatigue[region] = (fatigue[region] ?: 0.0) + stress * effortMultiplier * decay * 65.0
                    }
                }
            }
        }

        val schedule = profile.schedule(today)
        val todayNames = schedule.focus?.let { profile.exercises(it).map { ex -> ex.name } }.orEmpty()
        val (todayPrimary, todaySecondary) = workedRegions(todayNames, custom)

        val states = HashMap<BodyRegion, MuscleRecoveryState>()
        for (region in BodyRegion.entries) {
            val recovery = max(15, min(100, (100.0 - (fatigue[region] ?: 0.0)).roundToInt()))
            states[region] = MuscleRecoveryState(
                region = region,
                recoveryPercent = recovery,
                weeklySets = weeklySets[region] ?: 0.0,
                hoursSinceLastWork = minHours[region],
                recentExercises = recentNames[region].orEmpty(),
                inTodayPlan = region in todayPrimary || region in todaySecondary
            )
        }

        val weightedRegions = if (todayPrimary.isEmpty()) BodyRegion.entries.filter { it.isLarge } else todayPrimary.toList()
        val avgRecovery = if (weightedRegions.isEmpty()) {
            100.0
        } else {
            weightedRegions.sumOf { states[it]?.recoveryPercent ?: 100 }.toDouble() / weightedRegions.size.toDouble()
        }

        val rawScore = (avgRecovery * 0.85 + 15.0).roundToInt() + (checkin?.readinessDelta ?: 0)
        val readiness = max(20, min(100, rawScore))

        return BodyRecoverySnapshot(
            muscles = states,
            readinessScore = readiness,
            todayPrimary = todayPrimary,
            todaySecondary = todaySecondary,
            checkin = checkin
        )
    }

    private fun effortFactor(raw: String?): Double {
        val text = raw?.lowercase().orEmpty()
        if (text.isEmpty()) return 1.0
        // Запись вида «3/10» хранит оценку до слеша; собирать все цифры подряд
        // нельзя — «3/10» превращалось в 310 и всегда давало максимальную усталость.
        val score = CycleFinish.minimumReps(text)
        if (score != null) {
            if (score >= 8) return 1.22
            if (score <= 4) return 0.78
            return 1.0
        }
        if (text.contains("тяжел") || text.contains("отказ") || text.contains("макс")) return 1.22
        if (text.contains("легк") || text.contains("лёгк") || text.contains("разгруз")) return 0.78
        return 1.0
    }

    // Связка с заменой упражнений и подбором тренировки на свежие мышцы

    data class ExerciseReadiness(val region: BodyRegion, val recoveryPercent: Int)

    private val freshCandidatesOrder = listOf(
        BodyRegion.CHEST, BodyRegion.BACK, BodyRegion.QUADS, BodyRegion.SHOULDERS,
        BodyRegion.HAMSTRINGS, BodyRegion.GLUTES, BodyRegion.BICEPS, BodyRegion.TRICEPS,
        BodyRegion.ABS, BodyRegion.CALVES
    )

    fun exerciseReadiness(
        name: String,
        snapshot: BodyRecoverySnapshot,
        custom: List<LibraryExercise> = emptyList()
    ): ExerciseReadiness? {
        val mapped = regions(name, custom)
        val target = mapped.primary.ifEmpty { mapped.secondary }
        if (target.isEmpty()) return null
        return target
            .map { ExerciseReadiness(it, snapshot.state(it).recoveryPercent) }
            .minByOrNull { it.recoveryPercent }
    }

    fun freshRegions(
        snapshot: BodyRecoverySnapshot,
        limit: Int = 3
    ): List<MuscleRecoveryState> {
        if (limit <= 0) return emptyList()
        return freshCandidatesOrder
            .map { snapshot.state(it) }
            .sortedWith(
                compareByDescending<MuscleRecoveryState> { it.recoveryPercent }
                    .thenBy { it.weeklySets }
                    .thenByDescending { it.region.isLarge }
                    .thenBy { it.region.title }
            )
            .take(limit)
    }

    fun freshSummary(snapshot: BodyRecoverySnapshot, limit: Int = 3): String =
        freshRegions(snapshot, limit).joinToString(" · ") { "${L(it.region.title)} ${it.recoveryPercent}%" }

    fun freshSwapSuggestions(
        excludingName: String,
        snapshot: BodyRecoverySnapshot,
        profile: ProgramProfile,
        week: Int,
        day: Int,
        limit: Int = 3
    ): List<ExerciseSwap.Suggestion> {
        if (limit <= 0) return emptyList()
        val custom = profile.customExercises
        val currentKey = ExerciseLibrary.normalized(excludingName)
        val excludedPrimary = regions(excludingName, custom).primary.toSet()
        val fresh = freshRegions(snapshot, limit = 6)
            .filter { it.recoveryPercent >= 80 && it.region !in excludedPrimary }
        if (fresh.isEmpty()) return emptyList()

        val all = ExerciseLibrary.all(custom)
        val loggedSet = profile.loggedExerciseNames.map { ExerciseLibrary.normalized(it) }.toSet()
        val picked = mutableListOf<ExerciseSwap.Suggestion>()
        val seenKeys = mutableSetOf(currentKey)

        for (state in fresh) {
            if (picked.size >= limit) break
            val chosen = all
                .filter { it.group.lowercase() == state.region.id && ExerciseLibrary.normalized(it.name) !in seenKeys }
                .sortedWith(
                    compareByDescending<LibraryExercise> { ExerciseLibrary.normalized(it.name) in loggedSet }
                        .thenBy { it.name }
                )
                .firstOrNull() ?: continue
            seenKeys += ExerciseLibrary.normalized(chosen.name)
            picked += ExerciseSwap.suggestion(chosen.name, excludingName, 0.0, profile, week, day)
        }
        return picked
    }

    fun freshWorkoutTemplate(
        profile: ProgramProfile,
        snapshot: BodyRecoverySnapshot
    ): WorkoutTemplate {
        val custom = profile.customExercises
        val all = ExerciseLibrary.all(custom)
        val loggedSet = profile.loggedExerciseNames.map { ExerciseLibrary.normalized(it) }.toSet()
        val top = freshRegions(snapshot, limit = 3)
        val usedKeys = mutableSetOf<String>()
        val exercises = mutableListOf<TemplateExercise>()

        top.forEachIndexed { idx, state ->
            val quota = if (idx < 2) 2 else 1
            val candidates = all
                .filter { it.group.lowercase() == state.region.id }
                .sortedWith(
                    compareByDescending<LibraryExercise> { ExerciseLibrary.normalized(it.name) in loggedSet }
                        .thenBy { it.name }
                )
            var added = 0
            for (item in candidates) {
                if (added >= quota) break
                val key = ExerciseLibrary.normalized(item.name)
                if (!usedKeys.add(key)) continue
                val reps = if (state.region.isLarge) 10 else 12
                val rest = if (state.region.isLarge) 120 else 90
                exercises += TemplateExercise(
                    name = item.name,
                    restSeconds = rest,
                    sets = List(3) { TemplateSet(0.0, reps) }
                )
                added++
            }
        }

        if (exercises.isEmpty()) {
            val fallbacks = listOf(
                BodyRegion.BACK to "Тяга верхнего блока",
                BodyRegion.BACK to "Тяга горизонтального блока",
                BodyRegion.CHEST to "Жим гантелей лёжа",
                BodyRegion.CHEST to "Жим в тренажёре от груди",
                BodyRegion.SHOULDERS to "Махи в стороны",
                BodyRegion.QUADS to "Жим ногами",
                BodyRegion.HAMSTRINGS to "Румынская тяга",
                BodyRegion.GLUTES to "Ягодичный мост со штангой",
                BodyRegion.BICEPS to "Сгибание рук с гантелями",
                BodyRegion.TRICEPS to "Разгибание рук на блоке",
                BodyRegion.ABS to "Подъём ног в висе",
                BodyRegion.CALVES to "Подъёмы на носки стоя"
            )
            for (state in top) {
                val matches = fallbacks.filter { it.first == state.region }.take(2)
                for ((_, name) in matches) {
                    val reps = if (state.region.isLarge) 10 else 12
                    val rest = if (state.region.isLarge) 120 else 90
                    exercises += TemplateExercise(
                        name = name,
                        restSeconds = rest,
                        sets = List(3) { TemplateSet(0.0, reps) }
                    )
                }
            }
        }

        val title = when {
            top.size >= 2 -> "Свежие: ${top[0].region.title} и ${top[1].region.title.lowercase()}"
            top.isNotEmpty() -> "Свежие: ${top[0].region.title}"
            else -> "Тренировка на свежие мышцы"
        }
        return WorkoutTemplate(name = title, exercises = exercises)
    }
}
