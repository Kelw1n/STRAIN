package com.texasprogram.app.data

import com.texasprogram.app.model.CompletionRecord
import com.texasprogram.app.model.PersonalRule
import com.texasprogram.app.model.CustomProgram
import com.texasprogram.app.model.SkippedWorkout
import com.texasprogram.app.model.LiftOutcome
import com.texasprogram.app.model.LiftReport
import com.texasprogram.app.model.MainLift
import com.texasprogram.app.model.NutritionData
import com.texasprogram.app.model.PlanEdit
import com.texasprogram.app.model.SetEntry
import com.texasprogram.app.service.EuthanasiaInput
import com.texasprogram.app.service.EuthanasiaPattern
import com.texasprogram.app.service.FullBodyLevel
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ScheduleMode
import com.texasprogram.app.model.TrainingLevel
import com.texasprogram.app.model.TrainingProgramKind
import java.io.Closeable
import java.io.File
import java.nio.file.Files
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/// Снимок профиля для переноса между устройствами.
///
/// Имена полей и представление дат совпадают с iOS-версией: файл, выгруженный
/// на iPhone, читается здесь и наоборот.
@Serializable
data class ProfileSnapshot(
    val id: String,
    val name: String,
    val createdAtEpochDay: Long,
    val programKind: String,
    val squat5RM: Double,
    val bench5RM: Double,
    val deadlift5RM: Double,
    val level: String,
    val pull: String? = null,
    val arms: String? = null,
    val core: String? = null,
    val back: String? = null,
    val press: String? = null,
    val completedDayKeys: List<String> = emptyList(),
    val completedBenchSessions: List<Int> = emptyList(),
    val scheduleWeekdays: List<Int> = emptyList(),
    val scheduleMode: String = "WEEKDAY",
    val cycleStartedEpochDay: Long,
    val lastCompletionEpochDay: Long? = null,
    val peakingActive: Boolean = false,
    val peakSquat5RM: Double? = null,
    val peakBench5RM: Double? = null,
    val peakDeadlift5RM: Double? = null,
    val completionLog: List<CompletionSnapshot> = emptyList(),
    /// Свои упражнения и правки дней. Значение по умолчанию нужно для копий,
    /// снятых до появления правок, и для файлов со старых версий iOS.
    val planEdits: List<PlanEdit> = emptyList(),
    /// Факт подходов, откаты, цикл и своя программа. Значения по умолчанию нужны
    /// для копий, снятых до появления этих полей, и для файлов со старых версий.
    val setProgress: Map<String, Int>? = null,
    val setLog: Map<String, SetEntry> = emptyMap(),
    val skipped: List<SkippedSnapshot> = emptyList(),
    val keepScreenOn: Boolean = true,
    val cycleNumber: Int = 1,
    val cycleWeeks: Int? = null,
    val pausedRules: List<PersonalRule>? = null,
    val customProgram: CustomProgram? = null,
    val fullBodyLevel: String? = null,
    val euthanasiaInput: EuthanasiaInput? = null,
    val autoregulationEnabled: Boolean = false,
    val liftReports: List<LiftReportSnapshot> = emptyList(),
    val workoutNotes: Map<String, String> = emptyMap(),
    val exerciseNotes: Map<String, String>? = null,
    val pastExerciseNames: Map<String, String>? = null,
    /// Замеры веса тела. Дата — ISO-строка, как пишет iOS: раньше вес тела
    /// в копию не попадал вовсе и терялся при восстановлении.
    val bodyWeightLog: List<BodyWeightSnapshot> = emptyList(),
    val bodyMeasurements: List<BodyMeasurementSnapshot>? = null,
    /// Шаг прибавки и отклонённые застои. В старых копиях их нет.
    val weightSteps: Map<String, Double> = emptyMap(),
    val defaultWeightStep: Double = 2.5,
    val stallDismissed: Map<String, Double> = emptyMap(),
    /// Дневник и метод питания — из отдельного файла профиля. В копиях,
    /// снятых до вкладки «Питание», его нет, и тогда прежний дневник не трогаем.
    val nutrition: NutritionData? = null,
    /// Опыт за места в челленджах. В старых копиях его нет.
    val challengeAwards: List<com.texasprogram.app.model.ChallengeAward> = emptyList(),
    /// Свои упражнения, «Мои тренировки» и тренировки вне программы. В старых копиях их нет.
    val customExercises: List<com.texasprogram.app.model.LibraryExercise> = emptyList(),
    val workoutTemplates: List<com.texasprogram.app.model.WorkoutTemplate> = emptyList(),
    val freeWorkouts: List<com.texasprogram.app.model.FreeWorkoutDay> = emptyList(),
    /// Цель: своё время у дней и срок. Значения по умолчанию — для старых копий.
    val defaultRestSeconds: Int? = null,
    val accessoryProgressionEnabled: Boolean? = null,
    val reminderHour: Int? = null,
    val reminderMinute: Int? = null,
    val reminderOffsets: List<Int>? = null,
    val reminderEnabled: Boolean? = null,
    val trainingTimes: Map<String, Int> = emptyMap(),
    val goalStartEpochDay: Long? = null,
    val goalMonths: Int = 0,
    val pauseStart: String? = null,
    val pauseStartEpochDay: Long? = null,
    val pauseReason: String? = null,
    val frozenWeeks: List<String>? = null,
    val deloadWeek: Int? = null,
    val deloadAccessoryWeights: Map<String, Double>? = null,
    val deferredEpochDay: Long? = null
)

