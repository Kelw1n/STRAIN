import Foundation

// MARK: - Библиотека упражнений

/// Упражнение библиотеки: из общего файла приложения или своё.
/// Файл библиотеки один на iOS и Android — `exercise-library.json`.
struct LibraryExercise: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    /// Группа мышц — ключ из `ExerciseLibrary.groups`.
    var group: String
    var secondary: [String] = []
    /// Инвентарь — ключ из `ExerciseLibrary.equipment`.
    var equipment: String
    var steps: [String] = []

    /// Свои упражнения — с приставкой, чтобы не спутать с библиотечными.
    static let customPrefix = "my-"
    var isCustom: Bool { id.hasPrefix(Self.customPrefix) }

    static func custom(name: String, group: String, equipment: String) -> LibraryExercise {
        LibraryExercise(id: customPrefix + UUID().uuidString, name: name, group: group, equipment: equipment)
    }

    init(id: String, name: String, group: String, secondary: [String] = [], equipment: String, steps: [String] = []) {
        self.id = id
        self.name = name
        self.group = group
        self.secondary = secondary
        self.equipment = equipment
        self.steps = steps
    }

    /// В копии с Android и в старых своих упражнениях полей может не быть.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        group = try values.decodeIfPresent(String.self, forKey: .group) ?? "other"
        secondary = try values.decodeIfPresent([String].self, forKey: .secondary) ?? []
        equipment = try values.decodeIfPresent(String.self, forKey: .equipment) ?? "other"
        steps = try values.decodeIfPresent([String].self, forKey: .steps) ?? []
    }
}

