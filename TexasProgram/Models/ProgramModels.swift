import Foundation
import SwiftData

enum TrainingProgramKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case texas = "Техасский метод"
    case upperLower = "Верх / Низ"
    case fullBody = "Фулбади"
    case proTexas = "Продвинутый техас"
    case euthanasia = "Эвтаназия худобы"
    case custom = "Своя программа"

    var id: String { rawValue }

    /// Готовые программы предлагаются при первом запуске, своя собирается отдельно.
    static var ready: [TrainingProgramKind] { [.texas, .upperLower, .fullBody, .proTexas, .euthanasia] }

    var subtitle: String {
        switch self {
        case .texas: return "12 недель · 3 тренировки в неделю · расчёт по 5ПМ"
        case .upperLower: return "1–52 недели · 4 тренировки в неделю · расчёт по 1ПМ"
        case .fullBody: return "1–52 недели · 3 тренировки в неделю · всё тело каждый раз"
        case .proTexas: return "20 недель · 10 двухнедельных блоков · расчёт по 5ПМ"
        case .euthanasia: return "8 недель · 3 тренировки · прогрессия по плотности"
        case .custom: return "Своя схема, свои упражнения, свои недели"
        }
    }

    /// От какого максимума считается программа.
    var usesFiveRepMax: Bool { self == .texas || self == .fullBody || self == .proTexas }

    /// Идёт ли по программе волна «Жим 14».
    var hasBenchWave: Bool { self == .upperLower }

    /// Код в файле копии. Совпадает с Android-версией, поэтому строковый,
    /// а не порядковый: перестановка вариантов не должна ломать старые файлы.
    var backupCode: String {
        switch self {
        case .texas: return "TEXAS"
        case .upperLower: return "UPPER_LOWER"
        case .fullBody: return "FULL_BODY"
        case .proTexas: return "PRO_TEXAS"
        case .euthanasia: return "EUTHANASIA"
        case .custom: return "CUSTOM"
        }
    }

    init(backupCode: String) {
        switch backupCode {
        case "UPPER_LOWER": self = .upperLower
        case "FULL_BODY": self = .fullBody
        case "PRO_TEXAS": self = .proTexas
        case "EUTHANASIA": self = .euthanasia
        case "CUSTOM": self = .custom
        default: self = .texas
        }
    }
}

enum TrainingLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case beginner = "Начальный"
    case intermediate = "Средний"

    var id: String { rawValue }
}

enum AdditionalExerciseCategory: String, CaseIterable, Identifiable, Hashable {
    case pull = "Дополнительная тяга"
    case arms = "Руки"
    case core = "Кор"
    case back = "Спина"
    case press = "Вертикальный жим"

    var id: String { rawValue }

    var options: [String] {
        switch self {
        case .pull:
            return ["Становая тяга с плинтов (ниже колена)", "Тяга трэп-грифа", "Румынская тяга", "Становая тяга рывковым хватом на прямых ногах", "Обратная гиперэкстензия", "Glute Ham Raise (GHR)"]
        case .arms:
            return ["Растянутый суперсет: бицепс + трицепс"]
        case .core:
            return ["Копенгагенская планка", "Молитва в блоке", "Скручивания лёжа на полу", "Подъём ног в висе", "Скручивания на фитболе"]
        case .back:
            return ["Подтягивания", "Тяга верхнего блока узким/широким хватом", "Вертикальная тяга в хамере", "Тяга Пендли", "Тяга в наклоне", "Горизонтальная тяга блока узким/широким хватом"]
        case .press:
            return ["Жим штанги стоя", "Жим гантелей сидя", "Армейский жим гирь", "Отжимания в стойке на руках", "Z-жим"]
        }
    }
}

/// Запись о выполненной тренировке: когда и с какими весами основных движений.
///
/// Веса сохраняем в момент отметки, а не считаем потом заново: максимумы можно
/// поменять в настройках, и тогда история задним числом стала бы неверной.
struct CompletionRecord: Codable, Equatable, Hashable, Sendable, Identifiable {
    let key: String
    var date: Date
    let week: Int
    let day: Int
    /// Рабочие веса приседа, жима и тяги в этот день; нет упражнения — нет и веса.
    var squat: Double?
    var bench: Double?
    var deadlift: Double?
    /// Что реально поднято в этот день, если подходы записывались.
    /// Необязательные: у дней без записей факта просто нет.
    var actualSquat: Double? = nil
    var actualBench: Double? = nil
    var actualDeadlift: Double? = nil
    var durationSeconds: Int? = nil
    var effort: String? = nil
    var benchSession: Int? = nil

    var id: String { key + "-" + String(Int(date.timeIntervalSince1970)) }
}

/// Как невыполненные тренировки раскладываются по календарю.
enum ScheduleMode: String, CaseIterable, Codable, Identifiable, Sendable {
    /// День недели задаёт тип тренировки: в понедельник — понедельничная,
    /// просто ближайшей невыполненной недели.
    case weekday = "По дням недели"
    /// Невыполненные идут строго подряд по ближайшим тренировочным дням,
    /// даже если тип дня не совпадает с днём недели.
    case queue = "Очередь"

    var id: String { rawValue }

    var explanation: String {
        switch self {
        case .weekday:
            return "В понедельник — понедельничная тренировка, в четверг — четверговая. Пропущенная не теряется: она достанется следующему такому же дню недели."
        case .queue:
            return "Невыполненные тренировки идут строго подряд по ближайшим тренировочным дням. Пропустил четверг — сделаешь его в ближайший тренировочный день, каким бы он ни был."
        }
    }
}

struct ProgramInput: Equatable, Codable, Sendable {
    var squat5RM: Double
    var bench5RM: Double
    var deadlift5RM: Double
    var level: TrainingLevel
    var pull: String?
    var arms: String?
    var core: String?
    var back: String?
    var press: String?

    static let demo = ProgramInput(squat5RM: 100, bench5RM: 100, deadlift5RM: 100, level: .intermediate, pull: nil, arms: nil, core: "Копенгагенская планка", back: nil, press: nil)
}

struct UpperLowerInput: Equatable, Codable, Sendable {
    var squat1RM: Double
    var bench1RM: Double
    var deadlift1RM: Double

    static let demo = UpperLowerInput(squat1RM: 100, bench1RM: 100, deadlift1RM: 130)
}

enum LoadPrescription: Equatable, Hashable, Codable, Sendable {
    case kilograms(Double)
    case rpe(String)
    case repRange(String)
    case testOneRepMax

    private enum CodingKeys: String, CodingKey { case kind, value }
    private enum Kind: String, Codable { case kilograms, rpe, repRange, testOneRepMax }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try values.decode(Kind.self, forKey: .kind)
        switch kind {
        case .kilograms: self = .kilograms(try values.decode(Double.self, forKey: .value))
        case .rpe: self = .rpe(try values.decode(String.self, forKey: .value))
        case .repRange: self = .repRange(try values.decode(String.self, forKey: .value))
        case .testOneRepMax: self = .testOneRepMax
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .kilograms(let value):
            try values.encode(Kind.kilograms, forKey: .kind); try values.encode(value, forKey: .value)
        case .rpe(let value):
            try values.encode(Kind.rpe, forKey: .kind); try values.encode(value, forKey: .value)
        case .repRange(let value):
            try values.encode(Kind.repRange, forKey: .kind); try values.encode(value, forKey: .value)
        case .testOneRepMax:
            try values.encode(Kind.testOneRepMax, forKey: .kind)
        }
    }

    var displayText: String {
        switch self {
        case .kilograms(let value):
            return WeightFormat.kilogramsPrecise(value)
        case .rpe(let value): return value
        case .repRange(let value): return value
        case .testOneRepMax: return "Тест 1ПМ"
        }
    }
}

struct ExercisePrescription: Identifiable, Equatable, Hashable, Codable, Sendable {
    /// Стабильный идентификатор: имя упражнения уникально внутри дня.
    /// Случайный UUID здесь ломал бы identity во ForEach при каждом пересчёте плана.
    let id: String
    let name: String
    let sets: Int
    let reps: String
    let load: LoadPrescription
    let isOptional: Bool
    /// Номер тренировки в волне «Жим 14», если упражнение — часть жимовой волны.
    let benchSession: Int?
    var supersetID: String? = nil
    var personal: PersonalStage? = nil

    /// Старые планы хранили два движения в одном названии.
    var splitNames: [String] {
        guard name.localizedCaseInsensitiveContains("суперсет"), name.contains("+") else { return [] }
        let title = name.components(separatedBy: ":").last ?? name
        return title.components(separatedBy: "+").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).localizedCapitalized }.filter { !$0.isEmpty }
    }

    init(id: String? = nil, name: String, sets: Int, reps: String, load: LoadPrescription, isOptional: Bool = false, benchSession: Int? = nil, supersetID: String? = nil) {
        self.id = id ?? name; self.name = name; self.sets = sets; self.reps = reps; self.load = load; self.isOptional = isOptional; self.benchSession = benchSession; self.supersetID = supersetID
    }

    /// Число повторов из плана. У диапазона «8-10» берём нижнюю границу:
    /// записывать за человека верхнюю — приписывать ему работу, которой не было.
    var plannedReps: Int? {
        let digits = reps.split(whereSeparator: { !$0.isNumber })
        return digits.first.flatMap { Int($0) }
    }

    /// Верх диапазона повторов: из «8–12» это 12, из «5» — 5.
    /// Именно его надо закрыть во всех подходах, чтобы прибавить вес.
    var topReps: Int? {
        reps.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.max()
    }

    /// Упражнение без назначенного веса — подсобка, которую программа не считает.
    var needsOwnWeight: Bool {
        switch load {
        case .kilograms, .testOneRepMax: return false
        case .rpe, .repRange: return true
        }
    }
}

/// Подсказка по рабочему весу подсобки.
struct AccessoryHint: Equatable, Sendable {
    /// Шаг прибавки. Два блина по 1,25 — самая мелкая пара, которая есть
    /// в обычном зале; меньше прибавить всё равно нечем.
    static let step: Double = 2.5

    /// Нет веса — упражнение делается впервые, число брать неоткуда.
    let weight: Double?
    /// Вес вырос по сравнению с прошлым разом.
    let isStepUp: Bool
    let text: String
    /// Застой: три тренировки на одном весе без роста — предлагаем сбросить.
    var isDeload: Bool = false
    /// Кнопка «Не сбрасывать» показывается только при застое, а не на плановой разгрузке.
    var canDismissStall: Bool = false
}

struct WorkoutDayPlan: Identifiable, Equatable, Hashable, Codable, Sendable {
    let id: String
    let number: Int
    let title: String
    let exercises: [ExercisePrescription]
}

struct WorkoutWeekPlan: Identifiable, Equatable, Hashable, Codable, Sendable {
    let id: Int
    let number: Int
    let days: [WorkoutDayPlan]
}

struct WorkoutPlan: Equatable, Codable, Sendable {
    let weeks: [WorkoutWeekPlan]
    let isPeaking: Bool
}

@Model
final class ProgramProfile {
    var profileID: UUID = UUID()
    var name: String = "Профиль"
    var createdAt: Date = Date()
    var programKindRaw: String = TrainingProgramKind.texas.rawValue
    var squat5RM: Double
    var bench5RM: Double
    var deadlift5RM: Double
    var levelRaw: String
    var pull: String?
    var arms: String?
    var core: String?
    var back: String?
    var press: String?
    var completedDayKeys: [String]
    /// Когда какая тренировка была отмечена. Ключей в `completedDayKeys` мало
    /// для графиков: там нет дат, а без них прогресс во времени не построить.
    var completionLog: [CompletionRecord] = []
    /// Сколько подходов закрыто в каждом упражнении: ключ «деньПлана|идентификаторУпражнения».
    var setProgress: [String: Int] = [:]
    /// Длительность отдыха, который запускается сам после отметки подхода.
    var defaultRestSeconds: Int = 180
    /// Свои упражнения и правки дней. Свойство новое: у существующих профилей
    /// подставится пустой список, и план останется прежним.
    var planEdits: [PlanEdit] = []
    /// Что реально сделано в подходе: ключ «деньПлана|упражнение|номерПодхода».
    var setLog: [String: SetEntry] = [:]
    var pastExerciseNames: [String: String]?
    /// Пропущенные тренировки.
    var skipped: [SkippedWorkout] = []
    /// Не гасить экран, пока открыта тренировка.
    var keepScreenOn: Bool = true
    /// Какой проход программы идёт. Первый цикл ключи не меняет.
    var cycleNumber: Int = 1
    /// nil сохраняет исходную длительность старого профиля.
    var cycleWeeks: Int?
    /// Незавершённые схемы при смене программы.
    var pausedRules: [PersonalRule]?
    var customProgram: CustomProgram?
    /// Стаж для фулбади: от него зависит схема прогрессии.
    var fullBodyLevelRaw: String = FullBodyLevel.aboutYear.rawValue
    /// Вход «Эвтаназии»: три движения с тестами. У остальных программ не используется.
    var euthanasiaInput: EuthanasiaInput?
    /// Подстраивать ли веса под то, как прошёл тяжёлый день.
    /// По умолчанию выключено: классический техас линеен по замыслу.
    var autoregulationEnabled: Bool = false
    /// Оценки тяжёлых дней по движениям.
    var liftReports: [LiftReport] = []
    /// Заметка к тренировке: ключ дня плана.
    var workoutNotes: [String: String] = [:]
    /// Липкие заметки к конкретным упражнениям: подтягиваются на следующей тренировке.
    var exerciseNotes: [String: String]?
    /// Замеры веса тела, по одному на дату.
    var bodyWeightLog: [BodyWeightEntry] = []
    /// Замеры обхватов тела в см (талия, грудь, бицепс, бедро).
    var bodyMeasurements: [BodyMeasurementEntry]?
    /// Свои упражнения библиотеки.
    var customExercises: [LibraryExercise] = []
    /// «Мои тренировки» — шаблоны, которые запускаются в любой день.
    var workoutTemplates: [WorkoutTemplate] = []
    /// Тренировки вне программы: по шаблону, из каталога или пустые.
    var freeWorkouts: [FreeWorkoutDay] = []
    /// Опыт за места в законченных челленджах: один раз за каждый челлендж.
    var challengeAwards: [ChallengeAward] = []
    /// Вести ли рабочий вес подсобки по записям прошлых тренировок.
    var accessoryProgressionEnabled: Bool = true
    /// Шаг прибавки по упражнениям: ключ — нормализованное название.
    /// Нет записи — обычные 2,5 кг. Нужен там, где мелких блинов нет
    /// (жим лёжа, тренажёр с плитками по 5 кг) или, наоборот, шаг мельче.
    var weightSteps: [String: Double] = [:]
    /// Шаг для всех упражнений без своего: зависит от самых мелких блинов в зале.
    /// По умолчанию 2,5 кг — пара блинов по 1,25.
    var defaultWeightStep: Double = AccessoryHint.step
    /// Застой, который человек решил не сбрасывать: упражнение → вес.
    /// На другом весе предложение вернётся.
    var stallDismissed: [String: Double] = [:]
    /// Напоминание о тренировке в дни расписания.
    var reminderEnabled: Bool = false
    /// Время тренировки (и напоминания «в начале») по умолчанию — для всех дней.
    var reminderHour: Int = 18
    var reminderMinute: Int = 0
    /// Своё время у каждого дня: номер дня недели строкой → минуты от полуночи.
    /// Пусто — у всех дней одно время, `reminderHour:reminderMinute`.
    var trainingTimes: [String: Int] = [:]
    /// За сколько минут до тренировки напоминать: 0 — в её начале. До трёх.
    var reminderOffsets: [Int] = [0]
    /// Срок цели: с какого дня и на сколько месяцев. 0 месяцев — без срока.
    var goalStart: Date?
    var goalMonths: Int = 0
    var completedBenchSessions: [Int] = []
    /// Дни недели тренировок в нумерации `Calendar` (1 — воскресенье). Пусто — значения по умолчанию.
    var scheduleWeekdays: [Int] = []
    /// Явная привязка недели плана к календарю: номер недели и понедельник её календарной недели.
    /// Используется только в режиме «по дням недели».
    var scheduleAnchorWeek: Int = 0
    var scheduleAnchorDate: Date?
    /// Как план ложится на календарь. Свойство новое: у существующих профилей
    /// подставится значение по умолчанию, то есть режим по дням недели.
    var scheduleModeRaw: String = ScheduleMode.weekday.rawValue
    /// Дата последней отметки. В режиме очереди по ней видно, что сегодня уже тренировались.
    var lastCompletionDate: Date?
    var cycleStartedAt: Date
    var peakingActive: Bool
    var peakSquat5RM: Double?
    var peakBench5RM: Double?
    var peakDeadlift5RM: Double?
    /// Режим паузы (отпуск / болезнь): замораживает серию недель и отключает напоминания.
    var pauseStart: Date?
    var pauseReasonRaw: String?
    /// Понедельники («YYYY-MM-DD»), замороженные во время пауз.
    var frozenWeeks: [String]?
    /// Номер недели текущего цикла, для которой включена разгрузка (−20% весов).
    var deloadWeek: Int?
    /// Рабочие веса подсобки в момент включения разгрузки, до снижения.
    var deloadAccessoryWeights: [String: Double]? = nil
    /// Перенос сегодняшней тренировки на завтра / следующий тренировочный день.
    var deferredUntil: Date? = nil

