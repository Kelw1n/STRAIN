import Foundation

// MARK: - Карта восстановления мышц и готовность дня (STRAIN 3.2)

/// Анатомическая зона на 2D-карте тела.
enum BodyRegion: String, CaseIterable, Identifiable, Hashable, Sendable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case forearms
    case quads
    case hamstrings
    case glutes
    case calves
    case abs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chest: return "Грудь"
        case .back: return "Спина"
        case .shoulders: return "Плечи"
        case .biceps: return "Бицепс"
        case .triceps: return "Трицепс"
        case .forearms: return "Предплечья"
        case .quads: return "Квадрицепсы"
        case .hamstrings: return "Бицепс бедра"
        case .glutes: return "Ягодицы"
        case .calves: return "Икры"
        case .abs: return "Пресс"
        }
    }

    var isLarge: Bool {
        switch self {
        case .chest, .back, .quads, .hamstrings, .glutes:
            return true
        case .shoulders, .biceps, .triceps, .forearms, .calves, .abs:
            return false
        }
    }

    /// Время базового восстановления группы мышц после плотной работы (часы).
    var recoveryHours: Double {
        isLarge ? 72.0 : 48.0
    }

    /// Оптимальный недельный объём (эффективные рабочие подходы).
    var optimalWeeklyRange: ClosedRange<Int> {
        isLarge ? 10...20 : 6...14
    }

    static func fromLibraryID(_ id: String) -> BodyRegion? {
        BodyRegion(rawValue: id.lowercased())
    }
}

/// Самочувствие перед тренировкой — влияет на индекс готовности дня.
enum ReadinessMood: Int, CaseIterable, Identifiable, Sendable {
    case low = 1
    case tired = 2
    case good = 3
    case peak = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .low: return "Разбит"
        case .tired: return "Устал"
        case .good: return "В тонусе"
        case .peak: return "Заряжен"
        }
    }

    var emoji: String {
        switch self {
        case .low: return "😴"
        case .tired: return "😐"
        case .good: return "🙂"
        case .peak: return "🔥"
        }
    }

    var readinessDelta: Int {
        switch self {
        case .low: return -14
        case .tired: return -6
        case .good: return 4
        case .peak: return 10
        }
    }

    static func key(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "strain_checkin_%04d-%02d-%02d", y, m, d)
    }

    static func today(now: Date = Date()) -> ReadinessMood? {
        let raw = UserDefaults.standard.integer(forKey: key(for: now))
        return raw == 0 ? nil : ReadinessMood(rawValue: raw)
    }

    static func saveToday(_ mood: ReadinessMood?, now: Date = Date()) {
        let storageKey = key(for: now)
        if let mood {
            UserDefaults.standard.set(mood.rawValue, forKey: storageKey)
        } else {
            UserDefaults.standard.removeObject(forKey: storageKey)
        }
    }
}

/// Состояние восстановления одной группы мышц.
struct MuscleRecoveryState: Identifiable, Hashable, Sendable {
    let region: BodyRegion
    /// Готовность мышцы в процентах (`15...100`).
    let recoveryPercent: Int
    /// Эффективные подходы за последние 7 дней (основная = 1.0, вторичная = 0.45).
    let weeklySets: Double
    /// Сколько часов прошло с последней нагрузки на эту мышцу.
    let hoursSinceLastWork: Double?
    /// До 3 недавних упражнений, нагружавших мышцу.
    let recentExercises: [String]
    /// Задействована ли мышца в ближайшей запланированной тренировке.
    let inTodayPlan: Bool

    var id: BodyRegion { region }

    var statusTitle: String {
        if recoveryPercent >= 85 { return "Готова" }
        if recoveryPercent >= 55 { return "Восстанавливается" }
        return "Пик нагрузки"
    }

    var weeklySetsRounded: Int {
        Int(weeklySets.rounded())
    }
}

