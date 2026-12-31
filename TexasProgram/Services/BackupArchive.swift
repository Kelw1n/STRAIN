import Darwin
import Foundation
import SwiftData

/// Снимок одного профиля для переноса между устройствами.
///
/// Формат намеренно плоский и совпадает по именам полей с Android-версией:
/// файл, выгруженный на iPhone, читается на Android и наоборот.
struct ProfileSnapshot: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var createdAtEpochDay: Int
    var programKind: String
    var squat5RM: Double
    var bench5RM: Double
    var deadlift5RM: Double
    var level: String
    var pull: String?
    var arms: String?
    var core: String?
    var back: String?
    var press: String?
    var completedDayKeys: [String]
    var completedBenchSessions: [Int]
    var scheduleWeekdays: [Int]
    var scheduleMode: String
    var cycleStartedEpochDay: Int
    var lastCompletionEpochDay: Int?
    var peakingActive: Bool
    var peakSquat5RM: Double?
    var peakBench5RM: Double?
    var peakDeadlift5RM: Double?
    var completionLog: [CompletionSnapshot]
    /// Свои упражнения и правки дней. Необязательное поле: в копиях, снятых до
    /// появления правок, и в файлах с Android его нет, а синтезированный
    /// декодер Swift не подставляет значения по умолчанию за отсутствующий ключ.
    var planEdits: [PlanEdit]?
    /// Фактически выполненные подходы и откаты. Тоже необязательные: в копиях,
    /// снятых раньше, этих полей нет.
    var setProgress: [String: Int]?
    var setLog: [String: SetEntry]?
    var skipped: [SkippedSnapshot]?
    var keepScreenOn: Bool?
    /// Номер цикла и своя программа. Необязательные — в старых копиях их нет.
    var cycleNumber: Int?
    var cycleWeeks: Int?
    var pausedRules: [PersonalRule]?
    var customProgram: CustomProgram?
    var fullBodyLevel: String?
    var euthanasiaInput: EuthanasiaInput?
    var autoregulationEnabled: Bool?
    var liftReports: [LiftReportSnapshot]?
    var workoutNotes: [String: String]?
    var exerciseNotes: [String: String]? = nil
    var pastExerciseNames: [String: String]? = nil
    var bodyWeightLog: [BodyWeightSnapshot]?
    var bodyMeasurements: [BodyMeasurementSnapshot]? = nil
    /// Шаг прибавки по упражнениям. Необязательное: в старых копиях его нет.
    var weightSteps: [String: Double]?
    var defaultWeightStep: Double?
    var stallDismissed: [String: Double]?
    /// Дневник питания и метод Лимара. Есть только в копиях с iPhone: Android
    /// такое поле пропускает, а копия без него питание на телефоне не трогает.
    var nutrition: NutritionData?
    /// Опыт за места в челленджах. Необязательное: в старых копиях его нет.
    var challengeAwards: [ChallengeAward]?
    /// Свои упражнения, «Мои тренировки» и тренировки вне программы.
    /// Необязательные: в старых копиях их нет.
    var customExercises: [LibraryExercise]?
    var workoutTemplates: [WorkoutTemplate]?
    var freeWorkouts: [FreeWorkoutDay]?
    /// Цель: своё время у дней и срок. Необязательные: в старых копиях их нет.
    var defaultRestSeconds: Int?
    var accessoryProgressionEnabled: Bool?
    var reminderHour: Int?
    var reminderMinute: Int?
    var reminderOffsets: [Int]?
    var reminderEnabled: Bool?
    var trainingTimes: [String: Int]?
    var goalStartEpochDay: Int?
    var goalMonths: Int?
    var pauseStart: Date? = nil
    var pauseStartEpochDay: Int? = nil
    var pauseReason: String? = nil
    var frozenWeeks: [String]? = nil
    var deloadWeek: Int? = nil
    var deloadAccessoryWeights: [String: Double]? = nil
    var deferredEpochDay: Int? = nil
}