enum ExerciseLibrary {
    struct Option: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let title: String
    }

    struct Guide: Decodable, Sendable {
        let movement: String
        let level: String
        let description: String
    }

    static func guide(_ id: String) -> Guide? { file.guides?[id] }

    private struct File: Decodable {
        let guides: [String: Guide]?
        let groups: [Option]
        let equipment: [Option]
        let exercises: [LibraryExercise]
    }

    private static let file: File = {
        guard let url = Bundle.main.url(forResource: "exercise-library", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data)
        else { return File(guides: nil, groups: [], equipment: [], exercises: []) }
        return file
    }()

    static var groups: [Option] { file.groups }
    static var equipment: [Option] { file.equipment }
    static var builtIn: [LibraryExercise] { file.exercises }

    private static let groupTitles = Dictionary(uniqueKeysWithValues: file.groups.map { ($0.id, $0.title) })
    private static let equipmentTitles = Dictionary(uniqueKeysWithValues: file.equipment.map { ($0.id, $0.title) })
    private static let byName: [String: LibraryExercise] = Dictionary(
        file.exercises.map { (normalized($0.name), $0) }, uniquingKeysWith: { first, _ in first }
    )

    static func groupTitle(_ id: String) -> String { groupTitles[id] ?? "Другое" }
    static func equipmentTitle(_ id: String) -> String { equipmentTitles[id] ?? "Другое" }

    static func normalized(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "ё", with: "е").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Библиотека вместе со своими: свои — первыми, они нужнее.
    static func all(custom: [LibraryExercise]) -> [LibraryExercise] { custom + builtIn }

    /// Упражнение по названию — для «i» у упражнений программы и шаблонов.
    private static let detailAliases: [String: String] = [
        "жим на наклонной": "Жим штанги на наклонной",
        "жим на наклонной скамье": "Жим штанги на наклонной",
        "жим штанги на наклонной скамье": "Жим штанги на наклонной",
        "жим лежа в наклоне": "Жим штанги на наклонной",
        "жим в наклоне": "Жим штанги на наклонной",
        "жим штанги в наклоне": "Жим штанги на наклонной",
        "наклонный жим": "Жим штанги на наклонной",
        "наклонный жим штанги": "Жим штанги на наклонной",
        "жим под углом": "Жим штанги на наклонной",
        "жим гантелей в наклоне": "Жим гантелей на наклонной",
        "наклонный жим гантелей": "Жим гантелей на наклонной",
        "жим лежа": "Жим штанги лёжа",
        "жим классический": "Жим штанги лёжа",
        "жим гантелей": "Жим гантелей лёжа",
        "жим в тренажере": "Жим от груди в тренажёре",
        "жим в хаммере": "Жим от груди в тренажёре",
        "жим в смите": "Жим лёжа в Смите",
        "жим узким": "Жим лёжа узким хватом",
        "жим узким хватом": "Жим лёжа узким хватом",
        "жим на плечи": "Жим гантелей сидя",
        "жим гантелей на плечи": "Жим гантелей сидя",
        "армейский жим": "Жим штанги стоя",
        "присед": "Приседания со штангой",
        "присед классический": "Приседания со штангой",
        "приседания": "Приседания со штангой",
        "присед в смите": "Приседания в Смите",
        "гакк": "Гакк-приседания",
        "гакк присед": "Гакк-приседания",
        "гакк-присед": "Гакк-приседания",
        "фронтальный присед": "Фронтальные приседания",
        "тяга в наклоне": "Тяга штанги в наклоне",
        "тяга штанги": "Тяга штанги в наклоне",
        "тяга гантели": "Тяга гантели в наклоне",
        "тяга": "Становая тяга",
        "румынка": "Румынская тяга",
        "румынская": "Румынская тяга",
        "мертвая тяга": "Румынская тяга",
        "махи": "Махи гантелями в стороны",
        "махи гантелями": "Махи гантелями в стороны",
        "махи с гантелями": "Махи гантелями в стороны",
        "махи на плечи": "Махи гантелями в стороны",
        "махи на дельты": "Махи гантелями в стороны",
        "махи в стороны": "Махи гантелями в стороны",
        "махи в сторону": "Махи гантелями в стороны",
        "махи вбок": "Махи гантелями в стороны",
        "махи на блоке": "Махи в сторону на блоке",
        "махи в блоке": "Махи в сторону на блоке",
        "махи перед собой": "Подъём гантелей перед собой",
        "подъем перед собой": "Подъём гантелей перед собой",
        "махи на заднюю дельту": "Разведение гантелей в наклоне",
        "задняя дельта": "Разведение гантелей в наклоне",
        "разводка": "Разведение гантелей лёжа",
        "разводка гантелей": "Разведение гантелей лёжа",
        "разводка лежа": "Разведение гантелей лёжа",
        "разведение лежа": "Разведение гантелей лёжа",
        "разведения лежа": "Разведение гантелей лёжа",
        "разводка на наклонной": "Разведение гантелей на наклонной",
        "бабочка": "Сведение в тренажёре (бабочка)",
        "пек дек": "Сведение в тренажёре (бабочка)",
        "сведение в бабочке": "Сведение в тренажёре (бабочка)",
        "кроссовер": "Сведение в кроссовере",
        "сведения в кроссовере": "Сведение в кроссовере",
        "пуловер": "Пуловер с гантелью лёжа",
        "пуловер с гантелью": "Пуловер с гантелью лёжа",
        "пуловер в блоке": "Пуловер на верхнем блоке прямыми руками",
        "присед с гирей": "Гоблет-приседания",
        "молитва": "Скручивания на блоке стоя на коленях",
        "молитва в блоке": "Скручивания на блоке стоя на коленях",
        "жим гантелей на наклонной скамье (30°)": "Жим гантелей на наклонной",
        "верхний блок": "Тяга верхнего блока",
        "тяга блока": "Тяга верхнего блока",
        "вертикальная тяга": "Тяга верхнего блока",
        "верхняя тяга": "Тяга верхнего блока",
        "тяга сверху": "Тяга верхнего блока",
        "горизонтальная тяга": "Тяга горизонтального блока",
        "тяга нижнего блока": "Тяга горизонтального блока",
        "тяга к поясу": "Тяга горизонтального блока",
        "тяга блока к поясу": "Тяга горизонтального блока",
        "тяга блока сидя": "Тяга горизонтального блока",
        "тяга к лицу": "Тяга каната к лицу",
        "фейспул": "Тяга каната к лицу",
        "фейс пул": "Тяга каната к лицу",
        "тяга к подбородку": "Тяга штанги к подбородку",
        "турник": "Подтягивания",
        "брусья": "Отжимания на брусьях",
        "скручивания лежа на полу": "Скручивания",
        "становая тяга с плинтов (ниже колена)": "Тяга с плинтов",
        "тяга верхнего блока узким/широким хватом": "Тяга верхнего блока",
        "вертикальная тяга в хамере": "Верхняя тяга в рычажном тренажёре",
        "горизонтальная тяга блока узким/широким хватом": "Тяга горизонтального блока",
        "разведение гантели на горизонтальной скамье на грудь u": "Разведение гантелей лёжа",
        "вертикальная тяга нейтральным средне-широким хватом": "Тяга верхнего блока",
        "разгибание на трицепс с удобной рукояткой в блоке u": "Разгибания на верхнем блоке",
        "жим стоя": "Жим штанги стоя",
        "жим": "Жим штанги лёжа",
        "присед со штангой": "Приседания со штангой",
        "становая": "Становая тяга",
        "жим штанги лежа на наклонной скамье": "Жим штанги на наклонной",
        "жим лежа на наклонной скамье": "Жим штанги на наклонной",
        "жим гантелей на наклонной скамье": "Жим гантелей на наклонной",
        "жим в тренажере от груди": "Жим от груди в тренажёре",
        "пуловер на блоке": "Пуловер на верхнем блоке прямыми руками",
        "тяга в тренажере хаммер": "Тяга в тренажёре сидя",
        "разгибание ног": "Разгибания ног в тренажёре",
        "разгибания ног": "Разгибания ног в тренажёре",
        "разгибание голени": "Разгибания ног в тренажёре",
        "сгибание ног": "Сгибание ног лёжа",
        "сгибания ног": "Сгибание ног лёжа",
        "сгибание голени": "Сгибание ног лёжа",
        "ягодичный мост": "Ягодичный мост со штангой",
        "хип траст": "Ягодичный мост со штангой",
        "разведение ног": "Разведение ног в тренажёре",
        "сведение ног": "Сведение ног в тренажёре",
        "отведение ноги": "Отведение ноги назад на блоке",
        "выпады": "Выпады с гантелями",
        "болгарские": "Болгарские выпады",
        "зашагивания": "Зашагивания на тумбу",
        "махи в кроссовере": "Махи в сторону на блоке",
        "махи в наклоне": "Разведение гантелей в наклоне",
        "бицепс": "Подъём штанги на бицепс",
        "подъем на бицепс": "Подъём штанги на бицепс",
        "сгибание на бицепс": "Подъём штанги на бицепс",
        "сгибания на бицепс": "Подъём штанги на бицепс",
        "бицепс со штангой": "Подъём штанги на бицепс",
        "бицепс с гантелями": "Подъём гантелей на бицепс",
        "сгибание рук со штангой": "Подъём штанги на бицепс",
        "сгибание рук с гантелями": "Подъём гантелей на бицепс",
        "сгибание рук на скамье скотта": "Сгибания на скамье Скотта",
        "скотт": "Сгибания на скамье Скотта",
        "скамья скотта": "Сгибания на скамье Скотта",
        "сгибание рук на блоке": "Сгибания на нижнем блоке",
        "молотки": "Молотки с гантелями",
        "молоток": "Молотки с гантелями",
        "трицепс": "Разгибания на верхнем блоке",
        "трицепс в блоке": "Разгибания на верхнем блоке",
        "трицепс на блоке": "Разгибания на верхнем блоке",
        "разгибание на трицепс": "Разгибания на верхнем блоке",
        "разгибания на трицепс": "Разгибания на верхнем блоке",
        "разгибание рук на блоке": "Разгибания на верхнем блоке",
        "разгибание с канатом": "Разгибания на блоке с канатом",
        "разгибания с канатом": "Разгибания на блоке с канатом",
        "французский жим": "Французский жим лёжа",
        "разгибание рук из-за головы": "Разгибания из-за головы на блоке",
        "икры": "Подъём на носки стоя",
        "икры стоя": "Подъём на носки стоя",
        "икры сидя": "Подъём на носки сидя",
        "подъем на носки": "Подъём на носки стоя",
        "подъемы на носки": "Подъём на носки стоя",
        "подъемы на носки стоя": "Подъём на носки стоя",
        "подъемы на носки сидя": "Подъём на носки сидя",
        "носки в жиме ногами": "Подъём на носки в жиме ногами",
        "гиперэкстензии": "Гиперэкстензия",
        "пресс": "Скручивания",
        "скручивания на блоке": "Скручивания на блоке стоя на коленях",
        "подъем ног": "Подъём ног в висе",
        "ролик": "Ролик для пресса",
        "колесо для пресса": "Ролик для пресса",
        "шраги": "Шраги с гантелями",
        "предплечья": "Сгибания запястий со штангой"
    ]

    // Убираем только пометки программ. В своих названиях « · » может разделять разные варианты.
    private static let programSuffixes: Set<String> = ["добивка", "негатив", "тест", "рекорд", "тест 1пм", "тест на время", "плотность"]

    private static let primaryRoots: Set<String> = [
        "жим", "тяг", "присед", "мах", "разведен", "сведен", "отведен", "сгибан", "разгибан",
        "отжиман", "подтягиван", "выпад", "скручиван", "планк", "пуловер", "шраг", "мост",
        "гиперэкстенз", "молотк", "зашагиван", "берп", "скалолаз", "французск", "ролик",
        "протяжк", "бабочк", "кроссовер", "подъем"
    ]

    private static let softModifiers: Set<String> = [
        "сто", "сид", "леж", "широк", "узк", "прям", "нейтральн", "параллельн", "средн", "классич"
    ]

    private static let groupTags: [String: [String]] = [
        "chest": ["груд"],
        "back": ["спин", "широчайш"],
        "shoulders": ["дельт"],
        "biceps": ["бицепс", "рук", "сгибан"],
        "triceps": ["трицепс", "рук", "разгибан"],
        "forearms": ["предплеч", "запяст"],
        "quads": ["ног", "квадрицепс", "бедр"],
        "hamstrings": ["ног", "бицепс", "бедр"],
        "glutes": ["ягодиц", "ног"],
        "calves": ["носк", "ног"],
        "abs": ["пресс", "кор"]
    ]

    private static let equipTags: [String: [String]] = [
        "barbell": ["штанг"],
        "dumbbell": ["гантел"],
        "cable": ["блок", "кроссовер"],
        "machine": ["тренажер"],
        "smith": ["смит", "тренажер"],
        "kettlebell": ["гир"],
        "ez": ["ez", "штанг"]
    ]

    private static let stopWords: Set<String> = [
        "в", "на", "с", "со", "к", "от", "из", "за", "по", "до", "для", "под", "над", "у", "и", "или", "u",
        "скамье", "скамья", "скамьи", "полу", "пол", "хват", "хватом", "одной", "двумя", "рукой", "руками",
        "удобной", "рукояткой", "зале", "вверх"
    ]

    private static let stemAliases: [String: String] = [
        "разводка": "разведен", "разводки": "разведен", "разводку": "разведен",
        "румынка": "румынск", "румынки": "румынск",
        "икры": "носк", "икр": "носк", "икра": "носк",
        "присед": "присед", "приседания": "присед", "приседание": "присед", "приседаний": "присед",
        "жим": "жим", "жимы": "жим", "жиме": "жим",
        "тяга": "тяг", "тяги": "тяг", "тягу": "тяг",
        "мах": "мах", "махи": "мах", "маха": "мах",
        "подъем": "подъем", "подъемы": "подъем", "подъема": "подъем",
        "сгибание": "сгибан", "сгибания": "сгибан",
        "разгибание": "разгибан", "разгибания": "разгибан",
        "разведение": "разведен", "разведения": "разведен",
        "сведение": "сведен", "сведения": "сведен",
        "отведение": "отведен", "отведения": "отведен",
        "отжимание": "отжиман", "отжимания": "отжиман",
        "подтягивание": "подтягиван", "подтягивания": "подтягиван",
        "скручивание": "скручиван", "скручивания": "скручиван",
        "выпад": "выпад", "выпады": "выпад",
        "молоток": "молотк", "молотки": "молотк",
        "гантель": "гантел", "гантели": "гантел", "гантелей": "гантел", "гантелями": "гантел", "гантелью": "гантел",
        "штанга": "штанг", "штанги": "штанг", "штангой": "штанг", "штангу": "штанг",
        "тренажер": "тренажер", "тренажере": "тренажер", "тренажера": "тренажер",
        "хаммер": "тренажер", "хаммере": "тренажер", "хамере": "тренажер",
        "наклон": "наклон", "наклоне": "наклон", "наклонной": "наклон", "наклонная": "наклон",
        "углом": "наклон", "угол": "наклон",
        "блок": "блок", "блоке": "блок", "блока": "блок",
        "нога": "ног", "ноги": "ног", "ног": "ног", "ногой": "ног", "ногами": "ног",
        "голень": "ног", "голени": "ног",
        "рука": "рук", "руки": "рук", "рук": "рук",
        "плечи": "дельт", "плеч": "дельт", "плечах": "дельт", "дельты": "дельт", "дельт": "дельт", "дельту": "дельт",
        "грудь": "груд", "груди": "груд"
    ]

    private static let endings = [
        "ами", "ями", "ого", "его", "ому", "ему", "ыми", "ими", "иях", "иям", "ией", "ием",
        "ая", "яя", "ое", "ее", "ые", "ие", "ой", "ей", "ом", "ем", "ов", "ев", "ах", "ях",
        "ам", "ям", "ия", "ий", "ый", "а", "я", "у", "ю", "ы", "и", "е", "о", "ь"
    ]

    private struct IndexedExercise {
        let exercise: LibraryExercise
        let nameTokens: [String]
        let auxTokens: [String]
        let isSuperset: Bool
    }

    private static let indexed: [IndexedExercise] = file.exercises.map { ex in
        var aux: [String] = []
        for t in (groupTags[ex.group] ?? []) + (equipTags[ex.equipment] ?? []) {
            if !aux.contains(t) { aux.append(t) }
        }
        return IndexedExercise(
            exercise: ex,
            nameTokens: matchTokens(ex.name),
            auxTokens: aux,
            isSuperset: ex.id.hasPrefix("pair_") || ex.id == "arms_pair"
        )
    }

    private static func stem(_ word: String) -> String {
        if let mapped = stemAliases[word] { return mapped }
        if word.count <= 4 { return word }
        for suffix in endings {
            if word.hasSuffix(suffix) && word.count - suffix.count >= 3 {
                return String(word.dropLast(suffix.count))
            }
        }
        return word
    }

    private static func matchTokens(_ text: String) -> [String] {
        let rawWords = normalized(text).components(separatedBy: CharacterSet.alphanumerics.inverted)
        var result: [String] = []
        for word in rawWords where !word.isEmpty {
            if stopWords.contains(word) { continue }
            let st = stem(word)
            if !st.isEmpty && !result.contains(st) { result.append(st) }
        }
        return result
    }

    private static func tokensMatch(_ a: String, _ b: String) -> Bool {
        a == b || (a.count >= 4 && b.hasPrefix(a)) || (b.count >= 4 && a.hasPrefix(b))
    }

    private static func strippedBase(_ text: String) -> String {
        var cleaned = text.replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression)
        cleaned = cleaned.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        if cleaned.hasSuffix(" u") {
            cleaned = String(cleaned.dropLast(2)).trimmingCharacters(in: .whitespaces)
        }
        return cleaned
    }

    /// Подбирает ближайшее базовое упражнение из справочника по короткому или разговорному названию.
    static func matchBuiltIn(_ name: String) -> LibraryExercise? {
        let full = normalized(name)
        if let exact = byName[full] { return exact }
        let base = full.contains(" · ") ? normalized(full.components(separatedBy: " · ")[0]) : full
        let stripped = strippedBase(base)
        for key in [full, base, stripped] where !key.isEmpty {
            if let exact = byName[key] { return exact }
            if let alias = detailAliases[key], let target = byName[normalized(alias)] { return target }
        }
        let q = matchTokens(stripped)
        guard !q.isEmpty else { return nil }
        let allowSuperset = full.contains("суперсет") || full.contains("+")
        let qPrimary = q.filter { primaryRoots.contains($0) }
        var best: LibraryExercise?
        var bestScore = 0.0
        for item in indexed {
            if item.isSuperset && !allowSuperset { continue }
            let nameT = item.nameTokens
            guard !nameT.isEmpty else { continue }
            let allT = nameT + item.auxTokens
            if !qPrimary.isEmpty && !qPrimary.contains(where: { p in allT.contains(where: { tokensMatch(p, $0) }) }) {
                continue
            }
            var nameHitCount = 0
            var matchedWeight = 0.0
            var totalWeight = 0.0
            var coverageHit = 0.0
            var coverageDenom = 0.0
            for qt in q {
                let isPrimary = primaryRoots.contains(qt)
                let isSoft = softModifiers.contains(qt)
                let weight = isPrimary ? 2.2 : (qt == "наклон" ? 1.6 : (isSoft ? 1.15 : 1.0))
                totalWeight += weight
                let covUnit = isSoft ? 0.45 : 1.0
                if nameT.contains(where: { tokensMatch(qt, $0) }) {
                    nameHitCount += 1
                    matchedWeight += weight
                    coverageHit += covUnit
                    coverageDenom += covUnit
                } else if item.auxTokens.contains(where: { tokensMatch(qt, $0) }) {
                    matchedWeight += weight * 0.7
                    coverageHit += covUnit
                    coverageDenom += covUnit
                } else {
                    coverageDenom += covUnit
                }
            }
            guard nameHitCount > 0, coverageDenom > 0 else { continue }
            let rawCov = coverageHit / coverageDenom
            if rawCov < 0.65 { continue }
            let cHit = nameT.filter { ct in q.contains(where: { tokensMatch($0, ct) }) }.count
            let cCov = Double(cHit) / Double(nameT.count)
            if q.count == 1 && cCov < 0.34 { continue }
            let wCov = matchedWeight / totalWeight
            let score = wCov * 3.0 + rawCov * 1.5 + cCov * 2.0 + Double(min(nameHitCount, 4)) * 0.25 - Double(nameT.count) * 0.02
            if score > bestScore {
                bestScore = score
                best = item.exercise
            }
        }
        return best
    }

    private static func canonicalKey(_ key: String) -> String {
        if let exact = byName[key] { return normalized(exact.name) }
        if let alias = detailAliases[key] { return normalized(alias) }
        if let matched = matchBuiltIn(key) { return normalized(matched.name) }
        return key
    }

    static func detailKey(_ name: String) -> String {
        let full = normalized(name)
        let parts = full.components(separatedBy: " · ")
        if parts.count == 2 {
            let base = normalized(parts[0])
            let suffix = normalized(parts[1])
            let canonical = canonicalKey(base)
            return programSuffixes.contains(suffix) ? canonical : canonical + " · " + suffix
        }
        return canonicalKey(full)
    }

    static func detail(_ name: String, custom: [LibraryExercise]) -> LibraryExercise {
        let full = normalized(name)
        if let exact = byName[full] { return exact }
        if let matched = matchBuiltIn(name) {
            var item = matched
            item.name = name // Keep the original history key.
            return item
        }
        if let own = custom.first(where: { normalized($0.name) == full }) { return own }
        let key = detailKey(name)
        return LibraryExercise(id: "my-" + key, name: name, group: "other", equipment: "other")
    }

    static func find(named name: String, custom: [LibraryExercise] = []) -> LibraryExercise? {
        let key = normalized(name)
        return custom.first { normalized($0.name) == key } ?? byName[key]
    }

    /// Поиск по словам в любом порядке: «жим гант» найдёт «Жим гантелей лёжа».
    static func filter(_ items: [LibraryExercise], query: String, group: String?, equipment: String?) -> [LibraryExercise] {
        let words = normalized(query).split(separator: " ").map(String.init)
        return items.filter { item in
            if let group, item.group != group && !item.secondary.contains(group) { return false }
            if let equipment, item.equipment != equipment { return false }
            guard !words.isEmpty else { return true }
            let name = normalized(item.name)
            return words.allSatisfy { name.contains($0) }
        }
    }

    /// Разделы по группам мышц в порядке файла: «Грудь», «Спина»…
    /// При фильтре по мышце упражнение со второстепенной мышцей идёт в её раздел.
    static func sections(_ items: [LibraryExercise], group: String? = nil) -> [(group: Option, items: [LibraryExercise])] {
        let order = groups + [Option(id: "other", title: "Другое")]
        let grouped = Dictionary(grouping: items) { item -> String in
            if let group { return group }
            return order.contains { $0.id == item.group } ? item.group : "other"
        }
        return order.compactMap { option in
            guard let list = grouped[option.id], !list.isEmpty else { return nil }
            return (option, list)
        }
    }
}