/// Отчёт авторегуляции в копии. Android хранит номер дня `epochDay`, iOS —
/// дату `date`. Пишем оба и читаем любое: раньше без нужного поля копия
/// с другой платформы не открывалась целиком.
@Serializable
data class LiftReportSnapshot(
    val key: String,
    val lift: MainLift,
    val outcome: LiftOutcome,
    val epochDay: Long? = null,
    val date: String? = null
)

/// Пропущенная тренировка в копии — с той же парой дат, что и отчёт.
@Serializable
data class SkippedSnapshot(
    val id: String? = null,
    val week: Int,
    val day: Int,
    val isPeaking: Boolean = false,
    val epochDay: Long? = null,
    val date: String? = null,
    val holdsProgression: Boolean,
    val cycleNumber: Int? = null,
    val reason: String? = null
)

@Serializable
data class BodyWeightSnapshot(
    val date: String,
    val weight: Double,
    val epochDay: Long? = null
)

@Serializable
data class BodyMeasurementSnapshot(
    val date: String,
    val waist: Double? = null,
    val chest: Double? = null,
    val biceps: Double? = null,
    val thigh: Double? = null,
    val shoulders: Double? = null,
    val epochDay: Long? = null
)

@Serializable
data class CompletionSnapshot(
    val key: String,
    val epochDay: Long,
    val week: Int,
    val day: Int,
    val squat: Double? = null,
    val bench: Double? = null,
    val deadlift: Double? = null,
    /// Факт, время и усилие тренировки. Необязательные: в копиях, снятых
    /// раньше, их нет — без них история теряла бы итоги тренировок.
    val actualSquat: Double? = null,
    val actualBench: Double? = null,
    val actualDeadlift: Double? = null,
    val durationSeconds: Int? = null,
    val effort: String? = null,
    val benchSession: Int? = null
)

@Serializable
data class BackupArchive(
    val version: Int = 1,
    /// ISO 8601 без долей секунды: так дату читает и iOS-версия.
    val exportedAt: String = "",
    val profiles: List<ProfileSnapshot> = emptyList(),
    /// Код входа в профиль ленты: после переустановки профиль возвращается
    /// вместе с данными. В старых копиях его нет.
    val socialToken: String? = null
)

object BackupService {
    const val FILE_NAME = "strain-backup.json"