/// Отчёт авторегуляции в копии. iOS хранит дату полем `date`, Android — номером
/// дня `epochDay`. Пишем оба и читаем любое: раньше без нужного поля копия
/// с другой платформы не открывалась целиком.
struct LiftReportSnapshot: Codable, Equatable, Sendable {
    var key: String
    var lift: MainLift
    var outcome: LiftOutcome
    var date: Date?
    var epochDay: Int?
}

/// Пропущенная тренировка в копии — с той же парой дат, что и отчёт.
struct SkippedSnapshot: Codable, Equatable, Sendable {
    var id: String?
    var week: Int
    var day: Int
    var isPeaking: Bool?
    var date: Date?
    var epochDay: Int?
    var holdsProgression: Bool
    var cycleNumber: Int?
    var reason: String? = nil
}

// Keep the ISO timestamp for older clients and the local calendar day for
// transfers between devices in different time zones.
struct BodyWeightSnapshot: Codable, Equatable, Sendable {
    var date: Date
    var weight: Double
    var epochDay: Int? = nil
}

struct BodyMeasurementSnapshot: Codable, Equatable, Sendable {
    var date: String
    var waist: Double?
    var chest: Double?
    var biceps: Double?
    var thigh: Double?
    var shoulders: Double? = nil
    var epochDay: Int? = nil
}

/// Значения перечислений в копии: iOS пишет русскую подпись («Средний»),
/// Android — имя константы («MEDIUM»). Читаем оба вида: одно такое поле
/// с другой платформы раньше роняло разбор всей копии.
enum BackupEnum {
    /// «fullBodyEOD» → «FULL_BODY_EOD» — так называются константы в Kotlin.
    static func androidCode(_ caseName: String) -> String {
        var result = ""
        var previous: Character?
        for character in caseName {
            if character.isUppercase, let previous, previous.isLowercase || previous.isNumber {
                result.append("_")
            }
            result.append(character)
            previous = character
        }
        return result.uppercased()
    }

    static func value<T: RawRepresentable & CaseIterable>(_ type: T.Type, _ raw: String) -> T? where T.RawValue == String {
        T(rawValue: raw) ?? T.allCases.first { androidCode(String(describing: $0)) == raw }
    }

    static func decode<T: RawRepresentable & CaseIterable>(_ decoder: Decoder) throws -> T where T.RawValue == String {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let result = value(T.self, raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Неизвестное значение «\(raw)»"))
        }
        return result
    }

    /// «Эвтаназия» собирает ключи упражнений из движения: iOS пишет его
    /// подписью («test-max-Тяга»), Android — именем константы («test-max-PULL»).
    /// Подходы и правки дня лежат под этими ключами, поэтому переводим их
    /// в здешний вид — иначе после переноса с Android история программы пропадает.
    static func exerciseKey(_ key: String) -> String {
        key.components(separatedBy: "|").map(localSegment).joined(separator: "|")
    }

    private static func localSegment(_ segment: String) -> String {
        for prefix in ["test-max-", "test-time-", "density-", "main-"] where segment.hasPrefix(prefix) {
            let rest = segment.dropFirst(prefix.count)
            let code = rest.prefix { $0 != "-" }
            guard let pattern = value(EuthanasiaPattern.self, String(code)) else { return segment }
            return prefix + pattern.rawValue + String(rest.dropFirst(code.count))
        }
        return segment
    }
}

struct CompletionSnapshot: Codable, Equatable, Sendable {
    var key: String
    var epochDay: Int
    var week: Int
    var day: Int
    var squat: Double?
    var bench: Double?
    var deadlift: Double?
    /// Факт, время и усилие тренировки. Необязательные: в копиях, снятых
    /// раньше, их нет — без них история теряла бы итоги тренировок.
    var actualSquat: Double? = nil
    var actualBench: Double? = nil
    var actualDeadlift: Double? = nil
    var durationSeconds: Int? = nil
    var effort: String? = nil
    var benchSession: Int? = nil
}