/// Полный слепок восстановления тела и готовности дня.
struct BodyRecoverySnapshot: Equatable, Sendable {
    let muscles: [BodyRegion: MuscleRecoveryState]
    let readinessScore: Int
    let todayPrimary: Set<BodyRegion>
    let todaySecondary: Set<BodyRegion>
    let checkin: ReadinessMood?

    var orderedStates: [MuscleRecoveryState] {
        BodyRegion.allCases.compactMap { muscles[$0] }
            .sorted {
                if $0.recoveryPercent != $1.recoveryPercent {
                    return $0.recoveryPercent < $1.recoveryPercent
                }
                if $0.weeklySets != $1.weeklySets {
                    return $0.weeklySets > $1.weeklySets
                }
                return $0.region.title < $1.region.title
            }
    }

    var mostFatigued: [MuscleRecoveryState] {
        Array(orderedStates.filter { $0.recoveryPercent < 95 }.prefix(3))
    }

    var readyCount: Int {
        muscles.values.filter { $0.recoveryPercent >= 85 }.count
    }

    var readinessLabel: String {
        if readinessScore >= 82 { return "Отличная готовность" }
        if readinessScore >= 60 { return "Умеренная нагрузка" }
        return "Нужно восстановление"
    }

    func state(for region: BodyRegion) -> MuscleRecoveryState {
        muscles[region] ?? MuscleRecoveryState(
            region: region,
            recoveryPercent: 100,
            weeklySets: 0,
            hoursSinceLastWork: nil,
            recentExercises: [],
            inTodayPlan: todayPrimary.contains(region) || todaySecondary.contains(region)
        )
    }
}

enum MuscleRecoveryEngine {
    /// Основные и второстепенные мышечные группы упражнения.
    static func regions(for exerciseName: String, custom: [LibraryExercise] = []) -> (primary: [BodyRegion], secondary: [BodyRegion]) {
        if let entry = ExerciseLibrary.find(named: exerciseName, custom: custom) {
            let primary = BodyRegion.fromLibraryID(entry.group).map { [$0] } ?? []
            var secondary = entry.secondary.compactMap(BodyRegion.fromLibraryID)
            secondary.removeAll { primary.contains($0) }
            if !primary.isEmpty {
                return (primary, secondary)
            }
        }

        let name = exerciseName.lowercased().replacingOccurrences(of: "ё", with: "е")

        // Приседания / ноги
        if name.contains("присед") || name.contains("выпад") || name.contains("жим ног") ||
            name.contains("разгибание ног") || name.contains("разгибания ног") || name.contains("квадрицепс") ||
            name.contains("болгар") || name.contains("гакк") {
            return ([.quads], [.glutes, .hamstrings])
        }
        if name.contains("румын") || name.contains("сгибание ног") || name.contains("сгибания ног") ||
            name.contains("мертв") || name.contains("гуд морнинг") || name.contains("бицепс бедр") {
            return ([.hamstrings], [.glutes, .back])
        }
        if name.contains("ягодиц") || name.contains("мостик") || name.contains("отведени") {
            return ([.glutes], [.hamstrings])
        }
        if name.contains("икр") || name.contains("носк") || name.contains("голен") {
            return ([.calves], [])
        }
        // Пресс
        if name.contains("пресс") || name.contains("планк") || name.contains("скручив") ||
            name.contains("подъем ног") || name.contains("ролик") {
            return ([.abs], [])
        }
        // Становая тяга
        if name.contains("станов") {
            return ([.back, .hamstrings], [.glutes, .forearms])
        }
        // Плечи
        if name.contains("стоя") && name.contains("жим") || name.contains("армейск") ||
            name.contains("мах") || name.contains("дельт") || name.contains("плеч") ||
            name.contains("протяжк") || name.contains("жим сидя") || name.contains("арнольд") {
            return ([.shoulders], [.triceps])
        }
        // Руки
        if name.contains("бицепс") || name.contains("молот") || name.contains("ez") && name.contains("сгиб") ||
            name.contains("сгибания на") || name.contains("концентриров") {
            return ([.biceps], [.forearms])
        }
        if name.contains("предплеч") || name.contains("кист") {
            return ([.forearms], [])
        }
        if name.contains("трицепс") || name.contains("француз") || name.contains("узким хват") ||
            name.contains("брус") || name.contains("разгибан") && (name.contains("блок") || name.contains("канат") || name.contains("рук")) {
            return ([.triceps], [.chest, .shoulders])
        }
        // Спина
        if name.contains("тяг") || name.contains("подтягив") || name.contains("широч") ||
            name.contains("гиперэкстенз") || name.contains("спин") || name.contains("пулловер") ||
            name.contains("шраг") || name.contains("трапец") {
            return ([.back], [.biceps, .forearms])
        }
        // Грудь
        if name.contains("жим") || name.contains("груд") || name.contains("отжиман") ||
            name.contains("кроссовер") || name.contains("разведен") || name.contains("разводк") ||
            name.contains("бабочк") || name.contains("пекторал") {
            return ([.chest], [.triceps, .shoulders])
        }

        return ([], [])
    }