    private val json = Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
        encodeDefaults = true
        prettyPrint = true
    }

    /// `nutrition` — питание профиля по его идентификатору: оно лежит не в профиле, а в файле.
    fun export(
        profiles: List<ProgramProfile>,
        socialToken: String? = null,
        activeProfileId: String? = null,
        nutrition: (String) -> NutritionData? = { null }
    ): String =
        json.encodeToString(
            BackupArchive(
                exportedAt = java.time.Instant.now().truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString(),
                profiles = profiles.sortedByDescending { it.id == activeProfileId }.map { snapshot(it, nutrition(it.id)) },
                socialToken = socialToken
            )
        )

    fun parse(text: String): BackupArchive {
        val archive = json.decodeFromString<BackupArchive>(text)
        val ids = mutableSetOf<String>()
        require(archive.profiles.all { it.id.isNotBlank() && ids.add(it.id.lowercase()) })
        return archive
    }

    /// iPhone пишет UUID прописными буквами, Android обычно использует строчные.
    fun matchExistingProfiles(archive: BackupArchive, existing: List<ProgramProfile>): BackupArchive {
        val byId = existing.associateBy { it.id.lowercase() }
        return archive.copy(profiles = archive.profiles.map { snapshot ->
            val match = byId[snapshot.id.lowercase()]
            if (match == null) snapshot
            else snapshot.copy(
                id = match.id,
                setProgress = snapshot.setProgress ?: match.setProgress,
                defaultRestSeconds = snapshot.defaultRestSeconds ?: match.defaultRestSeconds,
                accessoryProgressionEnabled = snapshot.accessoryProgressionEnabled ?: match.accessoryProgressionEnabled,
                reminderHour = snapshot.reminderHour ?: match.reminderHour,
                reminderMinute = snapshot.reminderMinute ?: match.reminderMinute,
                reminderOffsets = snapshot.reminderOffsets ?: match.reminderOffsets,
                reminderEnabled = snapshot.reminderEnabled ?: match.reminderEnabled
            )
        })
    }

    /// Сначала пишем все дневники во временный каталог на том же диске.
    /// Старые копии без питания не должны менять файлы на телефоне.
    internal class DiaryImport(private val directory: File) : Closeable {
        private var scratch: File? = null
        private val files = mutableListOf<Pair<File, File>>()
        private var keepScratch = false

        fun prepare(archive: BackupArchive) {
            for (snapshot in archive.profiles) {
                val diary = snapshot.nutrition ?: continue
                val staging = scratch ?: run {
                    directory.mkdirs()
                    Files.createTempDirectory(directory.toPath(), "restore-").toFile().also { scratch = it }
                }
                NutritionStore.write(staging, snapshot.id, diary)
                files.add(NutritionStore.file(staging, snapshot.id) to NutritionStore.file(directory, snapshot.id))
            }
        }

        fun install() {
            val installed = mutableListOf<Pair<File, File?>>()
            try {
                for ((source, target) in files) {
                    val previous = if (target.exists()) File(source.path + ".old") else null
                    if (previous != null) {
                        // На некоторых устройствах жёсткие ссылки недоступны.
                        try {
                            Files.createLink(previous.toPath(), target.toPath())
                        } catch (_: java.io.IOException) {
                            Files.copy(target.toPath(), previous.toPath())
                        } catch (_: UnsupportedOperationException) {
                            Files.copy(target.toPath(), previous.toPath())
                        }
                    }
                    installed.add(target to previous)
                    NutritionStore.replaceFile(source, target)
                }
            } catch (failure: Exception) {
                for ((target, previous) in installed.asReversed()) {
                    try {
                        if (previous == null) Files.deleteIfExists(target.toPath())
                        else NutritionStore.replaceFile(previous, target)
                    } catch (rollback: Exception) {
                        keepScratch = true
                        failure.addSuppressed(rollback)
                    }
                }
                throw failure
            }
        }

        override fun close() {
            if (!keepScratch) scratch?.deleteRecursively()
        }
    }

    fun restoreNutrition(archive: BackupArchive, directory: File) {
        DiaryImport(directory).use { diaries ->
            diaries.prepare(archive)
            diaries.install()
        }
    }

    private fun snapshot(profile: ProgramProfile, nutrition: NutritionData?) = ProfileSnapshot(
        id = profile.id,
        name = profile.name,
        createdAtEpochDay = profile.createdAtEpochDay,
        programKind = profile.programKind.name,
        squat5RM = profile.squat5RM,
        bench5RM = profile.bench5RM,
        deadlift5RM = profile.deadlift5RM,
        level = if (profile.level == TrainingLevel.BEGINNER) "BEGINNER" else "INTERMEDIATE",
        pull = profile.pull,
        arms = profile.arms,
        core = profile.core,
        back = profile.back,
        press = profile.press,
        completedDayKeys = profile.completedDayKeys,
        completedBenchSessions = profile.completedBenchSessions,
        scheduleWeekdays = profile.scheduleWeekdays,
        scheduleMode = if (profile.scheduleMode == ScheduleMode.QUEUE) "QUEUE" else "WEEKDAY",
        cycleStartedEpochDay = profile.cycleStartedEpochDay,
        lastCompletionEpochDay = profile.lastCompletionEpochDay,
        peakingActive = profile.peakingActive,
        peakSquat5RM = profile.peakSquat5RM,
        peakBench5RM = profile.peakBench5RM,
        peakDeadlift5RM = profile.peakDeadlift5RM,
        completionLog = profile.completionLog.map {
            CompletionSnapshot(
                it.key, it.epochDay, it.week, it.day, it.squat, it.bench, it.deadlift,
                it.actualSquat, it.actualBench, it.actualDeadlift, it.durationSeconds, it.effort, it.benchSession
            )
        },
        planEdits = profile.planEdits,
        setProgress = profile.setProgress,
        setLog = profile.setLog,
        skipped = profile.skipped.map {
            SkippedSnapshot(it.id, it.week, it.day, it.isPeaking, it.epochDay, isoDate(it.epochDay), it.holdsProgression, it.cycleNumber, it.reason?.name?.lowercase())
        },
        keepScreenOn = profile.keepScreenOn,
        cycleNumber = profile.cycleNumber,
        cycleWeeks = profile.cycleWeeks,
        pausedRules = profile.pausedRules,
        customProgram = profile.customProgram,
        fullBodyLevel = profile.fullBodyLevel.name,
        euthanasiaInput = profile.euthanasiaInput,
        autoregulationEnabled = profile.autoregulationEnabled,
        liftReports = profile.liftReports.map {
            LiftReportSnapshot(it.key, it.lift, it.outcome, it.epochDay, isoDate(it.epochDay))
        },
        workoutNotes = profile.workoutNotes,
        exerciseNotes = profile.exerciseNotes.takeIf { it.isNotEmpty() },
        pastExerciseNames = profile.pastExerciseNames,
        bodyWeightLog = profile.bodyWeightLog.map { BodyWeightSnapshot(isoDate(it.epochDay), it.weight, it.epochDay) },
        bodyMeasurements = profile.bodyMeasurements.takeIf { it.isNotEmpty() }?.map {
            BodyMeasurementSnapshot(isoDate(it.epochDay), it.waist, it.chest, it.biceps, it.thigh, it.shoulders, it.epochDay)
        },
        weightSteps = profile.weightSteps,
        defaultWeightStep = profile.defaultWeightStep,
        stallDismissed = profile.stallDismissed,
        nutrition = nutrition,
        challengeAwards = profile.challengeAwards,
        customExercises = profile.customExercises,
        workoutTemplates = profile.workoutTemplates,
        freeWorkouts = profile.freeWorkouts,
        defaultRestSeconds = profile.defaultRestSeconds,
        accessoryProgressionEnabled = profile.accessoryProgressionEnabled,
        reminderHour = profile.reminderHour,
        reminderMinute = profile.reminderMinute,
        reminderOffsets = profile.reminderOffsets,
        reminderEnabled = profile.reminderEnabled,
        trainingTimes = profile.trainingTimes,
        goalStartEpochDay = profile.goalStartEpochDay,
        goalMonths = profile.goalMonths,
        pauseStart = profile.pauseStartEpochDay?.let(::isoDate),
        pauseStartEpochDay = profile.pauseStartEpochDay,
        pauseReason = profile.pauseReason?.name?.lowercase(),
        frozenWeeks = profile.frozenWeeks.takeIf { it.isNotEmpty() },
        deloadWeek = profile.deloadWeek,
        deloadAccessoryWeights = profile.deloadAccessoryWeights,
        deferredEpochDay = profile.deferredEpochDay
    )

    private fun safeWeight(value: Double): Double = if (value.isFinite()) value.coerceIn(0.0, 1000.0) else 0.0

    fun profile(snapshot: ProfileSnapshot) = ProgramProfile(
        id = snapshot.id,
        name = snapshot.name,
        createdAtEpochDay = snapshot.createdAtEpochDay,
        // Код строковый и совпадает с iOS. Неизвестное имя — старый файл,
        // такие всегда были техасом.
        programKind = TrainingProgramKind.entries.firstOrNull { it.name == snapshot.programKind }
            ?: TrainingProgramKind.TEXAS,
        squat5RM = safeWeight(snapshot.squat5RM),
        bench5RM = safeWeight(snapshot.bench5RM),
        deadlift5RM = safeWeight(snapshot.deadlift5RM),
        level = if (snapshot.level == "INTERMEDIATE") TrainingLevel.INTERMEDIATE else TrainingLevel.BEGINNER,
        pull = snapshot.pull,
        arms = snapshot.arms,
        core = snapshot.core,
        back = snapshot.back,
        press = snapshot.press,
        completedDayKeys = snapshot.completedDayKeys,
        completedBenchSessions = snapshot.completedBenchSessions,
        completionLog = snapshot.completionLog.map {
            CompletionRecord(
                it.key, it.epochDay, it.week, it.day, it.squat, it.bench, it.deadlift,
                it.actualSquat, it.actualBench, it.actualDeadlift, it.durationSeconds, it.effort, it.benchSession
            )
        },
        planEdits = snapshot.planEdits.map { edit ->
            edit.copy(targetKey = edit.targetKey?.let(::exerciseKey), order = edit.order?.map(::exerciseKey))
        },
        setProgress = snapshot.setProgress.orEmpty().mapKeys { exerciseKey(it.key) },
        setLog = snapshot.setLog.mapKeys { exerciseKey(it.key) },
        skipped = snapshot.skipped.mapNotNull { entry ->
            val day = entry.epochDay ?: entry.date?.let(::epochDayOf) ?: return@mapNotNull null
            SkippedWorkout(entry.id ?: java.util.UUID.randomUUID().toString(), entry.week, entry.day, entry.isPeaking, day, entry.holdsProgression, entry.cycleNumber, com.texasprogram.app.model.SkipReason.fromAny(entry.reason))
        },
        keepScreenOn = snapshot.keepScreenOn,
        cycleNumber = snapshot.cycleNumber.coerceAtLeast(1),
        cycleWeeks = snapshot.cycleWeeks,
        pausedRules = snapshot.pausedRules,
        customProgram = snapshot.customProgram,
        // С iPhone стаж приходит подписью («Меньше года»), а не именем константы.
        fullBodyLevel = snapshot.fullBodyLevel
            ?.let { raw -> FullBodyLevel.entries.firstOrNull { it.name == raw || it.title == raw } }
            ?: FullBodyLevel.ABOUT_YEAR,
        euthanasiaInput = snapshot.euthanasiaInput,
        autoregulationEnabled = snapshot.autoregulationEnabled,
        liftReports = snapshot.liftReports.mapNotNull { entry ->
            val day = entry.epochDay ?: entry.date?.let(::epochDayOf) ?: return@mapNotNull null
            LiftReport(entry.key, entry.lift, entry.outcome, day)
        },
        workoutNotes = snapshot.workoutNotes,
        exerciseNotes = snapshot.exerciseNotes.orEmpty(),
        pastExerciseNames = snapshot.pastExerciseNames?.mapKeys { exerciseKey(it.key) },
        bodyWeightLog = snapshot.bodyWeightLog.mapNotNull { entry ->
            measurementDay(entry.epochDay, entry.date)?.let { com.texasprogram.app.model.BodyWeightEntry(it, entry.weight) }
        },
        bodyMeasurements = snapshot.bodyMeasurements.orEmpty().mapNotNull { entry ->
            measurementDay(entry.epochDay, entry.date)?.let {
                com.texasprogram.app.model.BodyMeasurementEntry(it, entry.waist, entry.chest, entry.biceps, entry.thigh, entry.shoulders)
            }
        },
        weightSteps = snapshot.weightSteps,
        defaultWeightStep = if (snapshot.defaultWeightStep.isFinite()) snapshot.defaultWeightStep.coerceIn(0.25, 25.0) else 2.5,
        stallDismissed = snapshot.stallDismissed,
        challengeAwards = snapshot.challengeAwards,
        customExercises = snapshot.customExercises,
        workoutTemplates = snapshot.workoutTemplates,
        freeWorkouts = snapshot.freeWorkouts,
        defaultRestSeconds = (snapshot.defaultRestSeconds ?: 180).coerceIn(15, 600),
        accessoryProgressionEnabled = snapshot.accessoryProgressionEnabled ?: true,
        reminderHour = (snapshot.reminderHour ?: 18).coerceIn(0, 23),
        reminderMinute = (snapshot.reminderMinute ?: 0).coerceIn(0, 59),
        reminderOffsets = snapshot.reminderOffsets ?: listOf(0),
        reminderEnabled = snapshot.reminderEnabled ?: false,
        trainingTimes = snapshot.trainingTimes,
        goalStartEpochDay = snapshot.goalStartEpochDay,
        goalMonths = snapshot.goalMonths,
        scheduleWeekdays = snapshot.scheduleWeekdays,
        scheduleMode = if (snapshot.scheduleMode == "QUEUE") ScheduleMode.QUEUE else ScheduleMode.WEEKDAY,
        cycleStartedEpochDay = snapshot.cycleStartedEpochDay,
        lastCompletionEpochDay = snapshot.lastCompletionEpochDay,
        peakingActive = snapshot.peakingActive,
        peakSquat5RM = snapshot.peakSquat5RM,
        peakBench5RM = snapshot.peakBench5RM,
        peakDeadlift5RM = snapshot.peakDeadlift5RM,
        pauseStartEpochDay = snapshot.pauseStartEpochDay ?: snapshot.pauseStart?.let(::epochDayOf),
        pauseReason = com.texasprogram.app.model.SkipReason.fromAny(snapshot.pauseReason),
        frozenWeeks = snapshot.frozenWeeks.orEmpty(),
        deloadWeek = snapshot.deloadWeek,
        deloadAccessoryWeights = snapshot.deloadAccessoryWeights,
        deferredEpochDay = snapshot.deferredEpochDay
    )

    /// «Эвтаназия» собирает ключи упражнений из движения: Android пишет его
    /// именем константы («test-max-PULL»), iOS — подписью («test-max-Тяга»).
    /// Подходы и правки дня лежат под этими ключами, поэтому переводим их
    /// в здешний вид — иначе после переноса с iPhone история программы пропадает.
    fun exerciseKey(key: String): String = key.split("|").joinToString("|") { segment ->
        val prefix = patternPrefixes.firstOrNull(segment::startsWith) ?: return@joinToString segment
        val rest = segment.removePrefix(prefix)
        val code = rest.substringBefore("-")
        val pattern = EuthanasiaPattern.entries.firstOrNull { it.title == code } ?: return@joinToString segment
        prefix + pattern.name + rest.removePrefix(code)
    }

    private val patternPrefixes = listOf("test-max-", "test-time-", "density-", "main-")

    private fun measurementDay(day: Long?, iso: String): Long? =
        day?.takeIf { it in java.time.LocalDate.MIN.toEpochDay()..java.time.LocalDate.MAX.toEpochDay() }
            ?: epochDayOf(iso)

    /// Дата для iOS: начало дня в местном часовом поясе.
    private fun isoDate(epochDay: Long): String =
        java.time.LocalDate.ofEpochDay(epochDay).atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toInstant().toString()

    /// Дата из копии iOS обратно в номер дня — в местном часовом поясе.
    private fun epochDayOf(iso: String): Long? = runCatching {
        java.time.Instant.parse(iso).atZone(java.time.ZoneId.systemDefault()).toLocalDate().toEpochDay()
    }.getOrElse {
        runCatching { java.time.LocalDate.parse(iso.take(10)).toEpochDay() }.getOrNull()
    }
}