// MARK: - Шаблоны тренировок

/// Подход шаблона: сколько килограммов и повторов. Ноль килограммов — вес
/// возьмётся из прошлого раза.
struct TemplateSet: Codable, Equatable, Hashable, Sendable {
    var weight: Double
    var reps: Int
}

struct TemplateExercise: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = "tx-" + UUID().uuidString
    var name: String
    var restSeconds: Int = 120
    var sets: [TemplateSet] = [TemplateSet(weight: 0, reps: 10), TemplateSet(weight: 0, reps: 10), TemplateSet(weight: 0, reps: 10)]

    /// Упражнение для тренировки: подходов столько, сколько строк; вес — из
    /// первой строки, если он вписан, иначе из истории.
    var prescription: ExercisePrescription {
        let reps = sets.first?.reps ?? 10
        let weight = sets.first(where: { $0.weight > 0 })?.weight
        return ExercisePrescription(
            id: id,
            name: name,
            sets: max(sets.count, 1),
            reps: "\(reps)",
            load: weight.map { .kilograms($0) } ?? .repRange("\(reps)")
        )
    }
}

/// Своя тренировка, как в REBRN: упражнения, отдых и подходы с весом и повторами.
/// Запускается в любой день и не трогает программу: подходы идут в историю,
/// рекорды и серию, а программа ведёт свои веса как раньше.
struct WorkoutTemplate: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    var name: String
    var exercises: [TemplateExercise] = []
    /// Показывать в профиле — тогда шаблон видят в «Сообществе».
    var isShared: Bool = false
    var createdAt: Date = Date()

    var setCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    /// «7 упр · 20 подх» — как в списке REBRN.
    var summary: String { "\(exercises.count) упр · \(setCount) подх" }

    /// Группы мышц по упражнениям — подпись в каталоге.
    func groups(custom: [LibraryExercise] = []) -> [String] {
        var result: [String] = []
        for exercise in exercises {
            guard let group = ExerciseLibrary.find(named: exercise.name, custom: custom)?.group else { continue }
            let title = ExerciseLibrary.groupTitle(group)
            if !result.contains(title) { result.append(title) }
        }
        return result
    }

    init(id: String = UUID().uuidString, name: String, exercises: [TemplateExercise] = [], isShared: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.isShared = isShared
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        exercises = try values.decodeIfPresent([TemplateExercise].self, forKey: .exercises) ?? []
        isShared = try values.decodeIfPresent(Bool.self, forKey: .isShared) ?? false
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    /// Копия под своим именем — из каталога, сообщества или «Дублировать».
    func copy(named newName: String? = nil) -> WorkoutTemplate {
        WorkoutTemplate(
            name: newName ?? name,
            exercises: exercises.map { TemplateExercise(name: $0.name, restSeconds: $0.restSeconds, sets: $0.sets) }
        )
    }

    /// Программа из чужого профиля: «4 × 8», «80 кг» — в подходы шаблона.
    static func from(title: String, exercises: [(name: String, sets: Int, reps: String, load: String)]) -> WorkoutTemplate {
        WorkoutTemplate(name: title, exercises: exercises.map { item in
            let reps = item.reps.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) } ?? 10
            let weight = Double(item.load.replacingOccurrences(of: ",", with: ".")
                .split(whereSeparator: { !$0.isNumber && $0 != "." }).first ?? "") ?? 0
            return TemplateExercise(
                name: item.name,
                sets: Array(repeating: TemplateSet(weight: weight, reps: reps), count: min(max(item.sets, 1), 10))
            )
        })
    }
}

