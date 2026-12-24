import Foundation
import Observation
import Security

/// Дневник питания открытого профиля.
///
/// Каждый профиль — свой файл в Application Support, а не поле в базе профилей:
/// вкладка «Питание» пока тестовая, и если её уберут, прошлая версия приложения
/// откроет базу как ни в чём не бывало.
@Observable
@MainActor
final class NutritionStore {
    static let shared = NutritionStore()

    private(set) var profileID: UUID?
    private(set) var data = NutritionData()
    var storageError: String?
    private(set) var readFailed = false
    private let directory: URL

    /// Записи по дням. Экран спрашивает день по многу раз за перерисовку —
    /// раскладываем дневник один раз на изменение, а не на каждый вопрос.
    @ObservationIgnored private var dayIndex: [Date: [FoodEntry]] = [:]
    @ObservationIgnored private var indexStale = true
    @ObservationIgnored private var indexTimeZone: TimeZone?

    /// Напоминания о добавках ставит только настоящий дневник, а не тестовый.
    @ObservationIgnored private let schedulesReminders: Bool

    init(directory: URL = NutritionStore.defaultDirectory) {
        self.directory = directory
        schedulesReminders = directory == NutritionStore.defaultDirectory
    }

    nonisolated static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Nutrition", isDirectory: true)
    }

    /// Профиль сменился — читаем его файл. Тот же профиль второй раз не перечитываем.
    func open(_ profileID: UUID) {
        guard self.profileID != profileID || readFailed else { return }
        if self.profileID != profileID { data = NutritionData() }
        self.profileID = profileID
        reload()
    }

    /// После восстановления из копии файл мог смениться под открытым профилем.
    func reload() {
        guard let profileID else { return }
        do {
            data = try Self.readDiary(profileID, in: directory) ?? NutritionData()
            readFailed = false
            storageError = nil
        } catch {
            readFailed = true
            storageError = "Не удалось прочитать дневник питания"
        }
        indexStale = true
        rescheduleReminders()
    }

    // MARK: Записи

    /// Записи одного дня по порядку — то же, что `LimarMethod.entries`, но без
    /// прохода по всему дневнику.
    func entries(on day: Date, calendar: Calendar = .current) -> [FoodEntry] {
        // Читаем дневник здесь же: экран, спросивший день, следит за его изменениями.
        let all = data.entries
        if indexStale || indexTimeZone != calendar.timeZone {
            dayIndex = Dictionary(grouping: all) { calendar.startOfDay(for: $0.date) }
                .mapValues { $0.sorted { $0.date < $1.date } }
            indexTimeZone = calendar.timeZone
            indexStale = false
        }
        return dayIndex[calendar.startOfDay(for: day)] ?? []
    }

    @discardableResult
    func add(_ entries: [FoodEntry]) -> Bool {
        guard !entries.isEmpty else { return true }
        return save { $0.entries.append(contentsOf: entries) }
    }

    @discardableResult
    func update(_ entry: FoodEntry) -> Bool {
        guard let index = data.entries.firstIndex(where: { $0.id == entry.id }) else { return false }
        return save { $0.entries[index] = entry }
    }

    @discardableResult
    func remove(_ entry: FoodEntry) -> Bool {
        save { $0.entries.removeAll { $0.id == entry.id } }
    }

    /// Недавние продукты без повторов по названию — добавить ещё раз в одно касание.
    func recentFoods(limit: Int = 12) -> [FoodEntry] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var result: [FoodEntry] = []
        for entry in data.entries.sorted(by: { $0.date > $1.date }) {
            let key = entry.name.lowercased().trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(entry)
            if result.count == limit { break }
        }
        return result
    }

    // MARK: Метод

    /// Новая неделя наблюдения с сегодняшнего дня. Записи еды остаются.
    func startObservation(on day: Date = Date(), calendar: Calendar = .current) {
        save { $0.plan = NutritionPlan(observationStart: calendar.startOfDay(for: day)) }
    }

    func choose(_ goal: NutritionGoal, maintenance: Nutrients, today: Date = Date(), calendar: Calendar = .current) {
        guard var plan = data.plan else { return }
        let start = calendar.startOfDay(for: today)
        let norm = LimarMethod.startingNorm(for: goal, maintenance: maintenance)
        plan.maintenance = maintenance
        plan.goal = goal
        plan.target = norm
        plan.stepStart = start
        plan.history.append(NormChange(date: start, norm: norm, note: goal.title))
        save { $0.plan = plan }
    }

    /// Быстрый старт без недели наблюдения — если человек уже знает свою норму калорий.
    /// Дальше недельные проверки по методу Лимара работают как обычно.
    nonisolated static func balancedNorm(kcal: Double, weightKg: Double?) -> Nutrients {
        let clampedKcal = max(1000, min(8000, kcal))
        let protein: Double
        let fat: Double
        if let w = weightKg, w > 30, w < 220 {
            protein = min(max(w * 1.8, clampedKcal * 0.18 / 4), clampedKcal * 0.35 / 4)
            fat = min(max(w * 0.9, clampedKcal * 0.18 / 9), clampedKcal * 0.35 / 9)
        } else {
            protein = clampedKcal * 0.25 / 4
            fat = clampedKcal * 0.25 / 9
        }
        let carbs = max(0, (clampedKcal - protein * 4 - fat * 9) / 4)
        return Nutrients(kcal: clampedKcal, protein: protein, fat: fat, carbs: carbs).rounded
    }

    func setManualGoal(_ goal: NutritionGoal, kcal: Double, weightKg: Double?, today: Date = Date(), calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: today)
        let norm = Self.balancedNorm(kcal: kcal, weightKg: weightKg)
        var plan = data.plan ?? NutritionPlan(observationStart: start)
        plan.maintenance = norm
        plan.goal = goal
        plan.target = norm
        plan.stepStart = start
        plan.history.append(NormChange(date: start, norm: norm, note: "Своя норма · \(goal.title)"))
        save { $0.plan = plan }
    }

    /// Новая норма после недельной проверки — или прежняя ещё на неделю.
    func apply(_ norm: Nutrients, note: String, today: Date = Date(), calendar: Calendar = .current) {
        guard var plan = data.plan else { return }
        let start = calendar.startOfDay(for: today)
        plan.target = norm
        plan.stepStart = start
        plan.history.append(NormChange(date: start, norm: norm, note: note))
        save { $0.plan = plan }
    }

    func resetPlan() {
        save { $0.plan = nil }
    }

    // MARK: Добавки

    var supplements: SupplementData { data.supplements ?? SupplementData() }

    /// Новая добавка или правка старой.
    @discardableResult
    func saveSupplement(_ item: Supplement) -> Bool {
        var next = supplements
        if let index = next.items.firstIndex(where: { $0.id == item.id }) {
            next.items[index] = item
        } else {
            next.items.append(item)
        }
        return setSupplements(next)
    }

    /// Добавка уходит вместе со своими отметками.
    @discardableResult
    func deleteSupplement(_ item: Supplement) -> Bool {
        var next = supplements
        next.items.removeAll { $0.id == item.id }
        next.taken.removeAll { $0.supplementID == item.id }
        return setSupplements(next)
    }

    /// «Выпил» — или снять отметку, если нажал по ошибке.
    func toggleSupplement(_ item: Supplement, on day: Date, now: Date = Date(), calendar: Calendar = .current) {
        var next = supplements
        SupplementTracker.toggle(item, on: day, in: &next, now: now, calendar: calendar)
        setSupplements(SupplementTracker.pruned(next, now: now, calendar: calendar))
    }

    @discardableResult
    private func setSupplements(_ next: SupplementData) -> Bool {
        guard save({ $0.supplements = next.items.isEmpty && next.taken.isEmpty ? nil : next }) else { return false }
        rescheduleReminders()
        return true
    }

    /// Напоминания — по добавкам открытого профиля. Выпил всё до времени
    /// напоминания — сегодня оно уже не придёт.
    func rescheduleReminders() {
        guard schedulesReminders else { return }
        SupplementReminders.reschedule(supplements)
    }

    // MARK: Файлы

    @discardableResult
    private func save(_ change: (inout NutritionData) -> Void) -> Bool {
        guard let profileID, !readFailed else {
            storageError = "Не удалось прочитать дневник питания"
            return false
        }
        var next = data
        change(&next)
        do {
            try Self.write(next, for: profileID, in: directory)
            storageError = nil
            data = next
            indexStale = true
            return true
        } catch {
            storageError = "Не удалось сохранить дневник питания"
            return false
        }
    }

    nonisolated static func fileURL(_ profileID: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent(profileID.uuidString + ".json")
    }

    nonisolated static func read(_ profileID: UUID, in directory: URL = defaultDirectory) -> NutritionData? {
        try? readDiary(profileID, in: directory)
    }

    nonisolated static func readDiary(_ profileID: UUID, in directory: URL = defaultDirectory) throws -> NutritionData? {
        do {
            let bytes = try Data(contentsOf: fileURL(profileID, in: directory))
            return try JSONDecoder().decode(NutritionData.self, from: bytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    nonisolated static func write(_ data: NutritionData, for profileID: UUID, in directory: URL = defaultDirectory) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bytes = try JSONEncoder().encode(data)
        try bytes.write(to: fileURL(profileID, in: directory), options: .atomic)
    }

    nonisolated static func delete(_ profileID: UUID, in directory: URL = defaultDirectory) {
        try? FileManager.default.removeItem(at: fileURL(profileID, in: directory))
    }
}

// MARK: - Ключ Google

/// Свой ключ Google AI у каждого — в связке ключей, как код входа в ленту.
/// В коде приложения и в репозитории ключей нет.
enum GeminiKeychain {
    private static let service = "com.texasprogram.app.gemini"
    private static let account = "api-key"

    private static func raw(_ slot: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: slot,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    static var mode: String {
        get { UserDefaults.standard.string(forKey: "ai_provider") ?? (raw(account) == nil ? "strain" : "google") }
        set { UserDefaults.standard.set(newValue, forKey: "ai_provider") }
    }
    static func savedKey() -> String? { raw(mode == "rusapix" ? "api-key-rusapix" : account) }
    static func load() -> String? {
        switch mode {
        case "strain": return "strain-default"
        case "google": return raw(account)
        case "rusapix": return raw("api-key-rusapix").map { "rusapix:" + $0 }
        default: return nil
        }
    }
    static func save(_ key: String?) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: mode == "rusapix" ? "api-key-rusapix" : account
        ]
        SecItemDelete(base as CFDictionary)
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty,
              let data = key.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