    init(input: ProgramInput = .demo, name: String = "Профиль") {
        profileID = UUID(); self.name = name; createdAt = .now
        programKindRaw = TrainingProgramKind.texas.rawValue
        squat5RM = input.squat5RM; bench5RM = input.bench5RM; deadlift5RM = input.deadlift5RM
        levelRaw = input.level.rawValue; pull = input.pull; arms = input.arms; core = input.core; back = input.back; press = input.press
        completedDayKeys = []; cycleStartedAt = .now; peakingActive = false
    }

    init(upperLowerInput: UpperLowerInput, name: String = "Профиль") {
        profileID = UUID(); self.name = name; createdAt = .now
        programKindRaw = TrainingProgramKind.upperLower.rawValue
        squat5RM = upperLowerInput.squat1RM
        bench5RM = upperLowerInput.bench1RM
        deadlift5RM = upperLowerInput.deadlift1RM
        levelRaw = TrainingLevel.beginner.rawValue
        pull = nil; arms = nil; core = nil; back = nil; press = nil
        completedDayKeys = []; cycleStartedAt = .now; peakingActive = false
    }

    /// Фулбади считается от 5ПМ, как и техас: прогрессия там та же линейная.
    convenience init(fullBodyInput: ProgramInput, level: FullBodyLevel, name: String = "Профиль") {
        self.init(input: fullBodyInput, name: name)
        programKindRaw = TrainingProgramKind.fullBody.rawValue
        fullBodyLevelRaw = level.rawValue
    }

    /// Продвинутый техас считается от того же 5ПМ, что и классический.
    convenience init(proTexasInput: ProgramInput, name: String = "Профиль") {
        self.init(input: proTexasInput, name: name)
        programKindRaw = TrainingProgramKind.proTexas.rawValue
    }

    /// «Эвтаназия»: максимумы каждого движения лежат внутри её собственного входа.
    convenience init(euthanasia: EuthanasiaInput, name: String = "Профиль") {
        self.init(input: .demo, name: name)
        programKindRaw = TrainingProgramKind.euthanasia.rawValue
        euthanasiaInput = euthanasia
        squat5RM = euthanasia.squat.oneRepMax
        bench5RM = euthanasia.press.oneRepMax
        deadlift5RM = euthanasia.pull.oneRepMax
    }

    /// Своя программа: максимумы ей не нужны, веса заданы прямо в упражнениях.
    convenience init(customProgram program: CustomProgram, name: String = "Профиль") {
        self.init(input: .demo, name: program.name.isEmpty ? name : program.name)
        programKindRaw = TrainingProgramKind.custom.rawValue
        customProgram = program
    }

    var programKind: TrainingProgramKind {
        get { TrainingProgramKind(rawValue: programKindRaw) ?? .texas }
        set { programKindRaw = newValue.rawValue }
    }

    var level: TrainingLevel {
        get { TrainingLevel(rawValue: levelRaw) ?? .beginner }
        set { levelRaw = newValue.rawValue }
    }

    var fullBodyLevel: FullBodyLevel {
        get { FullBodyLevel(rawValue: fullBodyLevelRaw) ?? .aboutYear }
        set { fullBodyLevelRaw = newValue.rawValue }
    }

    var scheduleMode: ScheduleMode {
        get { ScheduleMode(rawValue: scheduleModeRaw) ?? .weekday }
        set { scheduleModeRaw = newValue.rawValue }
    }

    var input: ProgramInput {
        ProgramInput(squat5RM: squat5RM, bench5RM: bench5RM, deadlift5RM: deadlift5RM, level: level, pull: pull, arms: arms, core: core, back: back, press: press)
    }

    var upperLowerInput: UpperLowerInput {
        UpperLowerInput(squat1RM: squat5RM, bench1RM: bench5RM, deadlift1RM: deadlift5RM)
    }

    /// Идёт ли сейчас пиковый цикл. Только «Техас» — у «Верх / Низ» пикирования нет.
    var isPeaking: Bool { programKind == .texas && peakingActive }

    /// План программы с откатами и пользовательскими правками.
    ///
    /// Порядок обязателен: сначала задержка подменяет неделю расчёта, потом
    /// правки подставляют свои упражнения. Наоборот задержка стёрла бы то,
    /// что пользователь вписал руками.
    ///
    /// Расчёт всех недель дорогой, а план читают десятки раз за одну
    /// перерисовку: медали, история упражнений, расписание. Поэтому готовый
    /// план берём из кэша, пока не поменялось ничего из того, от чего он зависит.
    var workoutPlan: WorkoutPlan {
        PlanCache.plan(for: planInputs, kind: .full) {
            applyingPersonal(applySteps(to: applyDeload(to: applyEdits(to: applyAutoregulation(to: applyHolds(to: generatedPlan))))))
        }
    }

    /// Всё, от чего зависит план. Сравниваются сами значения, а не хэш:
    /// устаревший план из кэша невозможен.
    fileprivate var planInputs: PlanInputs {
        PlanInputs(
            kind: programKindRaw,
            peaking: isPeaking,
            input: input,
            peakingInput: peakingInput,
            fullBodyLevel: fullBodyLevelRaw,
            euthanasia: euthanasiaInput,
            cycleWeeks: cycleWeeks,
            custom: customProgram,
            ruleDays: customProgram?.liftRules?.isEmpty == false ? completedDayKeys : [],
            edits: planEdits,
            skipped: skipped,
            reports: liftReports,
            autoregulation: autoregulationEnabled,
            cycle: cycleNumber,
            cycleStart: cycleStartedAt,
            steps: weightSteps,
            defaultStep: defaultWeightStep,
            deloadWeek: deloadWeek
        )
    }

    /// Чистый расчёт без правок — нужен экрану настройки, чтобы показать,
    /// что именно программа предлагала до вмешательства.
    var generatedPlan: WorkoutPlan {
        PlanCache.plan(for: planInputs, kind: .generated) { calculatedPlan }
    }

    private var calculatedPlan: WorkoutPlan {
        switch programKind {
        case .texas:
            return isPeaking
                ? ProgramCalculator.generatePeaking(input: peakingInput)
                : ProgramCalculator.generate(input: input)
        case .upperLower:
            return UpperLowerCalculator.generate(input: upperLowerInput, weeks: cycleWeeks ?? 7)
        case .fullBody:
            return FullBodyCalculator.generate(input: input, level: fullBodyLevel, weeks: cycleWeeks ?? 12)
        case .proTexas:
            return ProTexasCalculator.generate(input: input)
        case .euthanasia:
            return euthanasiaInput.map(EuthanasiaCalculator.generate) ?? WorkoutPlan(weeks: [], isPeaking: false)
        case .custom:
            return customProgram?.plan ?? WorkoutPlan(weeks: [], isPeaking: false)
        }
    }

    func applyEdits(to plan: WorkoutPlan, using overrideEdits: [PlanEdit]? = nil) -> WorkoutPlan {
        let planEdits = overrideEdits ?? self.planEdits
        // Быстрый выход: у профиля без правок расчёт остаётся прежним.
        guard !planEdits.isEmpty else { return plan }
        let peaking = isPeaking
        let weeks = plan.weeks.map { week in
            WorkoutWeekPlan(id: week.id, number: week.number, days: week.days.map { day in
                let edits = planEdits.filter { $0.matches(week: week.number, day: day.number, isPeaking: peaking) }
                guard !edits.isEmpty else { return day }
                var list = day.exercises
                // Порядок важен: сначала убираем и заменяем упражнения программы,
                // и только потом дописываем свои — иначе замена могла бы попасть
                // на только что добавленное упражнение.
                for edit in edits where edit.kind == .hide {
                    list.removeAll { $0.id == edit.targetID }
                }
                for edit in edits where edit.kind == .replace {
                    guard let index = list.firstIndex(where: { $0.id == edit.targetID }) else { continue }
                    list[index] = edit.prescription
                }
                for edit in edits where edit.kind == .add {
                    list.append(edit.prescription)
                }
                // Своё добавленное меняют прямо в тренировке («тренажёр занят») —
                // такая замена находит цель только теперь. Уже применённые
                // свою цель здесь не найдут и ничего не тронут.
                for edit in edits where edit.kind == .replace {
                    guard let index = list.firstIndex(where: { $0.id == edit.targetID }) else { continue }
                    list[index] = edit.prescription
                }
                // Цель скрытия может появиться только после замены или добавления.
                for edit in edits where edit.kind == .hide { list.removeAll { $0.id == edit.targetID } }
                // Порядок применяем последним: к этому моменту состав дня уже
                // окончательный. Упражнения, которых нет в списке, идут в конец —
                // их могли добавить после перестановки.
                if let order = edits.last(where: { $0.kind == .order })?.order {
                    // Повтор в порядке (копия с другой платформы) не должен ронять приложение.
                    let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
                    // Сортировка в Swift не обещает устойчивости, поэтому вторым
                    // ключом идёт исходная позиция: упражнения вне списка сохранят ряд.
                    list = list.enumerated()
                        .sorted { left, right in
                            (rank[left.element.id] ?? Int.max, left.offset)
                                < (rank[right.element.id] ?? Int.max, right.offset)
                        }
                        .map(\.element)
                }
                for edit in edits where edit.kind == .superset {
                    let members = Set(edit.order ?? [])
                    guard list.filter({ members.contains($0.id) }).count >= 2 else { continue }
                    for index in list.indices where members.contains(list[index].id) {
                        list[index].supersetID = edit.id
                    }
                }
                return WorkoutDayPlan(id: day.id, number: day.number, title: day.title, exercises: list)
            })
        }
        return WorkoutPlan(weeks: weeks, isPeaking: plan.isPeaking)
    }

    // MARK: - Новый цикл

    /// Начинает программу заново с новыми максимумами.
    ///
    /// Отметки не стираются: они остаются под префиксом прошлого цикла и просто
    /// перестают быть видимыми. История и графики от этого сквозные — видно, как
    /// ты рос из цикла в цикл, а не только внутри одного.
    ///
    /// Максимумы приходят снаружи: основная программа считается от свежего
    /// пятиповторного теста, а не от пересчёта прошлого результата.
    func startNewCycle(squat: Double, bench: Double, deadlift: Double, now: Date = Date()) {
        var names = pastExerciseNames ?? [:]
        for exercise in workoutPlan.weeks.flatMap(\.days).flatMap(\.exercises) where exercise.id != exercise.name {
            names[exercise.id] = exercise.name
        }
        if !names.isEmpty { pastExerciseNames = names }
        for index in skipped.indices where skipped[index].cycleNumber == nil && belongsToCurrentCycle(skipped[index]) {
            skipped[index].cycleNumber = cycleNumber
        }
        cycleNumber += 1
        peakingActive = false
        deloadWeek = nil
        deloadAccessoryWeights = nil
        deferredUntil = nil
        peakSquat5RM = nil
        peakBench5RM = nil
        peakDeadlift5RM = nil
        squat5RM = squat
        bench5RM = bench
        deadlift5RM = deadlift
        // «Эвтаназия» считается от максимумов внутри своего входа — иначе новый цикл шёл бы со старыми.
        if var euthanasia = euthanasiaInput {
            euthanasia.squat.oneRepMax = squat
            euthanasia.press.oneRepMax = bench
            euthanasia.pull.oneRepMax = deadlift
            euthanasiaInput = euthanasia
        }
        // Волна жима считается от нуля: её номера не привязаны к пространству имён.
        deferredUntil = nil
        completedBenchSessions = []
        lastCompletionDate = nil
        cycleStartedAt = now
        scheduleAnchorWeek = 0
        scheduleAnchorDate = nil
    }

    /// Меняет параметры плана, сохраняя идентификатор и все журналы профиля.
    func switchProgram(to next: ProgramProfile, now: Date = Date()) {
        var names = pastExerciseNames ?? [:]
        for exercise in workoutPlan.weeks.flatMap(\.days).flatMap(\.exercises) where exercise.id != exercise.name {
            names[exercise.id] = exercise.name
        }
        pastExerciseNames = names
        startNewCycle(squat: next.squat5RM, bench: next.bench5RM, deadlift: next.deadlift5RM, now: now)
        programKind = next.programKind
        level = next.level
        fullBodyLevel = next.fullBodyLevel
        pull = next.pull
        arms = next.arms
        core = next.core
        back = next.back
        press = next.press
        cycleWeeks = next.cycleWeeks
        pausedRules = rulesToPause(for: next.customProgram)
        customProgram = next.customProgram
        euthanasiaInput = next.euthanasiaInput
        // Эти изменения привязаны к упражнениям и дням прежнего плана.
        planEdits = []
        liftReports = []
        if scheduleWeekdays.count != trainingDayCount { scheduleWeekdays = [] }
    }

    // MARK: - Серия без пропусков

    /// Недели подряд, закрытые полностью.
    ///
    /// Считаем по отметкам, а не по календарю: тренировка, пропущенная и позже
    /// наверстанная, серию не рвёт — важно, что неделя в итоге закрыта.
    /// Незаконченная последняя неделя серию тоже не обрывает, она просто ещё идёт.
    var weekStreak: (current: Int, best: Int) {
        let weeks = workoutPlan.weeks
        guard !weeks.isEmpty else { return (0, 0) }

        let closed = weeks.map { week in
            week.days.allSatisfy { isCompleted(week: week.number, day: $0.number) }
        }

        var best = 0
        var run = 0
        for done in closed {
            run = done ? run + 1 : 0
            best = max(best, run)
        }

        // Текущая серия — та, что упирается в последнюю закрытую неделю.
        var current = 0
        var index = closed.count - 1
        while index >= 0, !closed[index] { index -= 1 }
        while index >= 0, closed[index] {
            current += 1
            index -= 1
        }
        return (current, best)
    }

    // MARK: - Серия и цель недели по календарю

    struct CalendarStreak: Equatable {
        let weeks: Int
        let workouts: Int
    }