/// Корень файла резервной копии.
struct BackupArchive: Codable, Equatable, Sendable {
    /// Версия формата: если поля поменяются, старые файлы можно будет опознать.
    var version: Int = 1
    var exportedAt: Date = .now
    var profiles: [ProfileSnapshot]
    /// Код входа в профиль ленты: после переустановки профиль возвращается
    /// вместе с данными. Необязательный — в старых копиях его нет.
    var socialToken: String? = nil

    init(version: Int = 1, exportedAt: Date = .now, profiles: [ProfileSnapshot], socialToken: String? = nil) {
        self.version = version
        self.exportedAt = exportedAt
        self.profiles = profiles
        self.socialToken = socialToken
    }

    /// Дата выгрузки — только для справки. Android-версия долго писала сюда
    /// пустую строку, и строгий разбор отвергал всю копию целиком.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        exportedAt = (try? c.decodeIfPresent(Date.self, forKey: .exportedAt)) ?? .now
        profiles = try c.decode([ProfileSnapshot].self, forKey: .profiles)
        socialToken = try c.decodeIfPresent(String.self, forKey: .socialToken)
    }
}

enum BackupService {
    static let fileName = "strain-backup.json"

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: - Выгрузка

    static func export(_ profiles: [ProgramProfile], activeProfileID: UUID? = nil, socialToken: String? = SocialKeychain.load()) throws -> Data {
        var ordered = profiles
        if let activeProfileID, let index = ordered.firstIndex(where: { $0.profileID == activeProfileID }) {
            let active = ordered.remove(at: index)
            ordered.insert(active, at: 0)
        }
        return try encoder.encode(BackupArchive(profiles: ordered.map(snapshot), socialToken: socialToken))
    }