    /// Суммарные основные и вторичные зоны для списка упражнений (превью и Stories 2.0).
    static func workedRegions(for exerciseNames: [String], custom: [LibraryExercise] = []) -> (primary: Set<BodyRegion>, secondary: Set<BodyRegion>) {
        var primary = Set<BodyRegion>()
        var secondary = Set<BodyRegion>()
        for name in exerciseNames {
            let mapped = regions(for: name, custom: custom)
            primary.formUnion(mapped.primary)
            secondary.formUnion(mapped.secondary)
        }
        secondary.subtract(primary)
        return (primary, secondary)
    }

    /// Расчёт восстановления всех мышечных групп и общего индекса готовности дня.
    static func snapshot(
        for profile: ProgramProfile,
        now: Date = Date(),
        calendar: Calendar = WeeklyStatsBuilder.calendar,
        checkinOverride: ReadinessMood?? = nil
    ) -> BodyRecoverySnapshot {
        let custom = profile.customExercises
        let nameMap = PersonalRecords.names(for: profile)
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86_400)

        var weeklySets: [BodyRegion: Double] = [:]
        var fatigue: [BodyRegion: Double] = [:]
        var minHours: [BodyRegion: Double] = [:]
        var recentNames: [BodyRegion: [String]] = [:]

        // Последняя запись по каждому дню за 7 суток.
        var recentDays: [String: CompletionRecord] = [:]
        for record in profile.completionLog where record.date >= sevenDaysAgo && record.date <= now.addingTimeInterval(3600) {
            if let existing = recentDays[record.key], existing.date >= record.date { continue }
            recentDays[record.key] = record
        }

        // Подходы, сгруппированные по ключу дня и имени упражнения.
        var setsByDayAndName: [String: [String: Int]] = [:]
        for (key, entry) in profile.setLog where entry.reps > 0 {
            let parts = key.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count >= 3 else { continue }
            let dayKey = String(parts[0])
            guard recentDays[dayKey] != nil else { continue }
            let rawID = String(parts[1])
            let resolved = nameMap[rawID] ?? rawID
            setsByDayAndName[dayKey, default: [:]][resolved, default: 0] += 1
        }