    /// Серия как у REBRN: неделя (пн–вс) засчитана, если в ней была хотя бы одна
    /// тренировка. Начатая неделя серию не обрывает — до воскресенья есть время,
    /// поэтому пустую текущую неделю пропускаем и считаем от прошлой.
    func allFrozenWeekKeys(now: Date = Date(), calendar base: Calendar = .current) -> Set<String> {
        let calendar = Self.gregorianCalendar(base)
        var frozen = Set(frozenWeeks ?? [])
        if let pStart = pauseStart {
            var cur = calendar.dateInterval(of: .weekOfYear, for: pStart)?.start
            let endWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            var steps = 0
            while let c = cur, let e = endWeek, c <= e, steps < 520 {
                frozen.insert(Self.weekKey(for: c, calendar: calendar))
                cur = calendar.date(byAdding: .weekOfYear, value: 1, to: c)
                steps += 1
            }
        }
        return frozen
    }

    func calendarStreak(now: Date = Date(), calendar base: Calendar = .current) -> CalendarStreak {
        let calendar = Self.gregorianCalendar(base)
        var perWeek: [Date: Int] = [:]
        let today = calendar.startOfDay(for: now)
        for record in completionLog where calendar.startOfDay(for: record.date) <= today {
            guard let start = calendar.dateInterval(of: .weekOfYear, for: record.date)?.start else { continue }
            perWeek[start, default: 0] += 1
        }
        let frozen = allFrozenWeekKeys(now: now, calendar: calendar)
        guard var cursor = calendar.dateInterval(of: .weekOfYear, for: now)?.start else {
            return CalendarStreak(weeks: 0, workouts: 0)
        }
        if perWeek[cursor] == nil, !frozen.contains(Self.weekKey(for: cursor, calendar: calendar)),
           let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) {
            cursor = previous
        }
        let earliest = perWeek.keys.min()
        var weeks = 0
        var workouts = 0
        var scanned = 0
        var frozenRun = 0
        while scanned < 1000, frozenRun < 260 {
            scanned += 1
            if let count = perWeek[cursor] {
                weeks += 1
                workouts += count
                frozenRun = 0
            } else if frozen.contains(Self.weekKey(for: cursor, calendar: calendar)) {
                if let earliest, cursor < earliest { break }
                frozenRun += 1
            } else {
                break
            }
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return CalendarStreak(weeks: weeks, workouts: workouts)
    }