/// Готовые тренировки — вкладка «Каталог». Веса пустые: возьмутся из
/// прошлых раз или впишешь сам.
enum TemplateCatalog {
    private static func ex(_ name: String, _ sets: Int, _ reps: Int, rest: Int = 120) -> TemplateExercise {
        TemplateExercise(id: "cat-" + name, name: name, restSeconds: rest, sets: Array(repeating: TemplateSet(weight: 0, reps: reps), count: sets))
    }

    static let all: [WorkoutTemplate] = [
        WorkoutTemplate(id: "catalog-fullbody-a", name: "Фулбади A", exercises: [
            ex("Приседания со штангой", 3, 8, rest: 180), ex("Жим штанги лёжа", 3, 8, rest: 180),
            ex("Тяга штанги в наклоне", 3, 10), ex("Жим гантелей сидя", 3, 10),
            ex("Сгибание ног лёжа", 3, 12, rest: 90), ex("Подъём гантелей на бицепс", 2, 12, rest: 90),
            ex("Планка", 3, 45, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-fullbody-b", name: "Фулбади B", exercises: [
            ex("Становая тяга", 3, 5, rest: 180), ex("Жим штанги стоя", 3, 8, rest: 150),
            ex("Тяга верхнего блока", 3, 10), ex("Жим ногами", 3, 12),
            ex("Разведение гантелей лёжа", 3, 12, rest: 90), ex("Разгибания на блоке с канатом", 3, 12, rest: 90),
            ex("Подъём ног в висе", 3, 12, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-fullbody-c", name: "Фулбади C", exercises: [
            ex("Фронтальные приседания", 3, 8, rest: 180), ex("Жим гантелей на наклонной", 3, 10),
            ex("Подтягивания", 3, 8), ex("Румынская тяга", 3, 10, rest: 150),
            ex("Махи гантелями в стороны", 3, 15, rest: 60), ex("Молотки с гантелями", 3, 12, rest: 90),
            ex("Подъём на носки стоя", 3, 15, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-upper", name: "Верх", exercises: [
            ex("Жим штанги лёжа", 4, 6, rest: 180), ex("Тяга штанги в наклоне", 4, 8, rest: 150),
            ex("Жим гантелей сидя", 3, 10), ex("Тяга верхнего блока", 3, 10),
            ex("Подъём штанги на бицепс", 3, 10, rest: 90), ex("Французский жим лёжа", 3, 10, rest: 90)
        ]),
        WorkoutTemplate(id: "catalog-lower", name: "Низ", exercises: [
            ex("Приседания со штангой", 4, 6, rest: 180), ex("Румынская тяга", 3, 8, rest: 150),
            ex("Жим ногами", 3, 12), ex("Сгибание ног сидя", 3, 12, rest: 90),
            ex("Подъём на носки стоя", 4, 12, rest: 60), ex("Скручивания на блоке стоя на коленях", 3, 15, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-push", name: "Жим", exercises: [
            ex("Жим штанги лёжа", 4, 8, rest: 180), ex("Жим гантелей на наклонной", 3, 10),
            ex("Жим штанги стоя", 3, 8, rest: 150), ex("Сведение в кроссовере", 3, 12, rest: 90),
            ex("Махи гантелями в стороны", 4, 15, rest: 60), ex("Разгибания на верхнем блоке", 3, 12, rest: 90)
        ]),
        WorkoutTemplate(id: "catalog-pull", name: "Тяга", exercises: [
            ex("Становая тяга", 3, 5, rest: 180), ex("Подтягивания", 4, 8, rest: 150),
            ex("Тяга горизонтального блока", 3, 10), ex("Тяга каната к лицу", 3, 15, rest: 60),
            ex("Подъём штанги на бицепс", 3, 10, rest: 90), ex("Молотки с гантелями", 3, 12, rest: 90)
        ]),
        WorkoutTemplate(id: "catalog-legs", name: "Ноги", exercises: [
            ex("Приседания со штангой", 4, 8, rest: 180), ex("Жим ногами", 3, 12),
            ex("Румынская тяга", 3, 10, rest: 150), ex("Разгибания ног в тренажёре", 3, 15, rest: 90),
            ex("Сгибание ног лёжа", 3, 12, rest: 90), ex("Подъём на носки сидя", 4, 15, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-arms", name: "Руки", exercises: [
            ex("Жим лёжа узким хватом", 3, 8, rest: 150), ex("Подъём EZ-грифа на бицепс", 3, 10, rest: 90),
            ex("Французский жим лёжа", 3, 10, rest: 90), ex("Молотки с гантелями", 3, 12, rest: 90),
            ex("Разгибания на блоке с канатом", 3, 12, rest: 60), ex("Сгибания на нижнем блоке", 3, 15, rest: 60)
        ]),
        WorkoutTemplate(id: "catalog-home", name: "Дома без железа", exercises: [
            ex("Отжимания", 4, 15, rest: 60), ex("Приседания с выпрыгиванием", 4, 15, rest: 60),
            ex("Австралийские подтягивания", 3, 12, rest: 60), ex("Выпады в ходьбе", 3, 20, rest: 60),
            ex("Обратные отжимания от скамьи", 3, 15, rest: 60), ex("Планка", 3, 60, rest: 45),
            ex("Бёрпи", 3, 10, rest: 60)
        ])
    ]
}

// MARK: - Свободная тренировка

/// Тренировка вне программы: из своего шаблона, каталога или пустая.
/// Живёт в «нулевой неделе»: ключ подходов — `free-N`, программа его не видит
/// и не двигается, а история, рекорды и серия — видят.
struct FreeWorkoutDay: Codable, Equatable, Hashable, Sendable {
    var number: Int
    var title: String
    var templateID: String?
    var date: Date
    var exercises: [FreeExercise]
    var completed: Bool = false

    var plan: WorkoutDayPlan {
        WorkoutDayPlan(id: ProgramProfile.freeKey(number), number: number, title: title, exercises: exercises.map(\.prescription))
    }
}

/// Упражнение свободной тренировки — простыми полями, одинаковыми с Android.
struct FreeExercise: Codable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var sets: Int
    var reps: String
    var kilograms: Double?

    init(_ prescription: ExercisePrescription) {
        id = prescription.id
        name = prescription.name
        sets = prescription.sets
        reps = prescription.reps
        if case .kilograms(let value) = prescription.load { kilograms = value }
    }

    var prescription: ExercisePrescription {
        ExercisePrescription(id: id, name: name, sets: sets, reps: reps, load: kilograms.map { .kilograms($0) } ?? .repRange(reps))
    }
}

extension ProgramProfile {
    /// Неделя свободных тренировок. В программах недели начинаются с первой.
    static let freeWeek = 0

    static func freeKey(_ number: Int) -> String { "free-\(number)" }

    func freeDay(_ number: Int) -> FreeWorkoutDay? {
        freeWorkouts.first { $0.number == number }
    }

    /// Свободные тренировки неделей плана — для истории и рекордов.
    var freeWeekPlan: WorkoutWeekPlan? {
        guard !freeWorkouts.isEmpty else { return nil }
        return WorkoutWeekPlan(id: Self.freeWeek, number: Self.freeWeek, days: freeWorkouts.map(\.plan))
    }

    /// Недели, по которым читается история: программа и свободные тренировки.
    var historyWeeks: [WorkoutWeekPlan] {
        guard let free = freeWeekPlan else { return workoutPlan.weeks }
        return workoutPlan.weeks + [free]
    }

    /// Подпись дня в истории: «Неделя 3, день 2» или название своей тренировки.
    func historyTitle(week: Int, day: Int) -> String {
        if week == Self.freeWeek { return freeDay(day)?.title ?? "Своя тренировка" }
        return "Неделя \(week), день \(day)"
    }

    /// День по неделе и номеру — и в программе, и среди свободных.
    func dayPlan(week: Int, day: Int) -> WorkoutDayPlan? {
        if week == Self.freeWeek { return freeDay(day)?.plan }
        return workoutPlan.weeks.first { $0.number == week }?.days.first { $0.number == day }
    }

    /// Начинает свободную тренировку: день появляется сразу, чтобы подходы
    /// писались по ходу и тренировка пережила выгрузку приложения.
    func startFreeWorkout(title: String, templateID: String? = nil, exercises: [ExercisePrescription],
                          now: Date = Date(), calendar: Calendar = .current) -> ScheduledWorkout {
        let number = (freeWorkouts.map(\.number).max() ?? 0) + 1
        let day = FreeWorkoutDay(number: number, title: title, templateID: templateID, date: now, exercises: exercises.map(FreeExercise.init))
        workoutNotes[Self.freeKey(number)] = nil
        freeWorkouts.append(day)
        return ScheduledWorkout(
            week: Self.freeWeek,
            day: day.plan,
            date: now,
            weekday: calendar.component(.weekday, from: now),
            isCompleted: false,
            benchSession: nil
        )
    }

    /// Отменили свободную тренировку, которую ещё не закончили, — её как не было.
    func discardFreeWorkout(_ number: Int) {
        guard let day = freeDay(number), !day.completed else { return }
        deleteFreeWorkout(number)
    }

    /// Удаляет закрытую свободную тренировку из истории целиком.
    func deleteFreeWorkout(_ number: Int) {
        let key = Self.freeKey(number)
        setLog = setLog.filter { !$0.key.hasPrefix(key + "|") }
        setProgress = setProgress.filter { !$0.key.hasPrefix(key + "|") }
        workoutNotes[key] = nil
        completionLog.removeAll { $0.key == key }
        freeWorkouts.removeAll { $0.number == number }
    }

    /// Отметка свободной тренировки: в историю попадает запись с датой,
    /// а отметки дней программы и дата «последней тренировки» очереди не трогаются.
    func setFreeCompleted(_ number: Int, _ done: Bool, now: Date = Date(), durationSeconds: Int? = nil, effort: String? = nil, trainingDate: Date? = nil) {
        guard let index = freeWorkouts.firstIndex(where: { $0.number == number }) else { return }
        freeWorkouts[index].completed = done
        let key = Self.freeKey(number)
        completionLog.removeAll { $0.key == key }
        guard done else { return }
        freeWorkouts[index].date = now
        let workoutTitle = freeWorkouts[index].title
        completionLog.append(CompletionRecord(
            key: key, date: now, week: Self.freeWeek, day: number,
            squat: nil, bench: nil, deadlift: nil,
            durationSeconds: durationSeconds, effort: effort
        ))
        let interval = Self.healthInterval(now: now, trainingDate: trainingDate, durationSeconds: durationSeconds)
        let totalTonnage = tonnage(forDayKey: key)
        Task {
            await HealthKitService.shared.saveWorkout(
                startDate: interval.start,
                endDate: interval.end,
                title: workoutTitle,
                totalTonnageKg: totalTonnage
            )
        }
    }

    /// Замена упражнения в свободной тренировке — прямо в её дне, без правок программы.
    func replaceFreeExercise(day number: Int, old: ExercisePrescription, with name: String) -> ExercisePrescription {
        let fresh = ExercisePrescription(id: "tx-" + UUID().uuidString, name: name, sets: old.sets, reps: old.reps, load: .repRange(old.reps))
        guard let index = freeWorkouts.firstIndex(where: { $0.number == number }) else { return fresh }
        var exercises = freeWorkouts[index].exercises
        if let position = exercises.firstIndex(where: { $0.id == old.id }) {
            exercises[position] = FreeExercise(fresh)
        } else {
            exercises.append(FreeExercise(fresh))
        }
        freeWorkouts[index].exercises = exercises
        return fresh
    }

    /// Добавляет упражнения в идущую свободную тренировку.
    func appendFreeExercises(day number: Int, _ list: [ExercisePrescription]) {
        guard let index = freeWorkouts.firstIndex(where: { $0.number == number }) else { return }
        freeWorkouts[index].exercises += list.map(FreeExercise.init)
    }

    // MARK: Шаблоны и свои упражнения

    func saveTemplate(_ template: WorkoutTemplate) {
        if let index = workoutTemplates.firstIndex(where: { $0.id == template.id }) {
            workoutTemplates[index] = template
        } else {
            workoutTemplates.append(template)
        }
    }

    func deleteTemplate(_ id: String) {
        workoutTemplates.removeAll { $0.id == id }
    }

    func saveCustomExercise(_ exercise: LibraryExercise) {
        if let index = customExercises.firstIndex(where: { $0.id == exercise.id }) {
            customExercises[index] = exercise
        } else {
            customExercises.insert(exercise, at: 0)
        }
    }

    func deleteCustomExercise(_ id: String) {
        customExercises.removeAll { $0.id == id }
    }

    var exerciseLibrary: [LibraryExercise] { ExerciseLibrary.all(custom: customExercises) }

    /// Начинает тренировку по шаблону.
    func startWorkout(from template: WorkoutTemplate, now: Date = Date()) -> ScheduledWorkout {
        startFreeWorkout(title: template.name, templateID: template.id, exercises: template.exercises.map(\.prescription), now: now)
    }
}