        let sortedDays = recentDays.values.sorted { $0.date > $1.date }
        for record in sortedDays {
            let hoursAgo = max(0.5, now.timeIntervalSince(record.date) / 3600.0)
            let effortMultiplier = effortFactor(record.effort)
            var dayExercises = setsByDayAndName[record.key] ?? [:]
            if dayExercises.isEmpty, let day = profile.dayPlan(week: record.week, day: record.day) {
                for ex in profile.exercises(day: day, benchSession: record.benchSession, week: record.week) {
                    dayExercises[ex.name, default: 0] += max(ex.sets, 1)
                }
            }

            for (exerciseName, count) in dayExercises where count > 0 {
                let mapped = regions(for: exerciseName, custom: custom)
                let setWeight = Double(count)

                for region in mapped.primary {
                    weeklySets[region, default: 0] += setWeight
                    let prev = minHours[region] ?? .infinity
                    if hoursAgo < prev { minHours[region] = hoursAgo }
                    if recentNames[region, default: []].count < 3 && !recentNames[region, default: []].contains(exerciseName) {
                        recentNames[region, default: []].append(exerciseName)
                    }
                    if hoursAgo <= 96 {
                        let decay = max(0, 1.0 - (hoursAgo / (region.recoveryHours * 1.15)))
                        let stress = min(1.0, setWeight / (region.isLarge ? 7.5 : 5.5))
                        fatigue[region, default: 0] += stress * effortMultiplier * decay * 78.0
                    }
                }

                for region in mapped.secondary {
                    weeklySets[region, default: 0] += setWeight * 0.45
                    let prev = minHours[region] ?? .infinity
                    if hoursAgo < prev { minHours[region] = hoursAgo }
                    if hoursAgo <= 96 {
                        let decay = max(0, 1.0 - (hoursAgo / (region.recoveryHours * 0.95)))
                        let stress = min(0.75, (setWeight * 0.45) / (region.isLarge ? 7.5 : 5.5))
                        fatigue[region, default: 0] += stress * effortMultiplier * decay * 65.0
                    }
                }
            }
        }