    /// Пишет копию во временный файл — его отдаёт системный лист «Поделиться».
    static func writeTemporaryFile(_ profiles: [ProgramProfile], activeProfileID: UUID) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try export(profiles, activeProfileID: activeProfileID).write(to: url, options: .atomic)
        return url
    }

    private static func snapshot(_ profile: ProgramProfile) throws -> ProfileSnapshot {
        ProfileSnapshot(
            id: profile.profileID.uuidString,
            name: profile.name,
            createdAtEpochDay: epochDay(profile.createdAt),
            programKind: profile.programKind.backupCode,
            squat5RM: profile.squat5RM,
            bench5RM: profile.bench5RM,
            deadlift5RM: profile.deadlift5RM,
            level: profile.level == .beginner ? "BEGINNER" : "INTERMEDIATE",
            pull: profile.pull,
            arms: profile.arms,
            core: profile.core,
            back: profile.back,
            press: profile.press,
            completedDayKeys: profile.completedDayKeys,
            completedBenchSessions: profile.completedBenchSessions,
            scheduleWeekdays: profile.scheduleWeekdays,
            scheduleMode: profile.scheduleMode == .queue ? "QUEUE" : "WEEKDAY",
            cycleStartedEpochDay: epochDay(profile.cycleStartedAt),
            lastCompletionEpochDay: profile.lastCompletionDate.map(epochDay),
            peakingActive: profile.peakingActive,
            peakSquat5RM: profile.peakSquat5RM,
            peakBench5RM: profile.peakBench5RM,
            peakDeadlift5RM: profile.peakDeadlift5RM,
            completionLog: profile.completionLog.map {
                CompletionSnapshot(
                    key: $0.key,
                    epochDay: epochDay($0.date),
                    week: $0.week,
                    day: $0.day,
                    squat: $0.squat,
                    bench: $0.bench,
                    deadlift: $0.deadlift,
                    actualSquat: $0.actualSquat,
                    actualBench: $0.actualBench,
                    actualDeadlift: $0.actualDeadlift,
                    durationSeconds: $0.durationSeconds,
                    effort: $0.effort,
                    benchSession: $0.benchSession
                )
            },
            planEdits: profile.planEdits,
            setProgress: profile.setProgress,
            setLog: profile.setLog,
            skipped: profile.skipped.map {
                SkippedSnapshot(id: $0.id, week: $0.week, day: $0.day, isPeaking: $0.isPeaking,
                                date: $0.date, epochDay: epochDay($0.date), holdsProgression: $0.holdsProgression,
                                cycleNumber: $0.cycleNumber, reason: $0.reason?.rawValue)
            },
            keepScreenOn: profile.keepScreenOn,
            cycleNumber: profile.cycleNumber,
            cycleWeeks: profile.cycleWeeks,
            pausedRules: profile.pausedRules,
            customProgram: profile.customProgram,
            fullBodyLevel: profile.fullBodyLevelRaw,
            euthanasiaInput: profile.euthanasiaInput,
            autoregulationEnabled: profile.autoregulationEnabled,
            liftReports: profile.liftReports.map {
                LiftReportSnapshot(key: $0.key, lift: $0.lift, outcome: $0.outcome, date: $0.date, epochDay: epochDay($0.date))
            },
            workoutNotes: profile.workoutNotes,
            exerciseNotes: (profile.exerciseNotes ?? [:]).isEmpty ? nil : profile.exerciseNotes,
            pastExerciseNames: profile.pastExerciseNames,
            bodyWeightLog: profile.bodyWeightLog.map {
                BodyWeightSnapshot(date: $0.date, weight: $0.weight, epochDay: epochDay($0.date))
            },
            bodyMeasurements: (profile.bodyMeasurements ?? []).isEmpty ? nil : (profile.bodyMeasurements ?? []).map {
                BodyMeasurementSnapshot(
                    date: String(format: "%04d-%02d-%02d",
                                 local.component(.year, from: $0.date),
                                 local.component(.month, from: $0.date),
                                 local.component(.day, from: $0.date)),
                    waist: $0.waist, chest: $0.chest, biceps: $0.biceps, thigh: $0.thigh, shoulders: $0.shoulders, epochDay: epochDay($0.date)
                )
            },
            weightSteps: profile.weightSteps,
            defaultWeightStep: profile.defaultWeightStep,
            stallDismissed: profile.stallDismissed,
            nutrition: try NutritionStore.readDiary(profile.profileID),
            challengeAwards: profile.challengeAwards.isEmpty ? nil : profile.challengeAwards,
            customExercises: profile.customExercises.isEmpty ? nil : profile.customExercises,
            workoutTemplates: profile.workoutTemplates.isEmpty ? nil : profile.workoutTemplates,
            freeWorkouts: profile.freeWorkouts.isEmpty ? nil : profile.freeWorkouts,
            defaultRestSeconds: profile.defaultRestSeconds,
            accessoryProgressionEnabled: profile.accessoryProgressionEnabled,
            reminderHour: profile.reminderHour,
            reminderMinute: profile.reminderMinute,
            reminderOffsets: profile.reminderOffsets,
            reminderEnabled: profile.reminderEnabled,
            trainingTimes: profile.trainingTimes.isEmpty ? nil : profile.trainingTimes,
            goalStartEpochDay: profile.goalStart.map(epochDay),
            goalMonths: profile.goalMonths == 0 ? nil : profile.goalMonths,
            pauseStart: profile.pauseStart,
            pauseStartEpochDay: profile.pauseStart.map(epochDay),
            pauseReason: profile.pauseReasonRaw,
            frozenWeeks: profile.frozenWeeks,
            deloadWeek: profile.deloadWeek,
            deloadAccessoryWeights: profile.deloadAccessoryWeights,
            deferredEpochDay: profile.deferredUntil.map(epochDay)
        )
    }

    // MARK: - Загрузка

    static func archive(from data: Data) throws -> BackupArchive {
        let archive = try decoder.decode(BackupArchive.self, from: data)
        var ids = Set<String>()
        for snapshot in archive.profiles {
            guard !snapshot.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  ids.insert(snapshot.id.lowercased()).inserted else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        return archive
    }

    /// Восстанавливает профили в хранилище, заменяя существующие с тем же идентификатором.
    ///
    /// Профиль с тем же идентификатором переписывается на месте, а не удаляется:
    /// его в этот момент показывают открытые экраны, и обращение к удалённой
    /// модели SwiftData роняет приложение.
    @discardableResult
    @MainActor
    static func restore(_ archive: BackupArchive, into context: ModelContext, existing: [ProgramProfile]) throws -> Int {
        if context.hasChanges { try context.save() }
        var nutritionUpdates: [(UUID, NutritionData)] = []
        var profiles = existing
        for snapshot in archive.profiles {
            let id = UUID(uuidString: snapshot.id)
            let result: ProgramProfile
            if let match = profiles.first(where: { $0.profileID == id }) {
                result = match
            } else {
                result = ProgramProfile(input: .demo, name: snapshot.name)
                context.insert(result)
                profiles.append(result)
            }
            fill(result, from: snapshot)
            if let data = snapshot.nutrition { nutritionUpdates.append((result.profileID, data)) }
        }
        do {
            try restoreDiaries(nutritionUpdates) { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
        SocialService.shared.invalidateCloudBackupBase()
        // Сессия содержит старые подходы и снимок отмены. После импорта она
        // иначе могла записать их поверх только что восстановленной истории.
        for snapshot in archive.profiles {
            if let id = UUID(uuidString: snapshot.id) { WorkoutSessionManager.shared.forgetProfile(id) }
        }
        return archive.profiles.count
    }

    /// Дневники лежат вне SwiftData. До успешного сохранения профилей держим
    /// прежние файлы рядом, чтобы откат не требовал места на ещё одну копию.
    private static func restoreDiaries(_ updates: [(UUID, NutritionData)], saveProfiles: () throws -> Void) throws {
        guard !updates.isEmpty else { return try saveProfiles() }
        let files = FileManager.default
        let directory = NutritionStore.defaultDirectory
        let scratch = directory.appendingPathComponent("restore-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: scratch, withIntermediateDirectories: true)
        var keepScratch = false
        defer { if !keepScratch { try? files.removeItem(at: scratch) } }

        var installed: [(file: URL, previous: URL?)] = []
        do {
            for (id, diary) in updates {
                let file = NutritionStore.fileURL(id, in: directory)
                let previous = files.fileExists(atPath: file.path) ? NutritionStore.fileURL(id, in: scratch) : nil
                if let previous { try files.copyItem(at: file, to: previous) }
                try NutritionStore.write(diary, for: id, in: directory)
                installed.append((file, previous))
            }
            try saveProfiles()
        } catch {
            for (file, previous) in installed.reversed() {
                if let previous {
                    if Darwin.rename(previous.path, file.path) != 0 { keepScratch = true }
                } else {
                    try? files.removeItem(at: file)
                }
            }
            throw error
        }
    }

    private static func fill(_ result: ProgramProfile, from snapshot: ProfileSnapshot) {
        result.name = snapshot.name
        result.profileID = UUID(uuidString: snapshot.id) ?? result.profileID
        result.createdAt = date(snapshot.createdAtEpochDay)
        result.programKind = TrainingProgramKind(backupCode: snapshot.programKind)
        func safeWeight(_ value: Double) -> Double { value.isFinite ? min(1000, max(0, value)) : 0 }
        result.squat5RM = safeWeight(snapshot.squat5RM)
        result.bench5RM = safeWeight(snapshot.bench5RM)
        result.deadlift5RM = safeWeight(snapshot.deadlift5RM)
        result.level = snapshot.level == "INTERMEDIATE" ? .intermediate : .beginner
        result.pull = snapshot.pull
        result.arms = snapshot.arms
        result.core = snapshot.core
        result.back = snapshot.back
        result.press = snapshot.press
        result.completedDayKeys = snapshot.completedDayKeys
        result.completedBenchSessions = snapshot.completedBenchSessions
        result.scheduleWeekdays = snapshot.scheduleWeekdays
        result.scheduleMode = snapshot.scheduleMode == "QUEUE" ? .queue : .weekday
        result.cycleStartedAt = date(snapshot.cycleStartedEpochDay)
        result.lastCompletionDate = snapshot.lastCompletionEpochDay.map(date)
        result.peakingActive = snapshot.peakingActive
        result.peakSquat5RM = snapshot.peakSquat5RM
        result.peakBench5RM = snapshot.peakBench5RM
        result.peakDeadlift5RM = snapshot.peakDeadlift5RM
        result.completionLog = snapshot.completionLog.map {
            CompletionRecord(
                key: $0.key,
                date: date($0.epochDay),
                week: $0.week,
                day: $0.day,
                squat: $0.squat,
                bench: $0.bench,
                deadlift: $0.deadlift,
                actualSquat: $0.actualSquat,
                actualBench: $0.actualBench,
                actualDeadlift: $0.actualDeadlift,
                durationSeconds: $0.durationSeconds,
                effort: $0.effort,
                benchSession: $0.benchSession
            )
        }
        result.planEdits = (snapshot.planEdits ?? []).map { edit in
            var edit = edit
            edit.targetID = edit.targetID.map(BackupEnum.exerciseKey)
            edit.order = edit.order?.map(BackupEnum.exerciseKey)
            return edit
        }
        result.setProgress = Dictionary((snapshot.setProgress ?? [:]).map { (BackupEnum.exerciseKey($0.key), $0.value) }, uniquingKeysWith: max)
        result.setLog = Dictionary((snapshot.setLog ?? [:]).map { (BackupEnum.exerciseKey($0.key), $0.value) }, uniquingKeysWith: { $1 })
        result.skipped = (snapshot.skipped ?? []).map {
            SkippedWorkout(id: $0.id ?? UUID().uuidString, week: $0.week, day: $0.day, isPeaking: $0.isPeaking ?? false,
                           date: $0.epochDay.map(date) ?? $0.date ?? .now, holdsProgression: $0.holdsProgression,
                           cycleNumber: $0.cycleNumber, reason: SkipReason.fromAny($0.reason))
        }
        result.keepScreenOn = snapshot.keepScreenOn ?? true
        result.cycleNumber = max(1, snapshot.cycleNumber ?? 1)
        result.cycleWeeks = snapshot.cycleWeeks
        result.pausedRules = snapshot.pausedRules
        result.customProgram = snapshot.customProgram
        // С Android стаж приходит именем константы («UNDER_YEAR»).
        result.fullBodyLevelRaw = snapshot.fullBodyLevel.flatMap { BackupEnum.value(FullBodyLevel.self, $0) }?.rawValue
            ?? FullBodyLevel.aboutYear.rawValue
        result.euthanasiaInput = snapshot.euthanasiaInput
        result.autoregulationEnabled = snapshot.autoregulationEnabled ?? false
        result.liftReports = (snapshot.liftReports ?? []).map {
            LiftReport(key: $0.key, lift: $0.lift, outcome: $0.outcome, date: $0.epochDay.map(date) ?? $0.date ?? .now)
        }
        result.workoutNotes = snapshot.workoutNotes ?? [:]
        result.exerciseNotes = (snapshot.exerciseNotes ?? [:]).isEmpty ? nil : snapshot.exerciseNotes
        result.pastExerciseNames = snapshot.pastExerciseNames.map {
            Dictionary($0.map { (BackupEnum.exerciseKey($0.key), $0.value) }, uniquingKeysWith: { _, newer in newer })
        }
        result.bodyWeightLog = (snapshot.bodyWeightLog ?? []).map { item in
            let day = item.epochDay.map { local.startOfDay(for: date($0)) } ?? item.date
            return BodyWeightEntry(date: day, weight: item.weight)
        }
        let isoFormatter = ISO8601DateFormatter()
        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let restoredMeasurements: [BodyMeasurementEntry] = (snapshot.bodyMeasurements ?? []).compactMap { item in
            let savedDay = item.epochDay.map { local.startOfDay(for: date($0)) }
            let parsed: Date? = savedDay ?? isoFormatter.date(from: item.date) ?? isoFractional.date(from: item.date) ?? {
                let parts = item.date.prefix(10).split(separator: "-").compactMap { Int($0) }
                guard parts.count == 3 else { return nil }
                var comps = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
                comps.calendar = local
                return comps.date
            }()
            guard let parsed else { return nil }
            return BodyMeasurementEntry(date: parsed, waist: item.waist, chest: item.chest, biceps: item.biceps, thigh: item.thigh, shoulders: item.shoulders)
        }
        result.bodyMeasurements = restoredMeasurements.isEmpty ? nil : restoredMeasurements
        result.weightSteps = snapshot.weightSteps ?? [:]
        let step = snapshot.defaultWeightStep ?? AccessoryHint.step
        result.defaultWeightStep = step.isFinite ? min(25, max(0.25, step)) : AccessoryHint.step
        result.stallDismissed = snapshot.stallDismissed ?? [:]
        result.challengeAwards = snapshot.challengeAwards ?? []
        result.customExercises = snapshot.customExercises ?? []
        result.workoutTemplates = snapshot.workoutTemplates ?? []
        result.freeWorkouts = snapshot.freeWorkouts ?? []
        if let value = snapshot.defaultRestSeconds { result.defaultRestSeconds = min(600, max(15, value)) }
        if let value = snapshot.accessoryProgressionEnabled { result.accessoryProgressionEnabled = value }
        if let value = snapshot.reminderHour { result.reminderHour = min(23, max(0, value)) }
        if let value = snapshot.reminderMinute { result.reminderMinute = min(59, max(0, value)) }
        if let value = snapshot.reminderOffsets { result.reminderOffsets = value }
        if let value = snapshot.reminderEnabled { result.reminderEnabled = value }
        result.trainingTimes = snapshot.trainingTimes ?? [:]
        result.goalStart = snapshot.goalStartEpochDay.map { BackupService.date($0) }
        result.goalMonths = snapshot.goalMonths ?? 0
        result.pauseStart = snapshot.pauseStartEpochDay.map { BackupService.date($0) } ?? snapshot.pauseStart
        result.pauseReasonRaw = SkipReason.fromAny(snapshot.pauseReason)?.rawValue
        result.frozenWeeks = snapshot.frozenWeeks
        result.deloadWeek = snapshot.deloadWeek
        result.deloadAccessoryWeights = snapshot.deloadAccessoryWeights
        result.deferredUntil = snapshot.deferredEpochDay.map { BackupService.date($0) }
    }

    // MARK: - Даты

    /// Номер дня от 1970-01-01 по местной дате — как `LocalDate.toEpochDay()`
    /// в Android-версии. Раньше считали по UTC, и тренировка в час ночи
    /// по Москве после переноса оказывалась во вчерашнем дне.
    static func epochDay(_ date: Date) -> Int {
        let parts = local.dateComponents([.year, .month, .day], from: date)
        guard let day = utc.date(from: parts) else { return Int(floor(date.timeIntervalSince1970 / 86_400)) }
        return Int((day.timeIntervalSince1970 / 86_400).rounded())
    }

    /// Полдень той же местной даты: от него далеко до границ суток в любом поясе.
    static func date(_ epochDay: Int) -> Date {
        let midnight = Date(timeIntervalSince1970: Double(epochDay) * 86_400)
        var parts = utc.dateComponents([.year, .month, .day], from: midnight)
        parts.hour = 12
        return local.date(from: parts) ?? midnight
    }

    private static var local: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
}