    /// Цель недели: сколько разных дней тренировались с понедельника по сегодня
    /// и сколько дней запланировано в расписании.
    func weekGoal(now: Date = Date(), calendar base: Calendar = .current) -> (done: Int, target: Int) {
        let calendar = WorkoutScheduler.trainingCalendar(base)
        let target = max(weekdays.count, 1)
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return (0, target) }
        let today = calendar.startOfDay(for: now)
        let days = Set(completionLog.lazy.map { calendar.startOfDay(for: $0.date) }.filter {
            $0 >= week.start && $0 <= today
        })
        return (days.count, target)
    }

    // MARK: - Авторегуляция

    /// Умеет ли программа подстраиваться. Механизм завязан на тяжёлый день,
    /// поэтому работает там, где он есть: у обоих техасов.
    var supportsAutoregulation: Bool {
        programKind == .texas || programKind == .proTexas
    }

    private var autoregulationActive: Bool { autoregulationEnabled && supportsAutoregulation }

    /// Ключ оценки: то же пространство имён, что у отметок, плюс номер недели.
    func reportKey(week: Int) -> String { keyPrefix + "\(week)" }

    func report(lift: MainLift, week: Int) -> LiftReport? {
        let key = reportKey(week: week)
        return liftReports.first { $0.key == key && $0.lift == lift }
    }

    /// Оценки недели по всем движениям.
    func reports(week: Int) -> [LiftReport] {
        let key = reportKey(week: week)
        return liftReports.filter { $0.key == key }
    }

    func setReport(lift: MainLift, week: Int, outcome: LiftOutcome, now: Date = Date()) {
        let key = reportKey(week: week)
        liftReports.removeAll { $0.key == key && $0.lift == lift }
        liftReports.append(LiftReport(key: key, lift: lift, outcome: outcome, date: now))
    }

    func clearReport(lift: MainLift, week: Int) {
        let key = reportKey(week: week)
        liftReports.removeAll { $0.key == key && $0.lift == lift }
    }

    /// Две неудачи подряд по движению — линейный рост кончился, пора сбрасывать цикл.
    func isStalled(_ lift: MainLift, upTo week: Int) -> Bool {
        let recent = (1..<max(week, 1)).compactMap { report(lift: lift, week: $0) }
        guard recent.count >= 2 else { return false }
        return recent.suffix(2).allSatisfy(\.outcome.isFailure)
    }

    var stalledLifts: [MainLift] {
        guard autoregulationActive else { return [] }
        let weeks = generatedPlan.weeks.count + 1
        return MainLift.allCases.filter { isStalled($0, upTo: weeks) }
    }

    /// Вес тяжёлого дня, каким его запланировал расчёт.
    private func plannedIntensity(_ lift: MainLift, week: WorkoutWeekPlan) -> Double? {
        guard let day = week.days.last else { return nil }
        guard let exercise = day.exercises.first(where: { $0.name == lift.rawValue }),
              case .kilograms(let value) = exercise.load else { return nil }
        return value
    }

    /// Вес тяжёлого дня с учётом того, как прошли прошлые недели.
    ///
    /// Недели без оценки идут с обычной прибавкой — поэтому включённый
    /// переключатель сам по себе план не меняет, пока не начнёшь отвечать.
    func autoregulatedIntensity(_ lift: MainLift, week: Int, in plan: WorkoutPlan) -> Double? {
        guard (1...max(plan.weeks.count, 1)).contains(where: { report(lift: lift, week: $0) != nil }),
              let first = plan.weeks.first, var value = plannedIntensity(lift, week: first) else { return nil }
        for earlier in 1..<max(week, 1) {
            if let outcome = report(lift: lift, week: earlier)?.outcome {
                value = outcome.next(after: value, isUpper: lift.isUpper)
            } else if let prevPlan = plan.weeks.first(where: { $0.number == earlier }).flatMap({ plannedIntensity(lift, week: $0) }),
                      let nextPlan = plan.weeks.first(where: { $0.number == earlier + 1 }).flatMap({ plannedIntensity(lift, week: $0) }) {
                value = max(0, value + (nextPlan - prevPlan))
            } else {
                value += 2.5
            }
        }
        return ProgramCalculator.roundToPlate(value)
    }

    /// Масштабирует веса недели так, чтобы тяжёлый день попал в нужное число.
    ///
    /// Остальные дни считаются процентами от тяжёлого, поэтому достаточно
    /// умножить их на то же отношение — арифметика остаётся в калькуляторе.
    private func applyAutoregulation(to plan: WorkoutPlan) -> WorkoutPlan {
        guard autoregulationActive, !liftReports.isEmpty else { return plan }
        return WorkoutPlan(weeks: plan.weeks.map { week in
            var factors: [String: Double] = [:]
            for lift in MainLift.allCases {
                guard let planned = plannedIntensity(lift, week: week), planned > 0,
                      let target = autoregulatedIntensity(lift, week: week.number, in: plan),
                      target != planned else { continue }
                factors[lift.rawValue] = target / planned
            }
            guard !factors.isEmpty else { return week }
            return WorkoutWeekPlan(id: week.id, number: week.number, days: week.days.map { day in
                WorkoutDayPlan(id: day.id, number: day.number, title: day.title, exercises: day.exercises.map { exercise in
                    guard let factor = factors[exercise.name],
                          case .kilograms(let value) = exercise.load else { return exercise }
                    return ExercisePrescription(
                        id: exercise.id,
                        name: exercise.name,
                        sets: exercise.sets,
                        reps: exercise.reps,
                        load: .kilograms(ProgramCalculator.roundToPlate(value * factor)),
                        isOptional: exercise.isOptional,
                        benchSession: exercise.benchSession,
                        supersetID: exercise.supersetID
                    )
                })
            })
        }, isPeaking: plan.isPeaking)
    }

    // MARK: - Заметки

    func noteSlot(for key: String) -> (week: Int, day: Int)? {
        if key.hasPrefix("free-"), let day = Int(key.dropFirst(5)), key == Self.freeKey(day) {
            return (Self.freeWeek, day)
        }
        guard isOwnKey(key) else { return nil }
        let parts = key.dropFirst(keyPrefix.count).split(separator: "-")
        guard parts.count == 2, let week = Int(parts[0]), let day = Int(parts[1]),
              key == dayKey(week: week, day: day) else { return nil }
        return (week, day)
    }

    func previousDaySlot(for key: String) -> (week: Int, day: Int)? {
        guard !key.hasPrefix("free-"), !isOwnKey(key) else { return nil }
        let parts = key.split(separator: "-")
        guard parts.count >= 2, let week = Int(parts[parts.count - 2]), let day = Int(parts[parts.count - 1]),
              week > 0, day > 0 else { return nil }
        return (week, day)
    }

    func note(week: Int, day: Int) -> String {
        workoutNotes[dayKey(week: week, day: day)] ?? ""
    }

    func setNote(_ text: String, week: Int, day: Int) {
        let key = dayKey(week: week, day: day)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        workoutNotes[key] = trimmed.isEmpty ? nil : trimmed
    }

    /// Неделя, на которой человек сейчас: первая незакрытая неделя начиная с самой
    /// поздней недели, где уже есть выполненные тренировки.
    ///
    /// Если человек болел и пропустил дни в прошлой неделе без явной отметки пропуска,
    /// но уже тренируется на более поздней неделе (или полностью её закрыл) —
    /// старые дыры больше не держат текущую неделю.
    var currentWeek: Int {
        let weeks = workoutPlan.weeks
        guard !weeks.isEmpty else { return 1 }
        let highestCompleted = weeks
            .filter { week in week.days.contains { isCompleted(week: week.number, day: $0.number) } }
            .map(\.number)
            .max()
        let startWeek = highestCompleted ?? weeks.first?.number ?? 1
        if let open = weeks.first(where: { week in
            week.number >= startWeek && week.days.contains { day in
                !isCompleted(week: week.number, day: day.number) && !isSkipped(week: week.number, day: day.number)
            }
        }) {
            return open.number
        }
        return weeks.last?.number ?? 1
    }

    /// Первая неделя, начиная с которой расписание подбирает невыполненные тренировки.
    ///
    /// Пропущенные без отметки дни в прошлых неделях (например, во время болезни) не
    /// перебивают текущую неделю. Если в самой текущей неделе уже выполнен финальный
    /// день (после него нет открытых дней) и это было в прошлой календарной неделе,
    /// расписание автоматически переходит к следующей неделе.
    func schedulingFloorWeek(now: Date = Date(), calendar base: Calendar = .current) -> Int {
        let weeks = workoutPlan.weeks
        guard !weeks.isEmpty else { return 1 }
        let baseWeek = currentWeek
        guard let weekPlan = weeks.first(where: { $0.number == baseWeek }) else { return baseWeek }

        let hasOpenInBase = weekPlan.days.contains {
            !isCompleted(week: baseWeek, day: $0.number) && !isSkipped(week: baseWeek, day: $0.number)
        }
        guard hasOpenInBase else { return baseWeek + 1 }

        guard let maxCompletedDay = weekPlan.days
            .filter({ isCompleted(week: baseWeek, day: $0.number) })
            .map(\.number)
            .max() else { return baseWeek }

        let hasOpenAfterLastDone = weekPlan.days.contains {
            $0.number > maxCompletedDay && !isCompleted(week: baseWeek, day: $0.number) && !isSkipped(week: baseWeek, day: $0.number)
        }
        guard !hasOpenAfterLastDone else { return baseWeek }

        let cal = WorkoutScheduler.trainingCalendar(base)
        guard let currentWeekStart = cal.dateInterval(of: .weekOfYear, for: cal.startOfDay(for: now))?.start else {
            return baseWeek
        }
        let lastDoneDate = completionLog
            .filter { isOwnKey($0.key) && $0.week == baseWeek }
            .map(\.date)
            .max()
        guard let lastDoneDate,
              let lastDoneWeekStart = cal.dateInterval(of: .weekOfYear, for: cal.startOfDay(for: lastDoneDate))?.start,
              lastDoneWeekStart < currentWeekStart else {
            return baseWeek
        }
        return weeks.first(where: { week in
            week.number > baseWeek && week.days.contains { day in
                !isCompleted(week: week.number, day: day.number) && !isSkipped(week: week.number, day: day.number)
            }
        })?.number ?? (baseWeek + 1)
    }

    // MARK: - Пропущенные тренировки

    private func isCurrentSkip(_ skip: SkippedWorkout) -> Bool {
        skip.isPeaking == isPeaking && belongsToCurrentCycle(skip)
    }

    private func belongsToCurrentCycle(_ skip: SkippedWorkout) -> Bool {
        if let cycle = skip.cycleNumber { return cycle == cycleNumber }
        return cycleNumber == 1 || Calendar.current.compare(skip.date, to: cycleStartedAt, toGranularity: .day) != .orderedAscending
    }

    func isSkipped(week: Int, day: Int) -> Bool {
        skipped.contains { $0.week == week && $0.day == day && isCurrentSkip($0) }
    }

    /// Сколько недель прогрессия стоит на месте к началу указанной недели.
    ///
    /// Считаем пропуски строго раньше этой недели: неделя, которую пропустили,
    /// должна остаться со своими весами, а замереть должна следующая.
    func holdCount(before week: Int) -> Int {
        Set(skipped.filter { isCurrentSkip($0) && $0.holdsProgression && $0.week < week }
            .map(\.week)).count
    }

    /// Какая неделя расчёта достаётся календарной неделе.
    func effectiveWeek(for week: Int) -> Int {
        max(week - holdCount(before: week), 1)
    }

    /// Задержка прогрессии: неделя берёт веса более ранней.
    ///
    /// Веса не пересчитываем формулой — подставляем упражнения нужной недели
    /// целиком. Так арифметика остаётся в одном месте, в самом калькуляторе.
    private func applyHolds(to plan: WorkoutPlan) -> WorkoutPlan {
        guard skipped.contains(where: { isCurrentSkip($0) && $0.holdsProgression }) else { return plan }
        let byNumber = Dictionary(plan.weeks.map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
        return WorkoutPlan(weeks: plan.weeks.map { week in
            let source = effectiveWeek(for: week.number)
            guard source != week.number, let donor = byNumber[source] else { return week }
            let donorByNumber = Dictionary(donor.days.map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
            // Номер и идентификаторы дней остаются своими: по ним считаются отметки.
            return WorkoutWeekPlan(id: week.id, number: week.number, days: week.days.map { own in
                guard let borrowed = donorByNumber[own.number] else { return own }
                return WorkoutDayPlan(id: own.id, number: own.number, title: own.title, exercises: borrowed.exercises)
            })
        }, isPeaking: plan.isPeaking)
    }

    /// Резервируем реальную дату занятия до пересчёта очереди. Нажатие заранее
    /// не должно закрыть сегодняшний слот или сдвинуть на выходной следующую тренировку.
    func markSkipped(week: Int, day: Int, holdsProgression: Bool, reason: SkipReason? = nil, now: Date = Date()) {
        guard !isCompleted(week: week, day: day), !isSkipped(week: week, day: day),
              let target = WorkoutScheduler.build(profile: self, plan: workoutPlan, now: now)
                .allPending.first(where: { $0.week == week && $0.day.number == day }) else { return }
        skipped.append(SkippedWorkout(
            week: week, day: day, isPeaking: isPeaking, date: target.date,
            holdsProgression: holdsProgression, cycleNumber: cycleNumber, reason: reason
        ))
    }

    var isPaused: Bool { pauseStart != nil }
    var pauseReason: SkipReason? { SkipReason.fromAny(pauseReasonRaw) }
    var isDeloadActive: Bool { deloadWeek == currentWeek }

    static func gregorianCalendar(_ base: Calendar = .current) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = base.timeZone
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        return cal
    }

    static func weekKey(for date: Date, calendar base: Calendar = .current) -> String {
        let cal = gregorianCalendar(base)
        let start = cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        let c = cal.dateComponents([.year, .month, .day], from: start)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    func isDeferredToday(_ now: Date = Date(), calendar base: Calendar = .current) -> Bool {
        guard let deferredUntil else { return false }
        let cal = WorkoutScheduler.trainingCalendar(base)
        return cal.startOfDay(for: deferredUntil) > cal.startOfDay(for: now)
    }

    func deferTodayWorkout(now: Date = Date(), calendar base: Calendar = .current) {
        let cal = WorkoutScheduler.trainingCalendar(base)
        deferredUntil = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))
        if scheduleMode == .weekday {
            scheduleMode = .queue
        }
        ReminderScheduler.reschedule(for: self)
    }

    func skippedOn(_ date: Date, calendar base: Calendar = .current) -> Bool {
        let cal = WorkoutScheduler.trainingCalendar(base)
        return activeSkips.contains { cal.isDate($0.date, inSameDayAs: date) }
    }

    func skippedDayOn(_ dayNumber: Int, date: Date, calendar base: Calendar = .current) -> Bool {
        let cal = WorkoutScheduler.trainingCalendar(base)
        return activeSkips.contains { $0.day == dayNumber && cal.isDate($0.date, inSameDayAs: date) }
    }

    func startPause(reason: SkipReason, now: Date = Date(), calendar base: Calendar = .current) {
        let cal = Self.gregorianCalendar(base)
        pauseStart = now
        pauseReasonRaw = reason.rawValue
        var set = Set(frozenWeeks ?? [])
        set.insert(Self.weekKey(for: now, calendar: cal))
        frozenWeeks = Array(set).sorted()
        ReminderScheduler.reschedule(for: self)
    }

    func endPause(withDeload: Bool, now: Date = Date(), calendar base: Calendar = .current) {
        let cal = Self.gregorianCalendar(base)
        var set = Set(frozenWeeks ?? [])
        if let start = pauseStart {
            var cursor = cal.dateInterval(of: .weekOfYear, for: start)?.start
            let end = cal.dateInterval(of: .weekOfYear, for: now)?.start
            var guardSteps = 0
            while let c = cursor, let e = end, c <= e, guardSteps < 520 {
                set.insert(Self.weekKey(for: c, calendar: cal))
                cursor = cal.date(byAdding: .weekOfYear, value: 1, to: c)
                guardSteps += 1
            }
        }
        frozenWeeks = set.isEmpty ? nil : Array(set).sorted()
        pauseStart = nil
        pauseReasonRaw = nil
        deferredUntil = nil
        if withDeload {
            toggleDeloadWeek(true)
        }
        ReminderScheduler.reschedule(for: self)
    }

    func toggleDeloadWeek(_ enabled: Bool, week: Int? = nil) {
        let target = week ?? currentWeek
        if enabled, deloadWeek != target || deloadAccessoryWeights == nil {
            let names = Set(workoutPlan.weeks.first { $0.number == target }?.days.flatMap { $0.exercises.filter(\.needsOwnWeight).map(\.name) } ?? [])
            var weights: [String: Double] = [:]
            for name in names {
                if let weight = history(forExerciseNamed: name).last(where: { $0.week != Self.freeWeek && $0.week <= target })?.entries.map(\.weight).max(), weight > 0 {
                    weights[Self.weightStepKey(name)] = weight
                }
            }
            deloadAccessoryWeights = weights
        }
        deloadWeek = enabled ? target : nil
        if !enabled { deloadAccessoryWeights = nil }
    }

    func deloadWeight(_ weight: Double, for name: String, week: Int) -> Double {
        guard deloadWeek == week, weight > 0 else { return weight }
        let step = weightStep(for: name)
        return min(weight, max(step, Self.roundWeight(weight * 0.8, step: step)))
    }

    /// Разгрузочные подходы не становятся новой базой: иначе каждое следующее
    /// занятие этой недели снова отнимало бы 20% от уже сниженного веса.
    func accessoryStartingWeight(for name: String, week: Int, day: Int, fallback: Double) -> Double {
        guard deloadWeek != nil else { return fallback }
        if deloadWeek == week, let baseline = deloadAccessoryWeights?[Self.weightStepKey(name)] {
            return deloadWeight(baseline, for: name, week: week)
        }
        let previous = history(forExerciseNamed: name).filter { point in
            if week == Self.freeWeek { return !(point.week == week && point.day == day) }
            return point.week != Self.freeWeek && (point.week, point.day) < (week, day)
        }
        let regular = previous.filter { $0.week != deloadWeek }
        let last = regular.last ?? previous.last
        let weight = last?.entries.map(\.weight).max() ?? fallback
        // Если движение впервые записали уже на разгрузке, повторяем выбранный
        // человеком вес, а не снижаем его заново.
        if last?.week == deloadWeek { return deloadAccessoryWeights?[Self.weightStepKey(name)] ?? weight }
        return deloadWeight(weight, for: name, week: week)
    }

    private func applyDeload(to plan: WorkoutPlan) -> WorkoutPlan {
        guard let dw = deloadWeek else { return plan }
        return WorkoutPlan(weeks: plan.weeks.map { week in
            guard week.number == dw else { return week }
            return WorkoutWeekPlan(id: week.id, number: week.number, days: week.days.map { day in
                WorkoutDayPlan(id: day.id, number: day.number, title: day.title, exercises: day.exercises.map { ex in
                    guard case .kilograms(let value) = ex.load, value > 0 else { return ex }
                    let light = deloadWeight(value, for: ex.name, week: week.number)
                    return ExercisePrescription(
                        id: ex.id, name: ex.name, sets: ex.sets, reps: ex.reps,
                        load: .kilograms(light), isOptional: ex.isOptional,
                        benchSession: ex.benchSession, supersetID: ex.supersetID
                    )
                })
            })
        }, isPeaking: plan.isPeaking)
    }

    func removeSkip(_ item: SkippedWorkout) {
        skipped.removeAll { $0.id == item.id }
    }

    /// Пропуски текущего пространства имён — их показывают настройки.
    var activeSkips: [SkippedWorkout] {
        skipped.filter { isCurrentSkip($0) }.sorted { ($0.week, $0.day) < ($1.week, $1.day) }
    }

    // MARK: - Фактически выполненные подходы

    private func logKey(week: Int, day: Int, exercise: ExercisePrescription, index: Int) -> String {
        setKey(week: week, day: day, exercise: exercise) + "|\(index)"
    }

    func setEntry(week: Int, day: Int, exercise: ExercisePrescription, index: Int) -> SetEntry? {
        setLog[logKey(week: week, day: day, exercise: exercise, index: index)]
    }

    /// Записывает факт подхода и заодно закрывает точку: отмечать дважды незачем.
    func recordSet(week: Int, day: Int, exercise: ExercisePrescription, index: Int, reps: Int, weight: Double,
                   now: Date = Date(), completedCount: Int? = nil) {
        guard weight.isFinite, weight >= 0, reps >= 0, index >= 0, index < Int.max else { return }
        setLog[logKey(week: week, day: day, exercise: exercise, index: index)] = SetEntry(reps: reps, weight: weight)
        let key = setKey(week: week, day: day, exercise: exercise)
        let count = completedCount ?? max(setProgress[key] ?? 0, index + 1)
        if setProgress[key] != count { setProgress[key] = count }
        refreshCompletion(week: week, day: day)
    }

    func clearSetEntry(week: Int, day: Int, exercise: ExercisePrescription, index: Int, now: Date = Date()) {
        setLog[logKey(week: week, day: day, exercise: exercise, index: index)] = nil
        refreshCompletion(week: week, day: day)
    }

    func groupedEntries() -> [String: [(index: Int, entry: SetEntry)]] {
        var groups: [String: [(index: Int, entry: SetEntry)]] = [:]
        for (key, entry) in setLog {
            guard let split = key.lastIndex(of: "|") else { continue }
            let suffix = key[key.index(after: split)...]
            guard let index = Int(suffix), index >= 0, String(index) == suffix else { continue }
            groups[String(key[..<split]), default: []].append((index, entry))
        }
        return groups.mapValues { $0.sorted { $0.index < $1.index } }
    }

    func entries(week: Int, day: Int, exercise: ExercisePrescription) -> [(index: Int, entry: SetEntry)] {
        groupedEntries()[setKey(week: week, day: day, exercise: exercise)] ?? []
    }

    /// Наибольший записанный вес движения за день — им факт попадает в график.
    func actualWeight(week: Int, day: Int, exerciseNames: [String]) -> Double? {
        let exercises = workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises ?? []
        let matched = exercises.filter { exerciseNames.contains($0.name) }
        let weights = matched.flatMap { entries(week: week, day: day, exercise: $0).map(\.entry.weight) }
        return weights.max()
    }

    /// Тоннаж дня по записанным подходам: ключ дня из истории отметок.
    func tonnage(forDayKey key: String) -> Double {
        let prefix = key + "|"
        return setLog.reduce(0) { sum, item in
            item.key.hasPrefix(prefix) ? sum + item.value.tonnage : sum
        }
    }

    /// Тоннаж всех дней за один проход по записям — для списков тренировок:
    /// `tonnage(forDayKey:)` на каждую строку заново перебирал бы все подходы.
    /// Подходы складываются в том же порядке, поэтому числа те же до бита.
    func tonnageByDay() -> [String: Double] {
        var result: [String: Double] = [:]
        for (key, entry) in setLog {
            guard let bar = key.firstIndex(of: "|") else { continue }
            result[String(key[..<bar]), default: 0] += entry.tonnage
        }
        return result
    }

    // MARK: - История упражнения

    /// Названия упражнений, по которым есть хоть один записанный подход.
    ///
    /// Берём из плана, а не из ключей: в ключе лежит идентификатор, а показать
    /// нужно человеческое имя, и порядок должен совпадать с порядком в программе.
    var loggedExerciseNames: [String] {
        let current = historyByName().names
        return current + pastHistory().keys.filter { !current.contains($0) }.sorted()
    }

    /// Порядок сохраняется: сначала прошлые циклы, затем текущий.
    func allCyclesHistoryByName() -> (names: [String], points: [String: [ExerciseHistoryPoint]]) {
        let past = pastHistory()
        let current = historyByName()
        var names = current.names
        var points = current.points
        for key in past.keys.sorted() {
            if !names.contains(key) { names.append(key) }
            points[key] = (past[key] ?? []) + (points[key] ?? [])
        }
        return (names, points)
    }

    func fullHistory(forExerciseNamed name: String) -> [ExerciseHistoryPoint] {
        (pastHistory()[name] ?? []) + history(forExerciseNamed: name)
    }

    private func pastHistory() -> [String: [ExerciseHistoryPoint]] {
        let dates = Dictionary(completionLog.map { ($0.key, $0.date) }, uniquingKeysWith: { first, _ in first })
        var groups: [String: [ExerciseHistoryPoint]] = [:]
        for (key, entries) in groupedEntries() {
            guard let separator = key.firstIndex(of: "|") else { continue }
            let dayKey = String(key[..<separator])
            guard let slot = previousDaySlot(for: dayKey) else { continue }
            let exerciseID = String(key[key.index(after: separator)...])
            let name = pastExerciseNames?[exerciseID] ?? exerciseID
            groups[name, default: []].append(ExerciseHistoryPoint(
                week: slot.week, day: slot.day, planned: nil, entries: entries.map(\.entry), archiveKey: key
            ))
        }
        return groups.mapValues { points in
            points.sorted { first, second in
                let a = first.archiveKey ?? "", b = second.archiveKey ?? ""
                let firstDate = SetKeyParts.dayKey(from: a).flatMap { dates[$0] } ?? .distantPast
                let secondDate = SetKeyParts.dayKey(from: b).flatMap { dates[$0] } ?? .distantPast
                return (firstDate, a) < (secondDate, b)
            }
        }
    }

    /// Весь путь одного движения по текущему циклу и свободным тренировкам.
    ///
    /// Ключ отметки завязан на идентификатор упражнения, а он совпадает с именем,
    /// поэтому замена упражнения в одном дне не смешивает историю разных движений.
    func history(forExerciseNamed name: String) -> [ExerciseHistoryPoint] {
        historyByName(only: name).points[name] ?? []
    }

    /// История всех движений за один проход по плану: имена — в порядке первого
    /// появления, точки — по времени. Медали и сводка недели читают историю
    /// каждого движения, а по отдельности это десятки проходов по всем неделям.
    ///
    /// Дни программы идут по порядку плана, свободные тренировки встают между
    /// ними по дате: у дня программы дата — когда его закрыли, а не закрытый
    /// день стоит сразу за предыдущим.
    func historyByName(only name: String? = nil) -> (names: [String], points: [String: [ExerciseHistoryPoint]]) {
        let groups = groupedEntries()
        var collected: [(name: String, point: ExerciseHistoryPoint, date: Date)] = []
        let dates = Dictionary(completionLog.map { ($0.key, $0.date) }, uniquingKeysWith: { first, _ in first })
        var carried = Date.distantPast
        for week in workoutPlan.weeks {
            for day in week.days {
                if let date = dates[dayKey(week: week.number, day: day.number)] { carried = max(carried, date) }
                for exercise in day.exercises where name == nil || exercise.name == name {
                    let logged = (groups[setKey(week: week.number, day: day.number, exercise: exercise)] ?? []).map(\.entry)
                    guard !logged.isEmpty else { continue }
                    var planned: Double?
                    if case .kilograms(let value) = exercise.load { planned = value }
                    collected.append((exercise.name, ExerciseHistoryPoint(week: week.number, day: day.number, planned: planned, entries: logged), carried))
                }
            }
        }
        if !freeWorkouts.isEmpty {
            for free in freeWorkouts.sorted(by: { $0.date < $1.date }) {
                let date = dates[Self.freeKey(free.number)] ?? free.date
                for exercise in free.exercises.map(\.prescription) where name == nil || exercise.name == name {
                    let logged = (groups[setKey(week: Self.freeWeek, day: free.number, exercise: exercise)] ?? []).map(\.entry)
                    guard !logged.isEmpty else { continue }
                    collected.append((exercise.name, ExerciseHistoryPoint(week: Self.freeWeek, day: free.number, planned: nil, entries: logged), date))
                }
            }
            // Сортировка устойчивая: при равной дате порядок плана сохраняется.
            collected = collected.enumerated()
                .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
                .map(\.element)
        }
        var names: [String] = []
        var points: [String: [ExerciseHistoryPoint]] = [:]
        for item in collected {
            if points[item.name] == nil { names.append(item.name) }
            points[item.name, default: []].append(item.point)
        }
        return (names, points)
    }

    // MARK: - Вес тела

    var bodyWeightSeries: [BodyWeightEntry] {
        bodyWeightLog.sorted { $0.date < $1.date }
    }

    var latestBodyWeight: Double? { bodyWeightSeries.last?.weight }

    /// Записывает замер. День — единица измерения: второй замер за сутки заменяет первый.
    func recordBodyWeight(_ value: Double, on date: Date = Date(), calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: date)
        bodyWeightLog.removeAll { calendar.isDate($0.date, inSameDayAs: day) }
        guard value > 0 else { return }
        bodyWeightLog.append(BodyWeightEntry(date: day, weight: value))
    }

    func removeBodyWeight(_ entry: BodyWeightEntry) {
        bodyWeightLog.removeAll { $0.date == entry.date }
    }

    /// Отношение максимума к своему весу: на сушке штанга стоит,
    /// а это число растёт — и видно, что работа не впустую.
    func relativeStrength(_ maximum: Double) -> Double? {
        guard let weight = latestBodyWeight, weight > 0 else { return nil }
        return maximum / weight
    }

    // MARK: - Заметки к упражнениям и обхваты тела

    static func exerciseNoteKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "ё", with: "е")
    }

    func exerciseNote(for name: String) -> String {
        (exerciseNotes ?? [:])[Self.exerciseNoteKey(name)] ?? ""
    }

    func setExerciseNote(_ text: String, for name: String) {
        let key = Self.exerciseNoteKey(name)
        guard !key.isEmpty else { return }
        let cleaned = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        var notes = exerciseNotes ?? [:]
        if cleaned.isEmpty {
            notes.removeValue(forKey: key)
        } else {
            notes[key] = cleaned
        }
        exerciseNotes = notes.isEmpty ? nil : notes
    }

    var bodyMeasurementSeries: [BodyMeasurementEntry] {
        (bodyMeasurements ?? []).sorted { $0.date < $1.date }
    }

    var latestBodyMeasurement: BodyMeasurementEntry? {
        bodyMeasurementSeries.last
    }

    func recordBodyMeasurement(waist: Double?, chest: Double?, biceps: Double?, thigh: Double?, shoulders: Double? = nil, on date: Date = Date(), calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: date)
        var items = bodyMeasurements ?? []
        items.removeAll { calendar.isDate($0.date, inSameDayAs: day) }
        if [waist, chest, biceps, thigh, shoulders].contains(where: { ($0 ?? 0) > 0 }) {
            items.append(BodyMeasurementEntry(
                date: day,
                waist: waist.flatMap { $0 > 0 ? $0 : nil },
                chest: chest.flatMap { $0 > 0 ? $0 : nil },
                biceps: biceps.flatMap { $0 > 0 ? $0 : nil },
                thigh: thigh.flatMap { $0 > 0 ? $0 : nil },
                shoulders: shoulders.flatMap { $0 > 0 ? $0 : nil }
            ))
        }
        bodyMeasurements = items.isEmpty ? nil : items
    }

    func removeBodyMeasurement(_ entry: BodyMeasurementEntry) {
        var items = bodyMeasurements ?? []
        items.removeAll { $0.date == entry.date }
        bodyMeasurements = items.isEmpty ? nil : items
    }

    /// Тоннаж последней завершённой тренировки с записями — для сравнения в итогах.
    var lastWorkoutTonnage: Double? {
        let byDay = tonnageByDay()
        let ordered = completionLog.sorted { $0.date > $1.date }
        for item in ordered {
            if let total = byDay[item.key], total > 0 { return total }
        }
        return nil
    }

    // MARK: - Закрыть день как по плану

    /// Записывает все подходы дня плановыми весами.
    ///
    /// Для упражнений без конкретного веса (РПЕ, диапазон повторов, тест)
    /// просто закрываем точки: придумывать за человека числа неправильно.
    /// Упражнения дня ровно в том виде, в каком они были на экране:
    /// с правками, задержками и жимом из волны.
    func plannedExercises(week: Int, day: Int) -> [ExercisePrescription] {
        guard let plan = workoutPlan.weeks.first(where: { $0.number == week })?
            .days.first(where: { $0.number == day }) else { return [] }
        return exercises(day: plan, benchSession: benchSession(week: week, day: day), week: week)
    }

    func benchSets(for exercise: ExercisePrescription, week: Int) -> [BenchSetPlan] {
        if let stage = exercise.personal, stage.mixed { return stage.sets }
        guard let session = exercise.benchSession,
              let wave = benchWave.first(where: { $0.id == session }) else { return [] }
        return deloadWeek == week ? wave.deloaded(step: weightStep(for: wave.exerciseName)).sets : wave.sets
    }

    func completeAsPlanned(week: Int, day: Int, now: Date = Date(), scheduledBench: Int? = nil) {
        guard let plan = dayPlan(week: week, day: day) else { return }
        let session = scheduledBench ?? completionLog.first { $0.key == dayKey(week: week, day: day) }?.benchSession
            ?? benchSession(week: week, day: day)
        let rows = exercises(day: plan, benchSession: session, week: week)
        for exercise in currentPersonal(rows, week: week, day: day) {
            guard exercise.sets > 0 else { continue }
            let wave = benchSets(for: exercise, week: week)
            let load = wave.isEmpty ? plannedLoad(for: exercise, week: week, day: day) : nil
            let existing = entries(week: week, day: day, exercise: exercise)
            let logged = Set(existing.map(\.index))
            let count = max(completedSets(week: week, day: day, exercise: exercise),
                            exercise.sets + logged.filter { $0 >= exercise.sets }.count)
            for index in 0..<exercise.sets where !logged.contains(index) {
                let set = wave.indices.contains(index) ? wave[index] : nil
                let reps = set == nil ? exercise.plannedReps : set.flatMap { Int($0.reps.trimmingCharacters(in: .whitespacesAndNewlines)) }
                if let weight = set?.weight ?? load, let reps, reps > 0 {
                    recordSet(week: week, day: day, exercise: exercise, index: index,
                              reps: reps, weight: weight, now: now, completedCount: count)
                }
            }
            updateCompletedSets(week: week, day: day, exercise: exercise, count: count)
        }
        if !isCompleted(week: week, day: day) {
            toggleCompleted(week: week, day: day, now: now, scheduledBench: session, preserveSetProgress: true)
        }
    }

    // MARK: - Шаг прибавки

    /// Варианты шага: от тренажёров с шагом 1 кг до плиток по 10 кг.
    static let weightStepOptions: [Double] = [1, 1.25, 2.5, 5, 10]

    /// Ключ упражнения для шага: одно и то же движение во всех днях и неделях.
    static func weightStepKey(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "ё", with: "е")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Подпись варианта: что это значит в зале.
    static func weightStepTitle(_ step: Double) -> String {
        switch step {
        case 1: return "1 кг — тренажёр"
        case 1.25: return "1,25 кг"
        case 2.5: return "2,5 кг — есть блины 1,25"
        case 5: return "5 кг — мельче 2,5 нет"
        case 10: return "10 кг — плитки по 10"
        default: return WeightFormat.kilogramsPrecise(step)
        }
    }

    static func weightStepHint(_ step: Double) -> String {
        switch step {
        case 5: return "Самые мелкие блины — 2,5 кг: вес растёт на 5 кг, а веса программы округляются до того, что можно повесить."
        case 2.5: return "Есть блины по 1,25 кг: вес растёт на 2,5 кг — обычная прибавка."
        default: return "Вес растёт на \(WeightFormat.kilogramsPrecise(step)), веса программы округляются под этот шаг."
        }
    }

    func weightStep(for name: String) -> Double {
        weightSteps[Self.weightStepKey(name)] ?? defaultWeightStep
    }

    /// Свой ли шаг у упражнения — меню показывает «как в зале» или выбранный.
    func hasOwnWeightStep(for name: String) -> Bool {
        weightSteps[Self.weightStepKey(name)] != nil
    }

    func setWeightStep(_ step: Double, for name: String) {
        let key = Self.weightStepKey(name)
        // Шаг, совпадающий с общим, не храним: поменяешь общий — упражнение пойдёт за ним.
        if step == defaultWeightStep || step <= 0 {
            weightSteps.removeValue(forKey: key)
        } else {
            weightSteps[key] = step
        }
    }

    /// Округляет вес до того, что реально можно повесить при этом шаге.
    /// Ровно посередине — вниз: лишний вес на штанге хуже недостающего.
    static func roundWeight(_ value: Double, step: Double) -> Double {
        guard value.isFinite, step > 0 else { return value }
        let units = value / step
        let lower = units.rounded(.down)
        let rounded = units - lower > 0.5 + 1e-9 ? lower + 1 : lower
        return (rounded * step * 100).rounded() / 100
    }

    /// Веса программы для упражнений со своим шагом: 82,5 в жиме при шаге 5 кг
    /// не повесить, поэтому план показывает 80.
    private func applySteps(to plan: WorkoutPlan) -> WorkoutPlan {
        // Обычный зал и ни одного своего шага — план ровно тот, что посчитала программа.
        guard !weightSteps.isEmpty || defaultWeightStep != AccessoryHint.step else { return plan }
        return WorkoutPlan(weeks: plan.weeks.map { week in
            WorkoutWeekPlan(id: week.id, number: week.number, days: week.days.map { day in
                WorkoutDayPlan(id: day.id, number: day.number, title: day.title, exercises: day.exercises.map { exercise in
                    guard case .kilograms(let value) = exercise.load else { return exercise }
                    let step = weightStep(for: exercise.name)
                    // Программа считает с шагом 2,5 — такие веса и так вешаются.
                    guard step != AccessoryHint.step else { return exercise }
                    let rounded = Self.roundWeight(value, step: step)
                    guard rounded != value else { return exercise }
                    return ExercisePrescription(
                        id: exercise.id,
                        name: exercise.name,
                        sets: exercise.sets,
                        reps: exercise.reps,
                        load: .kilograms(rounded),
                        isOptional: exercise.isOptional,
                        benchSession: exercise.benchSession,
                        supersetID: exercise.supersetID
                    )
                })
            })
        }, isPeaking: plan.isPeaking)
    }

    // MARK: - Прогрессия подсобки

    /// Один целевой вес для карточки дня и ещё не заполненных подходов.
    func plannedLoad(for exercise: ExercisePrescription, week: Int, day: Int) -> Double? {
        if case .kilograms(let weight) = exercise.load { return weight }
        return accessoryHint(for: exercise, week: week, day: day)?.weight
    }

    /// Что делать с весом подсобки на этой тренировке.
    ///
    /// Двойная прогрессия: сначала растут повторы внутри диапазона, и только
    /// когда верх диапазона закрыт во всех подходах — растёт вес. Так подсобка
    /// не встаёт на одном весе годами и не скачет через силу.
    func accessoryHint(for exercise: ExercisePrescription, week: Int, day: Int) -> AccessoryHint? {
        guard accessoryProgressionEnabled, exercise.needsOwnWeight, let top = exercise.topReps else { return nil }

        // Прошлые разы этого движения — строго раньше текущего дня. Прогрессию
        // программы ведут только её дни; свободной тренировке подходит любой
        // прошлый раз — история уже стоит по времени.
        let previous = history(forExerciseNamed: exercise.name).filter { point in
            if week == Self.freeWeek { return !(point.week == week && point.day == day) }
            return point.week != Self.freeWeek && (point.week, point.day) < (week, day)
        }

        let regular = previous.filter { $0.week != deloadWeek }
        guard let last = regular.last ?? previous.last, let working = last.entries.map(\.weight).max(), working > 0 else {
            return AccessoryHint(
                weight: nil,
                isStepUp: false,
                text: "Запиши вес, с которым \(top) повторений идут впритык — дальше прибавку ведёт приложение."
            )
        }

        // Верх диапазона должен быть закрыт во всех подходах, а не в одном.
        let allSets = last.entries.count >= exercise.sets
        let allTop = last.entries.allSatisfy { $0.reps >= top }

        if deloadWeek == week {
            let baseline = deloadAccessoryWeights?[Self.weightStepKey(exercise.name)]
            let light = baseline.map { deloadWeight($0, for: exercise.name, week: week) }
                ?? (last.week == deloadWeek ? working : deloadWeight(working, for: exercise.name, week: week))
            return AccessoryHint(
                weight: light, isStepUp: false,
                text: "Неделя разгрузки: снизь рабочий вес до \(WeightFormat.kilogramsPrecise(light)).",
                isDeload: true
            )
        }

        if last.week == deloadWeek, let baseline = deloadAccessoryWeights?[Self.weightStepKey(exercise.name)] {
            return AccessoryHint(weight: baseline, isStepUp: false,
                text: "Держи \(WeightFormat.kilogramsPrecise(baseline)) и добери до \(top) в каждом подходе — тогда вес вырастет.")
        }

        if allSets && allTop {
            // Шаг — свой у упражнения: на блоке 2,5, на жиме без мелких блинов 5.
            // От рабочего веса, без округления к сетке: он уже реально висел на штанге.
            let step = weightStep(for: exercise.name)
            let next = ((working + step) * 100).rounded() / 100
            return AccessoryHint(
                weight: next,
                isStepUp: next > working,
                text: "В прошлый раз \(top) во всех подходах — прибавь до \(WeightFormat.kilogramsPrecise(next))."
            )
        }

        if let deload = stallDeload(for: exercise, top: top, previous: previous, working: working) {
            return AccessoryHint(
                weight: deload,
                isStepUp: false,
                text: "Три тренировки подряд на \(WeightFormat.kilogramsPrecise(working)) без роста. Сбрось до \(WeightFormat.kilogramsPrecise(deload)) и набери \(top) заново — так вес снова пойдёт вверх.",
                isDeload: true,
                canDismissStall: true
            )
        }

        return AccessoryHint(
            weight: working,
            isStepUp: false,
            text: "Держи \(WeightFormat.kilogramsPrecise(working)) и добери до \(top) в каждом подходе — тогда вес вырастет."
        )
    }

    /// Сколько тренировок подряд на одном весе без роста считаем застоем.
    static let stallSessions = 3

    /// Вес разгрузки, если движение встало: последние три раза один и тот же
    /// рабочий вес, ни разу не закрыт верх диапазона и повторов не прибавилось. Минус 10% под шаг —
    /// достаточно, чтобы снова пойти вверх, и не так много, чтобы откатиться.
    private func stallDeload(for exercise: ExercisePrescription, top: Int, previous: [ExerciseHistoryPoint], working: Double) -> Double? {
        let key = Self.weightStepKey(exercise.name)
        if stallDismissed[key] == working { return nil }
        let recent = previous.filter { !$0.entries.isEmpty }.suffix(Self.stallSessions)
        guard recent.count == Self.stallSessions else { return nil }
        let stuck = recent.allSatisfy { point in
            point.entries.map(\.weight).max() == working
                && !(point.entries.count >= exercise.sets && point.entries.allSatisfy { $0.reps >= top })
        }
        // Повторы растут на том же весе — двойная прогрессия идёт, это не застой.
        guard stuck, let first = recent.first, let last = recent.last, last.totalReps <= first.totalReps else { return nil }
        let step = weightStep(for: exercise.name)
        var deload = Self.roundWeight(working * 0.9, step: step)
        if deload >= working { deload = working - step }
        return deload > 0 ? deload : nil
    }

    /// «Не сбрасывать»: застой на этом весе больше не предлагаем.
    func dismissStall(for name: String, weight: Double) {
        stallDismissed[Self.weightStepKey(name)] = weight
    }

    // MARK: - Восстановление дат тренировок

    struct UndatedWorkout: Identifiable {
        let id: String
        let week: Int
        let day: Int
        let scheduleOffset: Int
    }

    var hasUndatedWorkoutMarks: Bool {
        let datedKeys = Set(completionLog.map(\.key))
        return completedDayKeys.contains { isOwnKey($0) && !datedKeys.contains($0) }
    }

    var undatedWorkouts: [UndatedWorkout] {
        guard hasUndatedWorkoutMarks else { return [] }
        let datedKeys = Set(completionLog.map(\.key))
        let marked = Set(completedDayKeys)
        return workoutPlan.weeks.flatMap { week in
            week.days.compactMap { day -> UndatedWorkout? in
                let key = dayKey(week: week.number, day: day.number)
                guard marked.contains(key), !datedKeys.contains(key) else { return nil }
                let offset = 7 * (week.number - 1) + (weekday(forDay: day.number) + 5) % 7
                return UndatedWorkout(id: key, week: week.number, day: day.number, scheduleOffset: offset)
            }
        }.sorted { ($0.scheduleOffset, $0.day) < ($1.scheduleOffset, $1.day) }
    }

    @discardableResult
    func restoreWorkoutDates(_ dates: [String: Date], now: Date = Date(), calendar: Calendar = .current) -> Int {
        var restored = 0
        for workout in undatedWorkouts {
            guard let date = dates[workout.id],
                  calendar.startOfDay(for: date) <= calendar.startOfDay(for: now) else { continue }
            recordCompletion(week: workout.week, day: workout.day, now: date, usePlanWeights: false)
            if lastCompletionDate.map({ date > $0 }) ?? true { lastCompletionDate = date }
            restored += 1
        }
        return restored
    }

    /// Редактируемое упражнение завершённой тренировки.
    struct EditableWorkoutExercise: Identifiable, Hashable, Sendable {
        var id: String
        var name: String
        var sets: [SetEntry]
    }

    /// Упражнения и записанные подходы завершённой тренировки для редактирования.
    func editableExercises(for record: CompletionRecord) -> [EditableWorkoutExercise] {
        let prefix = record.key + "|"
        var setsByExercise: [String: [(index: Int, entry: SetEntry)]] = [:]
        for (key, entry) in setLog where key.hasPrefix(prefix) {
            let rest = String(key.dropFirst(prefix.count))
            guard let split = rest.lastIndex(of: "|") else { continue }
            let suffix = rest[rest.index(after: split)...]
            guard let idx = Int(suffix), idx >= 0, String(idx) == suffix else { continue }
            let exID = String(rest[..<split])
            setsByExercise[exID, default: []].append((idx, entry))
        }

        let resolvedNames = PersonalRecords.names(for: self)
        var result: [EditableWorkoutExercise] = []
        var seen = Set<String>()

        if record.week == Self.freeWeek, let free = freeDay(record.day) {
            for ex in free.exercises {
                let ordered = (setsByExercise[ex.id] ?? []).sorted { $0.index < $1.index }.map(\.entry)
                result.append(EditableWorkoutExercise(id: ex.id, name: ex.name, sets: ordered))
                seen.insert(ex.id)
            }
        } else if isOwnKey(record.key) {
            for ex in plannedExercises(week: record.week, day: record.day) {
                let ordered = (setsByExercise[ex.id] ?? []).sorted { $0.index < $1.index }.map(\.entry)
                result.append(EditableWorkoutExercise(id: ex.id, name: ex.name, sets: ordered))
                seen.insert(ex.id)
            }
        }

        for exID in setsByExercise.keys.sorted() where !seen.contains(exID) {
            let ordered = (setsByExercise[exID] ?? []).sorted { $0.index < $1.index }.map(\.entry)
            let displayName = resolvedNames[exID] ?? pastExerciseNames?[exID] ?? exID
            result.append(EditableWorkoutExercise(id: exID, name: displayName, sets: ordered))
            seen.insert(exID)
        }
        return result
    }

    /// Сохраняет изменения завершённой тренировки: дату, длительность, заметку и подходы.
    func updateCompletedWorkout(
        _ record: CompletionRecord,
        date: Date,
        durationMinutes: Int?,
        note: String,
        exercises: [EditableWorkoutExercise],
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        let clampedDay = min(calendar.startOfDay(for: date), calendar.startOfDay(for: now))
        guard let index = completionLog.firstIndex(where: { $0.key == record.key && $0.date == record.date }) else { return }
        let newDate = calendar.isDate(record.date, inSameDayAs: clampedDay) ? record.date : clampedDay
        completionLog[index].date = newDate
        if let minutes = durationMinutes, minutes <= Int.max / 60 {
            completionLog[index].durationSeconds = minutes > 0 ? minutes * 60 : nil
        }
        if record.week == Self.freeWeek, let freeIndex = freeWorkouts.firstIndex(where: { $0.number == record.day }) {
            freeWorkouts[freeIndex].date = newDate
        }
        if isOwnKey(record.key) {
            lastCompletionDate = latestProgramCompletion
        }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedNote.isEmpty {
            workoutNotes.removeValue(forKey: record.key)
        } else {
            workoutNotes[record.key] = trimmedNote
        }

        // A metadata edit must preserve sparse indices and checkmarks without recorded weights.
        let original = Dictionary(editableExercises(for: record).map { ($0.id, $0.sets) },
                                  uniquingKeysWith: { first, _ in first })
        let edited = Dictionary(exercises.map { ($0.id, $0.sets) }, uniquingKeysWith: { first, _ in first })
        let changed = Set(original.keys).union(edited.keys).filter { original[$0] != edited[$0] }
        guard !changed.isEmpty else { return }
        let prefix = record.key + "|"
        for key in Array(setLog.keys) where key.hasPrefix(prefix) {
            let rest = key.dropFirst(prefix.count)
            if let split = rest.lastIndex(of: "|"), changed.contains(String(rest[..<split])) {
                setLog.removeValue(forKey: key)
            }
        }
        for id in changed { setProgress.removeValue(forKey: prefix + id) }

        for ex in exercises where changed.contains(ex.id) {
            let cleanedID = ex.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanedName = ex.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalID = cleanedID.isEmpty ? cleanedName : cleanedID
            guard !finalID.isEmpty else { continue }
            let validSets = ex.sets.filter { $0.weight.isFinite && $0.weight >= 0 && $0.reps >= 0 }
            for (idx, entry) in validSets.enumerated() {
                setLog["\(record.key)|\(finalID)|\(idx)"] = entry
            }
            if !validSets.isEmpty {
                setProgress["\(record.key)|\(finalID)"] = validSets.count
                if record.week == Self.freeWeek,
                   let freeIndex = freeWorkouts.firstIndex(where: { $0.number == record.day }),
                   !freeWorkouts[freeIndex].exercises.contains(where: { $0.id == finalID }) {
                    let topWeight = validSets.map(\.weight).max() ?? 0
                    let targetReps = validSets.first?.reps ?? 8
                    freeWorkouts[freeIndex].exercises.append(
                        FreeExercise(
                            ExercisePrescription(
                                id: finalID,
                                name: cleanedName.isEmpty ? finalID : cleanedName,
                                sets: validSets.count,
                                reps: "\(targetReps)",
                                load: topWeight > 0 ? .kilograms(topWeight) : .repRange("\(targetReps)")
                            )
                        )
                    )
                } else if !isOwnKey(record.key), record.week != Self.freeWeek, !cleanedName.isEmpty {
                    var names = pastExerciseNames ?? [:]
                    names[finalID] = cleanedName
                    pastExerciseNames = names
                }
            }
        }

        // Обновляем фактические веса базовых движений в истории, чтобы графики прогресса не застревали на старых числах.
        if record.week != Self.freeWeek {
            let idx = index
            if isOwnKey(record.key) {
                completionLog[idx].actualSquat = actualWeight(week: record.week, day: record.day, exerciseNames: ["Приседания", "Приседания со штангой"])
                completionLog[idx].actualBench = actualWeight(week: record.week, day: record.day, exerciseNames: ["Жим лёжа"])
                completionLog[idx].actualDeadlift = actualWeight(week: record.week, day: record.day, exerciseNames: ["Становая тяга"])
            } else {
                func editedActual(_ names: Set<String>) -> Double? {
                    exercises
                        .filter { names.contains($0.name.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .flatMap { $0.sets.filter { $0.weight.isFinite && $0.weight >= 0 && $0.reps > 0 }.map(\.weight) }
                        .max()
                }
                completionLog[idx].actualSquat = editedActual(["Приседания", "Приседания со штангой"])
                completionLog[idx].actualBench = editedActual(["Жим лёжа"])
                completionLog[idx].actualDeadlift = editedActual(["Становая тяга"])
            }
        }
    }

    /// Удаляет завершённую тренировку из истории, очищая её подходы и заметку.
    func deleteCompletedWorkout(_ record: CompletionRecord) {
        let prefix = record.key + "|"
        for key in Array(setLog.keys) where key.hasPrefix(prefix) {
            setLog.removeValue(forKey: key)
        }
        for key in Array(setProgress.keys) where key.hasPrefix(prefix) {
            setProgress.removeValue(forKey: key)
        }
        workoutNotes.removeValue(forKey: record.key)

        if record.week == Self.freeWeek {
            completionLog.removeAll { $0.key == record.key && $0.date == record.date }
            freeWorkouts.removeAll { $0.number == record.day }
            return
        }

        if isOwnKey(record.key) {
            setDayCompleted(week: record.week, day: record.day, false)
            if let wave = record.benchSession {
                setBenchCompleted(wave, false)
            }
            removeProgramCompletion(record.key)
        } else {
            completionLog.removeAll { $0.key == record.key && $0.date == record.date }
        }
    }

    /// Исправляет дату записи, сохраняя её привязку к дню плана и подходам.
    func correctWorkoutDate(_ record: CompletionRecord, to date: Date, now: Date = Date(), calendar: Calendar = .current) {
        let corrected = calendar.startOfDay(for: date)
        guard record.week != Self.freeWeek, corrected <= calendar.startOfDay(for: now),
              !calendar.isDate(record.date, inSameDayAs: corrected),
              let index = completionLog.firstIndex(where: { $0.key == record.key && $0.date == record.date }) else { return }
        completionLog[index].date = corrected
        guard isOwnKey(record.key) else { return }
        if lastCompletionDate == nil || lastCompletionDate == record.date {
            lastCompletionDate = latestProgramCompletion
        } else if let latest = lastCompletionDate, corrected > latest {
            lastCompletionDate = corrected
        }
    }

    // MARK: - История по старым отметкам

    private struct BackfillRow {
        let exercise: ExercisePrescription
        let count: Int
        let reps: Int
        let weight: Double
    }

    // A completed session can contain skipped exercises. Only legacy days without
    // any per-set data or session duration may use the whole plan as a fallback.
    private func backfillPlan() -> [(week: Int, day: Int, rows: [BackfillRow])] {
        let logged = groupedEntries()
        var detailed = Set(setProgress.keys.compactMap { SetKeyParts.dayKey(from: $0) })
        detailed.formUnion(logged.keys.compactMap { SetKeyParts.dayKey(from: $0) })
        detailed.formUnion(completionLog.filter { $0.durationSeconds != nil }.map(\.key))
        var result: [(Int, Int, [BackfillRow])] = []
        for week in workoutPlan.weeks {
            for day in week.days {
                let key = dayKey(week: week.number, day: day.number)
                let legacy = !detailed.contains(key) && isCompleted(week: week.number, day: day.number)
                var rows: [BackfillRow] = []
                for exercise in day.exercises {
                    let id = setKey(week: week.number, day: day.number, exercise: exercise)
                    let count = legacy ? exercise.sets : min(exercise.sets, setProgress[id] ?? 0)
                    guard count > 0, logged[id] == nil, exercise.benchSession == nil, exercise.personal?.mixed != true,
                          case .kilograms(let weight) = exercise.load,
                          let reps = exercise.plannedReps, reps > 0 else { continue }
                    rows.append(BackfillRow(exercise: exercise, count: count, reps: reps, weight: weight))
                }
                if !rows.isEmpty { result.append((week.number, day.number, rows)) }
            }
        }
        return result
    }

    func backfillTargets() -> [(week: Int, day: Int)] {
        backfillPlan().map { ($0.week, $0.day) }
    }

    var backfillableWorkouts: Int { backfillPlan().count }

    @discardableResult
    func backfillHistoryFromMarks(now: Date = Date()) -> Int {
        let plan = backfillPlan()
        for target in plan {
            for row in target.rows {
                for index in 0..<row.count {
                    recordSet(week: target.week, day: target.day, exercise: row.exercise,
                              index: index, reps: row.reps, weight: row.weight, now: now)
                }
            }
        }
        return plan.count
    }

    /// Тоннаж по неделям: только записанные подходы, без догадок по плану.
    var weeklyTonnage: [WeeklyTonnage] {
        var totals: [Int: (sum: Double, count: Int)] = [:]
        for (key, entry) in setLog {
            guard let day = SetKeyParts.dayKey(from: key), isOwnKey(day),
                  let week = SetKeyParts.week(fromDayKey: day, prefix: keyPrefix) else { continue }
            let current = totals[week] ?? (0, 0)
            totals[week] = (current.sum + entry.tonnage, current.count + 1)
        }
        return totals
            .map { WeeklyTonnage(week: $0.key, total: $0.value.sum, setCount: $0.value.count) }
            .sorted { $0.week < $1.week }
    }

    // MARK: - Свои упражнения

    func hasSamePlanSettings(as other: ProgramProfile) -> Bool {
        var own = planInputs
        var theirs = other.planInputs
        own.edits = []
        theirs.edits = []
        return own == theirs
    }

    /// Detached draft for plan changes and custom lift rules. Never inserted into SwiftData.
    func planEditingCopy() -> ProgramProfile {
        let copy = ProgramProfile(input: input, name: name)
        copy.profileID = profileID
        copy.programKindRaw = programKindRaw
        copy.cycleWeeks = cycleWeeks
        copy.pausedRules = pausedRules
        copy.customProgram = customProgram
        copy.fullBodyLevelRaw = fullBodyLevelRaw
        copy.euthanasiaInput = euthanasiaInput
        copy.peakingActive = peakingActive
        copy.peakSquat5RM = peakSquat5RM
        copy.peakBench5RM = peakBench5RM
        copy.peakDeadlift5RM = peakDeadlift5RM
        copy.cycleNumber = cycleNumber
        copy.cycleStartedAt = cycleStartedAt
        copy.skipped = skipped
        copy.liftReports = liftReports
        copy.autoregulationEnabled = autoregulationEnabled
        copy.weightSteps = weightSteps
        copy.defaultWeightStep = defaultWeightStep
        copy.deloadWeek = deloadWeek
        copy.deloadAccessoryWeights = deloadAccessoryWeights
        copy.completionLog = completionLog
        copy.completedDayKeys = completedDayKeys
        copy.planEdits = planEdits
        return copy
    }

    /// Limit a draft operation to upcoming, unfinished occurrences. Keep historical edits and logs.
    func restrictedPlanEdits(before: [PlanEdit], after: [PlanEdit], week: Int, day: Int, scope: PlanEditScope) -> [PlanEdit] {
        let allWeeks = cycleWeeks != nil && flexibleCycle ? Array(1...52) : generatedPlan.weeks.map(\.number)
        let affected = Set(allWeeks.filter {
            (scope == .single ? $0 == week : $0 >= week) && !isCompleted(week: $0, day: day)
        })
        guard !affected.isEmpty else { return before }
        var result: [PlanEdit] = []
        for edit in before {
            if after.contains(edit) { result.append(edit); continue }
            let retained = allWeeks.filter {
                edit.matches(week: $0, day: edit.day, isPeaking: edit.isPeaking) && !affected.contains($0)
            }
            if !retained.isEmpty {
                var historical = edit
                historical.includedWeeks = retained
                result.append(historical)
            }
        }
        for edit in after where !before.contains(edit) {
            var upcoming = edit
            upcoming.includedWeeks = allWeeks.filter {
                affected.contains($0) && edit.matches(week: $0, day: day, isPeaking: isPeaking)
            }
            if upcoming.includedWeeks?.isEmpty == false { result.append(upcoming) }
        }
        return result
    }

    /// Редактирование параметров добавленного движения не меняет его место и ключ журнала.
    func updatingAddition(_ old: PlanEdit, with value: PlanEdit, week: Int, scope: PlanEditScope) -> [PlanEdit] {
        if old.scope == scope, old.name == value.name, old.sets == value.sets, old.reps == value.reps,
           old.kilograms == value.kilograms, old.loadText == value.loadText { return planEdits }
        let rowID = old.addedRowID ?? old.id
        let weeks = cycleWeeks != nil && flexibleCycle ? Array(1...52) : generatedPlan.weeks.map(\.number)
        let affected = Set(weeks.filter { (scope == .single ? $0 == week : $0 >= week) && !isCompleted(week: $0, day: old.day) })
        guard !affected.isEmpty else { return planEdits }
        var result: [PlanEdit] = []
        for edit in planEdits {
            guard edit.kind == .add, edit.day == old.day, edit.isPeaking == old.isPeaking,
                  (edit.addedRowID ?? edit.id) == rowID else { result.append(edit); continue }
            let active = weeks.filter { edit.matches(week: $0, day: old.day, isPeaking: old.isPeaking) }
            let remaining = active.filter { !affected.contains($0) }
            if remaining.count == active.count {
                result.append(edit)
            } else if !remaining.isEmpty {
                var history = edit
                history.includedWeeks = remaining
                result.append(history)
            }
            if edit.id == old.id {
                var updated = value
                updated.addedRowID = rowID
                updated.includedWeeks = weeks.filter { affected.contains($0) }
                result.append(updated)
            }
        }
        return result
    }

    /// Порядок упражнений дня. Пустой список убирает свою перестановку.
    func setOrder(_ ids: [String], week: Int, day: Int, scope: PlanEditScope) {
        let peaking = isPeaking
        planEdits.removeAll {
            $0.kind == .order && $0.day == day && $0.isPeaking == peaking
                && (scope == .everyWeek || $0.week == nil || $0.week == week)
        }
        guard !ids.isEmpty else { return }
        planEdits.append(PlanEdit(
            kind: .order,
            day: day,
            week: scope == .single ? week : nil,
            isPeaking: peaking,
            order: ids
        ))
    }

    /// Правки, которые действуют на конкретную тренировку.
    func edits(week: Int, day: Int) -> [PlanEdit] {
        planEdits.filter { $0.matches(week: week, day: day, isPeaking: isPeaking) }
    }

    /// Упражнения дня, как их предлагает сама программа, без правок.
    func generatedExercises(week: Int, day: Int) -> [ExercisePrescription] {
        generatedPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises ?? []
    }

    @discardableResult
    func addExercise(
        name: String,
        sets: Int,
        reps: String,
        kilograms: Double?,
        loadText: String?,
        week: Int,
        day: Int,
        scope: PlanEditScope
    ) -> PlanEdit {
        let edit = PlanEdit(
            kind: .add,
            day: day,
            week: scope == .single ? week : nil,
            isPeaking: isPeaking,
            name: name,
            sets: sets,
            reps: reps,
            kilograms: kilograms,
            loadText: loadText
        )
        planEdits.append(edit)
        return edit
    }

    @discardableResult
    func replaceExercise(
        _ target: ExercisePrescription,
        name: String,
        sets: Int,
        reps: String,
        kilograms: Double?,
        loadText: String?,
        week: Int,
        day: Int,
        scope: PlanEditScope
    ) -> PlanEdit {
        dropEdits(targeting: target.id, day: day, week: week, scope: scope)
        let edit = PlanEdit(
            kind: .replace,
            day: day,
            week: scope == .single ? week : nil,
            isPeaking: isPeaking,
            targetID: target.id,
            name: name,
            sets: sets,
            reps: reps,
            kilograms: kilograms,
            loadText: loadText
        )
        planEdits.append(edit)
        return edit
    }

    @discardableResult
    func hideExercise(_ target: ExercisePrescription, week: Int, day: Int, scope: PlanEditScope) -> PlanEdit {
        dropEdits(targeting: target.id, day: day, week: week, scope: scope)
        let edit = PlanEdit(
            kind: .hide,
            day: day,
            week: scope == .single ? week : nil,
            isPeaking: isPeaking,
            targetID: target.id
        )
        planEdits.append(edit)
        return edit
    }

    /// Убирает правку и вместе с ней осиротевшие отметки подходов:
    /// упражнения больше нет, а его закрытые подходы остались бы в хранилище.
    func removeEdit(_ edit: PlanEdit) {
        planEdits.removeAll { $0.id == edit.id }
        // Ключи снимаем заранее: словарь нельзя править, обходя его же ключи.
        let suffix = "|" + edit.id
        let orphaned = setProgress.keys.filter { $0.hasSuffix(suffix) }
        for key in orphaned { setProgress[key] = nil }
        // У журнала факта ключ длиннее на номер подхода, поэтому ищем вхождение.
        let inner = "|" + edit.id + "|"
        let orphanedLog = setLog.keys.filter { $0.contains(inner) }
        for key in orphanedLog { setLog[key] = nil }
    }

    func removeEdits(week: Int, day: Int) {
        for edit in edits(week: week, day: day) { removeEdit(edit) }
    }

    /// Одно упражнение — одна правка. Иначе замена поверх замены накопила бы
    /// цепочку, из которой не выбраться кнопкой «вернуть как было».
    private func dropEdits(targeting targetID: String, day: Int, week: Int, scope: PlanEditScope) {
        let peaking = isPeaking
        let stale = planEdits.filter {
            $0.targetID == targetID && $0.day == day && $0.isPeaking == peaking
                && (scope == .everyWeek || $0.week == nil || $0.week == week)
        }
        for edit in stale { removeEdit(edit) }
    }

    var maximumLabel: String { programKind.usesFiveRepMax ? "5ПМ" : "1ПМ" }
    var totalDays: Int { workoutPlan.weeks.reduce(0) { $0 + $1.days.count } }

    /// Ключ отметки. У пикового цикла своё пространство имён, иначе его дни
    /// накладывались бы на дни основной программы — недели там нумеруются с единицы.
    func dayKey(week: Int, day: Int) -> String {
        // Свободные тренировки — вне циклов и пикового режима: их история одна.
        if week == Self.freeWeek { return Self.freeKey(day) }
        return keyPrefix + "\(week)-\(day)"
    }

    /// Пространство имён отметок: номер цикла и пиковый режим.
    ///
    /// Первый цикл не добавляет ничего — ключи сохранённых профилей остаются
    /// прежними, миграция не нужна.
    var keyPrefix: String {
        let cycle = cycleNumber > 1 ? "c\(cycleNumber)-" : ""
        return isPeaking ? cycle + "peak-" : cycle
    }

    /// Принадлежит ли ключ текущему пространству.
    ///
    /// Одной проверки префикса мало: у пустого префикса «peak-1-1» тоже
    /// начинается с него, а у «c2-» внутри может лежать пиковый ключ.
    func isOwnKey(_ key: String) -> Bool {
        guard !key.hasPrefix("free-"), key.hasPrefix(keyPrefix) else { return false }
        let rest = key.dropFirst(keyPrefix.count)
        return !rest.contains("peak-") && !rest.hasPrefix("c")
    }

    func isCompleted(week: Int, day: Int) -> Bool {
        if week == Self.freeWeek { return freeDay(day)?.completed ?? false }
        return completedDayKeys.contains(dayKey(week: week, day: day))
    }

    private var latestProgramCompletion: Date? {
        completionLog.lazy.filter { self.isOwnKey($0.key) }.map(\.date).max()
    }

    private func removeProgramCompletion(_ key: String) {
        let removedLatest = completionLog.contains { record in
            guard record.key == key, let last = lastCompletionDate else { return false }
            return Calendar.current.isDate(record.date, inSameDayAs: last) || record.date >= last
        }
        completionLog.removeAll { $0.key == key }
        if removedLatest { lastCompletionDate = latestProgramCompletion }
    }

    /// В активной тренировке известен старт, при ручной отметке — только конец.
    static func healthInterval(now: Date, trainingDate: Date?, durationSeconds: Int?) -> DateInterval {
        let duration = max(60, Double(durationSeconds ?? 3600))
        return DateInterval(start: trainingDate ?? now.addingTimeInterval(-duration), duration: duration)
    }

    /// Отметка дня. Верхний день двигает волну жима на одну тренировку:
    /// какая именно это тренировка, определяет счётчик волны, а не день недели.
    func toggleCompleted(week: Int, day: Int, now: Date = Date(), durationSeconds: Int? = nil,
                         effort: String? = nil, trainingDate: Date? = nil, scheduledBench: Int? = nil, preserveSetProgress: Bool = false) {
        let date = trainingDate ?? now
        // Свободная тренировка программу не двигает: только история.
        if week == Self.freeWeek {
            setFreeCompleted(day, !isCompleted(week: week, day: day), now: date, durationSeconds: durationSeconds, effort: effort, trainingDate: trainingDate)
            return
        }
        let done = !isCompleted(week: week, day: day)
        setDayCompleted(week: week, day: day, done, requireMarks: preserveSetProgress)
        var wave: Int?
        if carriesBenchWave(day: day) {
            let key = dayKey(week: week, day: day)
            wave = done ? (scheduledBench ?? nextBenchSession)
                : (completionLog.first { $0.key == key }?.benchSession ?? benchSession(week: week, day: day))
            if let wave { setBenchCompleted(wave, done) }
        }
        // Только ручная отметка всего дня заполняет пропущенные подходы.
        if !done || !preserveSetProgress { syncSets(week: week, day: day, filled: done) }
        // Возместил пропущенное — задержка снимается сама.
        if done {
            deferredUntil = nil
            skipped.removeAll { $0.week == week && $0.day == day && isCurrentSkip($0) }
        }
        if done {
            lastCompletionDate = max(lastCompletionDate ?? date, date)
            recordCompletion(week: week, day: day, now: date, durationSeconds: durationSeconds, effort: effort, wave: wave)
            let interval = Self.healthInterval(now: now, trainingDate: trainingDate, durationSeconds: durationSeconds)
            let workoutTitle = "\(name) · Неделя \(week), день \(day)"
            let totalTonnage = tonnage(forDayKey: dayKey(week: week, day: day))
            Task {
                await HealthKitService.shared.saveWorkout(
                    startDate: interval.start,
                    endDate: interval.end,
                    title: workoutTitle,
                    totalTonnageKg: totalTonnage
                )
            }
        } else {
            let key = dayKey(week: week, day: day)
            removeProgramCompletion(key)
        }
    }

    /// Кладёт в историю дату и рабочие веса основных движений этого дня.
    private func recordCompletion(week: Int, day: Int, now: Date, durationSeconds: Int? = nil, effort: String? = nil, usePlanWeights: Bool = true, wave: Int? = nil) {
        let key = dayKey(week: week, day: day)
        let previous = completionLog.first { $0.key == key }
        completionLog.removeAll { $0.key == key }
        if week == Self.freeWeek {
            // У свободной тренировки нет весов программы — только дата, время и усилие.
            completionLog.append(previous.map {
                var record = $0
                record.durationSeconds = durationSeconds ?? record.durationSeconds
                record.effort = effort ?? record.effort
                return record
            } ?? CompletionRecord(key: key, date: now, week: week, day: day, squat: nil, bench: nil, deadlift: nil,
                                  durationSeconds: durationSeconds, effort: effort))
            return
        }

        let exercises = workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises ?? []

        func weight(_ name: String) -> Double? {
            guard usePlanWeights, let load = exercises.first(where: { $0.name == name })?.load,
                  case .kilograms(let value) = load else { return nil }
            return value
        }

        completionLog.append(CompletionRecord(
            key: key,
            date: now,
            week: week,
            day: day,
            squat: weight("Приседания") ?? weight("Приседания со штангой"),
            bench: weight("Жим лёжа"),
            deadlift: weight("Становая тяга"),
            actualSquat: actualWeight(week: week, day: day, exerciseNames: ["Приседания", "Приседания со штангой"]),
            actualBench: actualWeight(week: week, day: day, exerciseNames: ["Жим лёжа"]),
            actualDeadlift: actualWeight(week: week, day: day, exerciseNames: ["Становая тяга"]),
            durationSeconds: durationSeconds,
            effort: effort,
            benchSession: wave ?? previous?.benchSession
        ))
    }

    /// Обновляет запись истории, если день уже отмечен: факт мог появиться позже.
    /// Дату оставляем исходную — тренировка была тогда, а не в момент правки.
    /// Время и усилие уже отмеченной тренировки. День мог закрыться раньше —
    /// отметкой на «Сегодня» или последним подходом, — а итог пришёл с экрана
    /// завершения; без этого он терялся, и в истории не было ни времени, ни усилия.
    func setWorkoutSummary(week: Int, day: Int, durationSeconds: Int?, effort: String?) {
        let key = dayKey(week: week, day: day)
        guard let index = completionLog.firstIndex(where: { $0.key == key }) else {
            let now = Date()
            if week == Self.freeWeek {
                setFreeCompleted(day, true, now: now, durationSeconds: durationSeconds, effort: effort)
                return
            }
            setDayCompleted(week: week, day: day, true)
            recordCompletion(week: week, day: day, now: now, durationSeconds: durationSeconds, effort: effort)
            lastCompletionDate = max(lastCompletionDate ?? now, now)
            return
        }
        if let durationSeconds { completionLog[index].durationSeconds = durationSeconds }
        if let effort { completionLog[index].effort = effort }
    }

    private func refreshCompletion(week: Int, day: Int) {
        guard week != Self.freeWeek, isCompleted(week: week, day: day) else { return }
        let key = dayKey(week: week, day: day)
        guard let index = completionLog.firstIndex(where: { $0.key == key }) else { return }
        var record = completionLog[index]
        record.actualSquat = actualWeight(week: week, day: day, exerciseNames: ["Приседания", "Приседания со штангой"])
        record.actualBench = actualWeight(week: week, day: day, exerciseNames: ["Жим лёжа"])
        record.actualDeadlift = actualWeight(week: week, day: day, exerciseNames: ["Становая тяга"])
        completionLog[index] = record
    }

    // MARK: - Отметка по подходам

    private func setKey(week: Int, day: Int, exercise: ExercisePrescription) -> String {
        dayKey(week: week, day: day) + "|" + exercise.id
    }

    func completedSets(week: Int, day: Int, exercise: ExercisePrescription) -> Int {
        setProgress[setKey(week: week, day: day, exercise: exercise)] ?? 0
    }

    /// Записанные подходы занимают свои позиции, быстрые отметки — первые свободные.
    static func isSetMarked(_ index: Int, done: Int, logged: Set<Int>) -> Bool {
        logged.contains(index) || index - logged.filter { $0 < index }.count < done - logged.count
    }

    /// Тап по точке доводит счётчик до неё; повторный тап по последней закрытой — снимает её.
    /// Возвращает `true`, если подход добавлен, — по этому признаку запускается отдых.
    @discardableResult
    func toggleSet(week: Int, day: Int, exercise: ExercisePrescription, index: Int) -> Bool {
        let key = setKey(week: week, day: day, exercise: exercise)
        let current = setProgress[key] ?? 0
        // Записанные вне очереди подходы за нажатой точкой тоже входят в счётчик.
        let later = entries(week: week, day: day, exercise: exercise).filter { $0.index > index }.count
        let through = index + 1 + later
        let target = current == through ? through - 1 : through
        setProgress[key] = target > 0 ? target : nil
        return target > current
    }

    /// Упражнения без подходов (тест 1ПМ) в расчёт не идут — там нечего отмечать.
    func allSetsDone(for workout: ScheduledWorkout) -> Bool {
        let list = exercises(for: workout).filter { $0.sets > 0 }
        guard !list.isEmpty else { return false }
        return list.allSatisfy {
            completedSets(week: workout.week, day: workout.day.number, exercise: $0) >= $0.sets
        }
    }

    /// Точки и отметка дня не должны расходиться: закрыли день — гасим все точки.
    private func syncSets(week: Int, day: Int, filled: Bool) {
        let exercises = workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises ?? []
        for exercise in exercises {
            let key = setKey(week: week, day: day, exercise: exercise)
            setProgress[key] = filled && exercise.sets > 0 ? exercise.sets : nil
        }
    }

    /// Обновляет количество выполненных подходов в упражнении.
    func updateCompletedSets(week: Int, day: Int, exercise: ExercisePrescription, count: Int) {
        let key = setKey(week: week, day: day, exercise: exercise)
        if count <= 0 {
            setProgress[key] = nil
        } else {
            setProgress[key] = count
        }
    }

    /// Слепок отметок одного дня: им отмена тренировки возвращает всё как было.
    struct DaySnapshot: Codable {
        let progress: [String: Int]
        let log: [String: SetEntry]
    }

    func snapshotDay(week: Int, day: Int) -> DaySnapshot {
        let prefix = dayKey(week: week, day: day) + "|"
        return DaySnapshot(
            progress: setProgress.filter { $0.key.hasPrefix(prefix) },
            log: setLog.filter { $0.key.hasPrefix(prefix) }
        )
    }

    /// Возвращает отметки дня к слепку. Выполненность дня и история не трогаются:
    /// тренировка, закрытая до начала сессии, после отмены сессии остаётся закрытой.
    func restoreDay(_ snapshot: DaySnapshot, week: Int, day: Int, now: Date = Date()) {
        let prefix = dayKey(week: week, day: day) + "|"
        // Собираем словари целиком и присваиваем один раз: каждое присваивание
        // свойства модели — это запись в хранилище.
        setProgress = setProgress.filter { !$0.key.hasPrefix(prefix) }
            .merging(snapshot.progress) { _, restored in restored }
        setLog = setLog.filter { !$0.key.hasPrefix(prefix) }
            .merging(snapshot.log) { _, restored in restored }
        refreshCompletion(week: week, day: day)
    }

    /// Полный сброс подходов и записей дня (при отмене/удалении тренировки).
    func resetDaySets(week: Int, day: Int) {
        let prefix = dayKey(week: week, day: day) + "|"
        let progressKeys = setProgress.keys.filter { $0.hasPrefix(prefix) }
        for k in progressKeys {
            setProgress[k] = nil
        }
        let logKeys = setLog.keys.filter { $0.hasPrefix(prefix) }
        for k in logKeys {
            setLog[k] = nil
        }
        if week == Self.freeWeek {
            setFreeCompleted(day, false)
            return
        }
        let dKey = dayKey(week: week, day: day)
        if carriesBenchWave(day: day),
           let wave = completionLog.first(where: { $0.key == dKey })?.benchSession ?? benchSession(week: week, day: day) {
            setBenchCompleted(wave, false)
        }
        removeProgramCompletion(dKey)
        setDayCompleted(week: week, day: day, false)
    }

    /// Дни, которые несут волну жима: в «Верх / Низ» это верхние дни — первый и третий.
    func carriesBenchWave(day: Int) -> Bool {
        programKind.hasBenchWave && (day == 1 || day == 3)
    }

    /// Упражнения тренировки: вспомогательные — из дня программы, жим — из волны.
    func exercises(for workout: ScheduledWorkout) -> [ExercisePrescription] {
        exercises(day: workout.day, benchSession: workout.benchSession, week: workout.week)
    }

    /// То же самое, но по дню напрямую. Экран деталей берёт день из свежего плана,
    /// а не из расписания, собранного до правки, — иначе добавленное упражнение
    /// появлялось бы только после выхода и повторного захода.
    func exercises(day: WorkoutDayPlan, benchSession: Int?, week: Int? = nil) -> [ExercisePrescription] {
        guard let session = benchSession,
              let rawWave = benchWave.first(where: { $0.id == session })
        else { return day.exercises }
        let resolvedWeek = week ?? Int(day.id.split(separator: "-").first ?? "")
        let wave = (deloadWeek != nil && deloadWeek == resolvedWeek)
            ? rawWave.deloaded(step: weightStep(for: rawWave.exerciseName))
            : rawWave

        return day.exercises.map { exercise in
            guard exercise.benchSession != nil else { return exercise }
            return ExercisePrescription(
                id: exercise.id,
                name: wave.exerciseName,
                sets: wave.sets.count,
                reps: wave.repsText,
                load: .repRange(wave.weightsText),
                benchSession: wave.id,
                supersetID: exercise.supersetID
            )
        }
    }

    private func setDayCompleted(week: Int, day: Int, _ done: Bool, requireMarks: Bool = false) {
        let key = dayKey(week: week, day: day)
        if programKind == .custom, var custom = customProgram, var rules = custom.liftRules, !rules.isEmpty,
           done != completedDayKeys.contains(key) {
            let exercises = done ? (dayPlan(week: week, day: day)?.exercises ?? []) : []
            for index in rules.indices {
                let rule = rules[index]
                if !done {
                    rules[index].completed.removeAll { $0 == key }
                } else if !rule.completed.contains(key), exercises.contains(where: {
                    PersonalRule.liftID($0.name) == rule.lift &&
                    (!requireMarks || completedSets(week: week, day: day, exercise: $0) > 0)
                }), rule.completed.count < rule.stages().count {
                    rules[index].completed.append(key)
                }
            }
            custom.liftRules = rules
            customProgram = custom
        }
        if done {
            if !completedDayKeys.contains(key) { completedDayKeys.append(key) }
        } else {
            completedDayKeys.removeAll { $0 == key }
        }
    }

    // MARK: - Расписание по дням недели

    var trainingDayCount: Int {
        switch programKind {
        case .texas, .fullBody, .proTexas, .euthanasia: return 3
        case .upperLower: return 4
        case .custom: return max(customProgram?.days.count ?? 3, 1)
        }
    }

    /// «Верх / Низ» — понедельник, вторник, четверг, пятница. Техас — понедельник, среда, пятница.
    var defaultWeekdays: [Int] {
        switch trainingDayCount {
        case 1: return [2]
        case 2: return [2, 5]
        case 3: return [2, 4, 6]
        case 4: return [2, 3, 5, 6]
        case 5: return [2, 3, 4, 5, 6]
        case 6: return [2, 3, 4, 5, 6, 7]
        default: return Array(RuDate.weekOrder.prefix(max(trainingDayCount, 1)))
        }
    }

    var weekdays: [Int] {
        scheduleWeekdays.count == trainingDayCount ? scheduleWeekdays : defaultWeekdays
    }

    func weekday(forDay day: Int) -> Int {
        let list = weekdays
        guard day >= 1, day <= list.count else { return list.first ?? 2 }
        return list[day - 1]
    }

    func setWeekday(_ weekday: Int, forDay day: Int) {
        var list = weekdays
        guard day >= 1, day <= list.count else { return }
        list[day - 1] = weekday
        scheduleWeekdays = list
    }

    func weekdayName(forDay day: Int) -> String { RuDate.full(weekday: weekday(forDay: day)) }
    func shortWeekdayName(forDay day: Int) -> String { RuDate.short(weekday: weekday(forDay: day)) }

    /// Заголовок дня с реальным днём недели: «ПОНЕДЕЛЬНИК · ВЕРХ ТЯЖЁЛЫЙ».
    func fullTitle(forDay day: WorkoutDayPlan) -> String {
        weekdayName(forDay: day.number).uppercased() + " · " + day.title
    }

    var schedule: WorkoutSchedule {
        WorkoutScheduler.build(profile: self, plan: workoutPlan)
    }

    /// Ближайшая дата, на которую попадёт тренировочный день с его днём недели.
    func nextOccurrence(ofDay day: Int, now: Date = Date(), calendar base: Calendar = .current) -> Date {
        let calendar = WorkoutScheduler.trainingCalendar(base)
        let startOfToday = calendar.startOfDay(for: now)
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday
        let offset = (weekday(forDay: day) - 2 + 7) % 7
        let candidate = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? startOfToday
        guard candidate < startOfToday else { return candidate }
        return calendar.date(byAdding: .weekOfYear, value: 1, to: candidate) ?? candidate
    }

    /// Дата, на которую встанет день плана, если сделать его текущим.
    /// В очереди это ближайший свободный тренировочный день, иначе — свой день недели.
    func plannedStartDate(forDay day: Int, now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch scheduleMode {
        case .queue: return WorkoutScheduler.nextTrainingSlot(profile: self, now: now, calendar: calendar)
        case .weekday: return nextOccurrence(ofDay: day, now: now, calendar: calendar)
        }
    }

    /// «Я сейчас здесь»: всё до выбранного дня отмечается выполненным, выбранный день
    /// становится следующим. Нужно после переустановки, когда история отметок потеряна.
    func setCurrentWorkout(week: Int, day: Int, now: Date = Date(), calendar: Calendar = .current) {
        // Чужое пространство имён не трогаем: сброс внутри пикирования
        // не должен стирать историю основного цикла и наоборот.
        let weeks = workoutPlan.weeks
        var keys: [String] = []
        skipped.removeAll { skip in
            isCurrentSkip(skip) && (skip.week > week || (skip.week == week && skip.day >= day))
        }
        deferredUntil = nil
        completedBenchSessions = []
        // Волна остаётся непрерывной: сколько верхних дней закрыли, столько жимов и сделано.
        var benchDone = 0
        for planWeek in weeks {
            for planDay in planWeek.days where planWeek.number < week || (planWeek.number == week && planDay.number < day) {
                guard !isSkipped(week: planWeek.number, day: planDay.number) else { continue }
                keys.append(dayKey(week: planWeek.number, day: planDay.number))
                if carriesBenchWave(day: planDay.number) { benchDone += 1 }
            }
        }
        completedDayKeys = completedDayKeys.filter { !isOwnKey($0) } + keys
        // Перемещение в плане не означает, что пользователь выполнил подходы.
        if programKind == .custom, var custom = customProgram, var rules = custom.liftRules {
            let retained = Set(keys)
            for index in rules.indices {
                rules[index].completed.removeAll { isOwnKey($0) && !retained.contains($0) }
            }
            custom.liftRules = rules
            customProgram = custom
        }
        if benchDone > 0 { completedBenchSessions = Array(1...min(benchDone, cycleBenchCount)) }
        // Привязка к календарной неделе больше не используется: оба режима считают
        // даты от сегодняшнего дня и от того, что осталось невыполненным.
        scheduleAnchorWeek = 0
        scheduleAnchorDate = nil
    }

    /// То же самое, но по номеру тренировки волны жима.
    func setCurrentBenchSession(_ session: Int, now: Date = Date(), calendar: Calendar = .current) {
        let target = day(forBenchSession: session)
        setCurrentWorkout(week: target.week, day: target.day, now: now, calendar: calendar)
    }

    // MARK: - Волна «Жим 14»

    var benchWave: [BenchSessionPlan] {
        guard programKind.hasBenchWave else { return [] }
        return UpperLowerCalculator.benchWave(input: upperLowerInput, weeks: cycleWeeks ?? 7)
    }

    /// Номер жимовой тренировки волны для дня программы «Верх / Низ».
    /// Понедельник (день 1) — нечётные номера, четверг (день 3) — чётные.
    func benchSession(week: Int, day: Int) -> Int? {
        guard programKind.hasBenchWave else { return nil }
        switch day {
        case 1: return (week - 1) * 2 + 1
        case 3: return (week - 1) * 2 + 2
        default: return nil
        }
    }

    /// День программы, которому принадлежит тренировка волны жима.
    func day(forBenchSession session: Int) -> (week: Int, day: Int) {
        ((session + 1) / 2, session % 2 == 1 ? 1 : 3)
    }

    func isBenchCompleted(_ session: Int) -> Bool { completedBenchSessions.contains(session) }

    /// Отметка жимовой тренировки синхронно отмечает соответствующий день программы.
    func toggleBenchCompleted(_ session: Int, now: Date = Date()) {
        let done = !isBenchCompleted(session)
        setBenchCompleted(session, done)
        let owner = completionLog.first { isOwnKey($0.key) && $0.benchSession == session }
        let target = owner.map { (week: $0.week, day: $0.day) } ?? day(forBenchSession: session)
        setDayCompleted(week: target.week, day: target.day, done)
        syncSets(week: target.week, day: target.day, filled: done)
        let key = dayKey(week: target.week, day: target.day)
        if !done {
            removeProgramCompletion(key)
        } else {
            skipped.removeAll { $0.week == target.week && $0.day == target.day && isCurrentSkip($0) }
            deferredUntil = nil
            if !completionLog.contains(where: { $0.key == key }) {
                recordCompletion(week: target.week, day: target.day, now: now, wave: session)
                lastCompletionDate = max(lastCompletionDate ?? now, now)
            }
        }
    }

    private func setBenchCompleted(_ session: Int, _ done: Bool) {
        if done {
            if !completedBenchSessions.contains(session) { completedBenchSessions.append(session) }
        } else {
            completedBenchSessions.removeAll { $0 == session }
        }
    }

    var completedBenchCount: Int { Set(completedBenchSessions).count }

    /// Первая неотмеченная жимовая тренировка волны.
    var nextBenchSession: Int? {
        (1...max(1, cycleBenchCount)).first { !isBenchCompleted($0) }
    }

    var peakingInput: ProgramInput {
        var value = input
        value.squat5RM = peakSquat5RM ?? squat5RM
        value.bench5RM = peakBench5RM ?? bench5RM
        value.deadlift5RM = peakDeadlift5RM ?? deadlift5RM
        return value
    }

    /// Считаем только текущий цикл: отметки пикирования лежат в своём пространстве имён.
    var completedDayCount: Int {
        Set(completedDayKeys.filter { isOwnKey($0) }).count
    }

    static func clearCache() { PlanCache.clear() }
}


// MARK: - Кэш плана

/// Входные данные плана: одинаковые — значит, и план тот же самый.
fileprivate struct PlanInputs: Equatable {
    let kind: String
    let peaking: Bool
    let input: ProgramInput
    let peakingInput: ProgramInput
    let fullBodyLevel: String
    let euthanasia: EuthanasiaInput?
    let cycleWeeks: Int?
    let custom: CustomProgram?
    let ruleDays: [String]
    var edits: [PlanEdit]
    let skipped: [SkippedWorkout]
    let reports: [LiftReport]
    let autoregulation: Bool
    let cycle: Int
    let cycleStart: Date
    let steps: [String: Double]
    let defaultStep: Double
    let deloadWeek: Int?
}

/// Несколько последних посчитанных планов. Ключ — сами входные данные,
/// поэтому кэш общий для всех профилей и не может отдать чужой или старый план.
fileprivate enum PlanCache {
    enum Kind { case full, generated }

    private static let lock = NSLock()
    private static var entries: [(kind: Kind, inputs: PlanInputs, plan: WorkoutPlan)] = []
    private static let limit = 6

    static func plan(for inputs: PlanInputs, kind: Kind, build: () -> WorkoutPlan) -> WorkoutPlan {
        lock.lock()
        if let hit = entries.first(where: { $0.kind == kind && $0.inputs == inputs }) {
            lock.unlock()
            return hit.plan
        }
        lock.unlock()
        // Считаем без замка: внутри расчёт может сам спросить другой план.
        let plan = build()
        lock.lock()
        entries.removeAll { $0.kind == kind && $0.inputs == inputs }
        entries.insert((kind, inputs, plan), at: 0)
        if entries.count > limit { entries.removeLast(entries.count - limit) }
        lock.unlock()
        return plan
    }

    static func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }
}