        // Целевые мышцы ближайшей запланированной тренировки.
        let schedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: now, calendar: calendar)
        let todayNames = schedule.focus.map { profile.exercises(for: $0).map(\.name) } ?? []
        let todayWorked = workedRegions(for: todayNames, custom: custom)

        var states: [BodyRegion: MuscleRecoveryState] = [:]
        for region in BodyRegion.allCases {
            let recovery = max(15, min(100, Int((100.0 - (fatigue[region] ?? 0)).rounded())))
            states[region] = MuscleRecoveryState(
                region: region,
                recoveryPercent: recovery,
                weeklySets: weeklySets[region] ?? 0,
                hoursSinceLastWork: minHours[region],
                recentExercises: recentNames[region] ?? [],
                inTodayPlan: todayWorked.primary.contains(region) || todayWorked.secondary.contains(region)
            )
        }

        // Индекс готовности дня: среднее по целевым мышцам сегодняшней тренировки
        // (или по крупным группам в день отдыха) + поправка по чек-ину дня.
        let mood: ReadinessMood?
        if let checkinOverride {
            mood = checkinOverride
        } else {
            mood = ReadinessMood.today(now: now)
        }

        let weightedRegions: [BodyRegion] = todayWorked.primary.isEmpty
            ? BodyRegion.allCases.filter(\.isLarge)
            : Array(todayWorked.primary)
        let avgRecovery = weightedRegions.isEmpty
            ? 100.0
            : Double(weightedRegions.reduce(0) { $0 + (states[$1]?.recoveryPercent ?? 100) }) / Double(weightedRegions.count)

        let rawScore = Int((avgRecovery * 0.85 + 15.0).rounded()) + (mood?.readinessDelta ?? 0)
        let readiness = max(20, min(100, rawScore))

        return BodyRecoverySnapshot(
            muscles: states,
            readinessScore: readiness,
            todayPrimary: todayWorked.primary,
            todaySecondary: todayWorked.secondary,
            checkin: mood
        )
    }

    private static func effortFactor(_ raw: String?) -> Double {
        guard let raw = raw?.lowercased(), !raw.isEmpty else { return 1.0 }
        // Запись вида «3/10» хранит оценку до слеша; собирать все цифры подряд
        // нельзя — «3/10» превращалось в 310 и всегда давало максимальную усталость.
        if let score = CycleFinish.minimumReps(raw) {
            if score >= 8 { return 1.22 }
            if score <= 4 { return 0.78 }
            return 1.0
        }
        if raw.contains("тяжел") || raw.contains("отказ") || raw.contains("макс") { return 1.22 }
        if raw.contains("легк") || raw.contains("лёгк") || raw.contains("разгруз") { return 0.78 }
        return 1.0
    }

    // MARK: - Связка с заменой упражнений и подбором на свежие мышцы

    struct ExerciseReadiness: Equatable, Sendable {
        let region: BodyRegion
        let recoveryPercent: Int
    }

    /// Порядок приоритета при подборе тренировки на свежие мышцы.
    private static let freshCandidatesOrder: [BodyRegion] = [
        .chest, .back, .quads, .shoulders, .hamstrings, .glutes, .biceps, .triceps, .abs, .calves
    ]

    /// Самая уставшая из задействованных упражнением мышц («узкое место»).
    static func exerciseReadiness(
        for name: String,
        in snapshot: BodyRecoverySnapshot,
        custom: [LibraryExercise] = []
    ) -> ExerciseReadiness? {
        let mapped = regions(for: name, custom: custom)
        let target = mapped.primary.isEmpty ? mapped.secondary : mapped.primary
        guard !target.isEmpty else { return nil }
        return target
            .map { ExerciseReadiness(region: $0, recoveryPercent: snapshot.state(for: $0).recoveryPercent) }
            .min(by: { $0.recoveryPercent < $1.recoveryPercent })
    }

    /// Топ самых восстановленных групп мышц.
    static func freshRegions(
        in snapshot: BodyRecoverySnapshot,
        limit: Int = 3
    ) -> [MuscleRecoveryState] {
        guard limit > 0 else { return [] }
        return freshCandidatesOrder
            .map { snapshot.state(for: $0) }
            .sorted { a, b in
                if a.recoveryPercent != b.recoveryPercent { return a.recoveryPercent > b.recoveryPercent }
                if abs(a.weeklySets - b.weeklySets) > 0.01 { return a.weeklySets < b.weeklySets }
                if a.region.isLarge != b.region.isLarge { return a.region.isLarge }
                return a.region.title < b.region.title
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Короткая строка свежих мышц: «Спина 100% · Плечи 95% · Бицепс 92%».
    static func freshSummary(in snapshot: BodyRecoverySnapshot, limit: Int = 3) -> String {
        freshRegions(in: snapshot, limit: limit)
            .map { "\(L($0.region.title)) \($0.recoveryPercent)%" }
            .joined(separator: " · ")
    }

    /// Альтернативы для замены на свежие группы мышц (отличные от текущей).
    static func freshSwapSuggestions(
        excluding currentName: String,
        in snapshot: BodyRecoverySnapshot,
        profile: ProgramProfile,
        week: Int,
        day: Int,
        limit: Int = 3
    ) -> [ExerciseSwap.Suggestion] {
        guard limit > 0 else { return [] }
        let custom = profile.customExercises
        let currentKey = ExerciseLibrary.normalized(currentName)
        let excludedPrimary = Set(regions(for: currentName, custom: custom).primary)
        let fresh = freshRegions(in: snapshot, limit: 6)
            .filter { $0.recoveryPercent >= 80 && !excludedPrimary.contains($0.region) }
        guard !fresh.isEmpty else { return [] }

        let all = ExerciseLibrary.all(custom: custom)
        let loggedSet = Set(profile.loggedExerciseNames.map { ExerciseLibrary.normalized($0) })
        var picked: [ExerciseSwap.Suggestion] = []
        var seenKeys = Set<String>([currentKey])

        for state in fresh {
            if picked.count >= limit { break }
            let candidates = all.filter {
                $0.group.lowercased() == state.region.rawValue && !seenKeys.contains(ExerciseLibrary.normalized($0.name))
            }
            let sorted = candidates.sorted { a, b in
                let aHist = loggedSet.contains(ExerciseLibrary.normalized(a.name))
                let bHist = loggedSet.contains(ExerciseLibrary.normalized(b.name))
                if aHist != bHist { return aHist }
                return a.name < b.name
            }
            guard let chosen = sorted.first else { continue }
            seenKeys.insert(ExerciseLibrary.normalized(chosen.name))
            picked.append(ExerciseSwap.suggestion(
                named: chosen.name,
                currentName: currentName,
                currentWeight: 0,
                profile: profile,
                week: week,
                day: day
            ))
        }
        return picked
    }

    /// Автоподбор тренировки на 2–3 самые свежие группы мышц (5–6 упражнений).
    static func freshWorkoutTemplate(
        for profile: ProgramProfile,
        snapshot: BodyRecoverySnapshot
    ) -> WorkoutTemplate {
        let custom = profile.customExercises
        let all = ExerciseLibrary.all(custom: custom)
        let loggedSet = Set(profile.loggedExerciseNames.map { ExerciseLibrary.normalized($0) })
        let top = freshRegions(in: snapshot, limit: 3)
        var usedKeys = Set<String>()
        var exercises: [TemplateExercise] = []

        for (idx, state) in top.enumerated() {
            let quota = idx < 2 ? 2 : 1
            let candidates = all
                .filter { $0.group.lowercased() == state.region.rawValue }
                .sorted { a, b in
                    let aHist = loggedSet.contains(ExerciseLibrary.normalized(a.name))
                    let bHist = loggedSet.contains(ExerciseLibrary.normalized(b.name))
                    if aHist != bHist { return aHist }
                    return a.name < b.name
                }
            var added = 0
            for item in candidates {
                if added >= quota { break }
                let key = ExerciseLibrary.normalized(item.name)
                if !usedKeys.insert(key).inserted { continue }
                let reps = state.region.isLarge ? 10 : 12
                let rest = state.region.isLarge ? 120 : 90
                exercises.append(TemplateExercise(
                    name: item.name,
                    restSeconds: rest,
                    sets: Array(repeating: TemplateSet(weight: 0, reps: reps), count: 3)
                ))
                added += 1
            }
        }

        // Если библиотека в тестах или на устройстве не дала 5 упражнений — дополняем базовыми.
        if exercises.isEmpty {
            let fallbacks: [(BodyRegion, String)] = [
                (.back, "Тяга верхнего блока"),
                (.back, "Тяга горизонтального блока"),
                (.chest, "Жим гантелей лёжа"),
                (.chest, "Жим в тренажёре от груди"),
                (.shoulders, "Махи в стороны"),
                (.quads, "Жим ногами"),
                (.hamstrings, "Румынская тяга"),
                (.glutes, "Ягодичный мост со штангой"),
                (.biceps, "Сгибание рук с гантелями"),
                (.triceps, "Разгибание рук на блоке"),
                (.abs, "Подъём ног в висе"),
                (.calves, "Подъёмы на носки стоя")
            ]
            for state in top {
                let matches = fallbacks.filter { $0.0 == state.region }.prefix(2)
                for (_, name) in matches {
                    let reps = state.region.isLarge ? 10 : 12
                    let rest = state.region.isLarge ? 120 : 90
                    exercises.append(TemplateExercise(
                        name: name,
                        restSeconds: rest,
                        sets: Array(repeating: TemplateSet(weight: 0, reps: reps), count: 3)
                    ))
                }
            }
        }

        let title: String
        if top.count >= 2 {
            title = "Свежие: \(top[0].region.title) и \(top[1].region.title.lowercased())"
        } else if let first = top.first {
            title = "Свежие: \(first.region.title)"
        } else {
            title = "Тренировка на свежие мышцы"
        }
        return WorkoutTemplate(name: title, exercises: exercises)
    }
}
