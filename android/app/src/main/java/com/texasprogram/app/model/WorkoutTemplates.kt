@file:UseSerializers(IsoInstantSerializer::class)

package com.texasprogram.app.model

import android.content.Context
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.RuDate
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// MARK: - Библиотека упражнений

/// Упражнение библиотеки: из общего файла приложения или своё.
/// Файл один на iOS и Android — `exercise-library.json`.
@Serializable
data class LibraryExercise(
    val id: String,
    val name: String,
    /// Группа мышц — ключ из `ExerciseLibrary.groups`.
    val group: String = "other",
    val secondary: List<String> = emptyList(),
    /// Инвентарь — ключ из `ExerciseLibrary.equipment`.
    val equipment: String = "other",
    val steps: List<String> = emptyList()
) {
    val isCustom: Boolean get() = id.startsWith(CUSTOM_PREFIX)

    companion object {
        /// Свои упражнения — с приставкой, чтобы не спутать с библиотечными.
        const val CUSTOM_PREFIX = "my-"

        fun custom(name: String, group: String, equipment: String) =
            LibraryExercise(CUSTOM_PREFIX + newNutritionId(), name, group, emptyList(), equipment)
    }
}

object ExerciseLibrary {
    @Serializable
    data class Option(val id: String, val title: String)

    @Serializable
    data class Guide(val movement: String, val level: String, val description: String)

    fun guide(id: String): Guide? = file.guides[id]

    @Serializable
    private data class LibraryFile(
        val guides: Map<String, Guide> = emptyMap(),
        val groups: List<Option> = emptyList(),
        val equipment: List<Option> = emptyList(),
        val exercises: List<LibraryExercise> = emptyList()
    )

    private val json = Json { ignoreUnknownKeys = true }

    @Volatile
    private var file = LibraryFile()
    @Volatile
    private var byName: Map<String, LibraryExercise> = emptyMap()
    @Volatile
    private var indexed: List<IndexedExercise> = emptyList()

    private data class IndexedExercise(
        val exercise: LibraryExercise,
        val nameTokens: List<String>,
        val auxTokens: List<String>,
        val isSuperset: Boolean
    )

    /// Читает файл из ресурсов приложения. Повторный вызов ничего не делает.
    fun load(context: Context) {
        if (file.exercises.isNotEmpty()) return
        runCatching {
            context.applicationContext.assets.open("exercise-library.json").bufferedReader().use { load(it.readText()) }
        }
    }

    /// Для тестов и снимков — из текста файла.
    fun load(text: String) {
        val parsed = runCatching { json.decodeFromString<LibraryFile>(text) }.getOrNull() ?: return
        file = parsed
        byName = parsed.exercises.associateBy { normalized(it.name) }
        indexed = parsed.exercises.map { ex ->
            val aux = ((groupTags[ex.group].orEmpty()) + (equipTags[ex.equipment].orEmpty())).distinct()
            IndexedExercise(
                exercise = ex,
                nameTokens = matchTokens(ex.name),
                auxTokens = aux,
                isSuperset = ex.id.startsWith("pair_") || ex.id == "arms_pair"
            )
        }
    }

    val groups: List<Option> get() = file.groups
    val equipment: List<Option> get() = file.equipment
    val builtIn: List<LibraryExercise> get() = file.exercises

    fun groupTitle(id: String): String = file.groups.firstOrNull { it.id == id }?.title ?: "Другое"
    fun equipmentTitle(id: String): String = file.equipment.firstOrNull { it.id == id }?.title ?: "Другое"

    fun normalized(name: String): String = name.lowercase().replace('ё', 'е').trim()

    /// Библиотека вместе со своими: свои — первыми, они нужнее.
    fun all(custom: List<LibraryExercise>): List<LibraryExercise> = custom + builtIn

    /// Упражнение по названию — для «i» у упражнений шаблонов.
    private val detailAliases = mapOf(
        "жим на наклонной" to "Жим штанги на наклонной",
        "жим на наклонной скамье" to "Жим штанги на наклонной",
        "жим штанги на наклонной скамье" to "Жим штанги на наклонной",
        "жим лежа в наклоне" to "Жим штанги на наклонной",
        "жим в наклоне" to "Жим штанги на наклонной",
        "жим штанги в наклоне" to "Жим штанги на наклонной",
        "наклонный жим" to "Жим штанги на наклонной",
        "наклонный жим штанги" to "Жим штанги на наклонной",
        "жим под углом" to "Жим штанги на наклонной",
        "жим гантелей в наклоне" to "Жим гантелей на наклонной",
        "наклонный жим гантелей" to "Жим гантелей на наклонной",
        "жим лежа" to "Жим штанги лёжа",
        "жим классический" to "Жим штанги лёжа",
        "жим гантелей" to "Жим гантелей лёжа",
        "жим в тренажере" to "Жим от груди в тренажёре",
        "жим в хаммере" to "Жим от груди в тренажёре",
        "жим в смите" to "Жим лёжа в Смите",
        "жим узким" to "Жим лёжа узким хватом",
        "жим узким хватом" to "Жим лёжа узким хватом",
        "жим на плечи" to "Жим гантелей сидя",
        "жим гантелей на плечи" to "Жим гантелей сидя",
        "армейский жим" to "Жим штанги стоя",
        "присед" to "Приседания со штангой",
        "присед классический" to "Приседания со штангой",
        "приседания" to "Приседания со штангой",
        "присед в смите" to "Приседания в Смите",
        "гакк" to "Гакк-приседания",
        "гакк присед" to "Гакк-приседания",
        "гакк-присед" to "Гакк-приседания",
        "фронтальный присед" to "Фронтальные приседания",
        "тяга в наклоне" to "Тяга штанги в наклоне",
        "тяга штанги" to "Тяга штанги в наклоне",
        "тяга гантели" to "Тяга гантели в наклоне",
        "тяга" to "Становая тяга",
        "румынка" to "Румынская тяга",
        "румынская" to "Румынская тяга",
        "мертвая тяга" to "Румынская тяга",
        "махи" to "Махи гантелями в стороны",
        "махи гантелями" to "Махи гантелями в стороны",
        "махи с гантелями" to "Махи гантелями в стороны",
        "махи на плечи" to "Махи гантелями в стороны",
        "махи на дельты" to "Махи гантелями в стороны",
        "махи в стороны" to "Махи гантелями в стороны",
        "махи в сторону" to "Махи гантелями в стороны",
        "махи вбок" to "Махи гантелями в стороны",
        "махи на блоке" to "Махи в сторону на блоке",
        "махи в блоке" to "Махи в сторону на блоке",
        "махи перед собой" to "Подъём гантелей перед собой",
        "подъем перед собой" to "Подъём гантелей перед собой",
        "махи на заднюю дельту" to "Разведение гантелей в наклоне",
        "задняя дельта" to "Разведение гантелей в наклоне",
        "разводка" to "Разведение гантелей лёжа",
        "разводка гантелей" to "Разведение гантелей лёжа",
        "разводка лежа" to "Разведение гантелей лёжа",
        "разведение лежа" to "Разведение гантелей лёжа",
        "разведения лежа" to "Разведение гантелей лёжа",
        "разводка на наклонной" to "Разведение гантелей на наклонной",
        "бабочка" to "Сведение в тренажёре (бабочка)",
        "пек дек" to "Сведение в тренажёре (бабочка)",
        "сведение в бабочке" to "Сведение в тренажёре (бабочка)",
        "кроссовер" to "Сведение в кроссовере",
        "сведения в кроссовере" to "Сведение в кроссовере",
        "пуловер" to "Пуловер с гантелью лёжа",
        "пуловер с гантелью" to "Пуловер с гантелью лёжа",
        "пуловер в блоке" to "Пуловер на верхнем блоке прямыми руками",
        "присед с гирей" to "Гоблет-приседания",
        "молитва" to "Скручивания на блоке стоя на коленях",
        "молитва в блоке" to "Скручивания на блоке стоя на коленях",
        "жим гантелей на наклонной скамье (30°)" to "Жим гантелей на наклонной",
        "верхний блок" to "Тяга верхнего блока",
        "тяга блока" to "Тяга верхнего блока",
        "вертикальная тяга" to "Тяга верхнего блока",
        "верхняя тяга" to "Тяга верхнего блока",
        "тяга сверху" to "Тяга верхнего блока",
        "горизонтальная тяга" to "Тяга горизонтального блока",
        "тяга нижнего блока" to "Тяга горизонтального блока",
        "тяга к поясу" to "Тяга горизонтального блока",
        "тяга блока к поясу" to "Тяга горизонтального блока",
        "тяга блока сидя" to "Тяга горизонтального блока",
        "тяга к лицу" to "Тяга каната к лицу",
        "фейспул" to "Тяга каната к лицу",
        "фейс пул" to "Тяга каната к лицу",
        "тяга к подбородку" to "Тяга штанги к подбородку",
        "турник" to "Подтягивания",
        "брусья" to "Отжимания на брусьях",
        "скручивания лежа на полу" to "Скручивания",
        "становая тяга с плинтов (ниже колена)" to "Тяга с плинтов",
        "тяга верхнего блока узким/широким хватом" to "Тяга верхнего блока",
        "вертикальная тяга в хамере" to "Верхняя тяга в рычажном тренажёре",
        "горизонтальная тяга блока узким/широким хватом" to "Тяга горизонтального блока",
        "разведение гантели на горизонтальной скамье на грудь u" to "Разведение гантелей лёжа",
        "вертикальная тяга нейтральным средне-широким хватом" to "Тяга верхнего блока",
        "разгибание на трицепс с удобной рукояткой в блоке u" to "Разгибания на верхнем блоке",
        "жим стоя" to "Жим штанги стоя",
        "жим" to "Жим штанги лёжа",
        "присед со штангой" to "Приседания со штангой",
        "становая" to "Становая тяга",
        "жим штанги лежа на наклонной скамье" to "Жим штанги на наклонной",
        "жим лежа на наклонной скамье" to "Жим штанги на наклонной",
        "жим гантелей на наклонной скамье" to "Жим гантелей на наклонной",
        "жим в тренажере от груди" to "Жим от груди в тренажёре",
        "пуловер на блоке" to "Пуловер на верхнем блоке прямыми руками",
        "тяга в тренажере хаммер" to "Тяга в тренажёре сидя",
        "разгибание ног" to "Разгибания ног в тренажёре",
        "разгибания ног" to "Разгибания ног в тренажёре",
        "разгибание голени" to "Разгибания ног в тренажёре",
        "сгибание ног" to "Сгибание ног лёжа",
        "сгибания ног" to "Сгибание ног лёжа",
        "сгибание голени" to "Сгибание ног лёжа",
        "ягодичный мост" to "Ягодичный мост со штангой",
        "хип траст" to "Ягодичный мост со штангой",
        "разведение ног" to "Разведение ног в тренажёре",
        "сведение ног" to "Сведение ног в тренажёре",
        "отведение ноги" to "Отведение ноги назад на блоке",
        "выпады" to "Выпады с гантелями",
        "болгарские" to "Болгарские выпады",
        "зашагивания" to "Зашагивания на тумбу",
        "махи в кроссовере" to "Махи в сторону на блоке",
        "махи в наклоне" to "Разведение гантелей в наклоне",
        "бицепс" to "Подъём штанги на бицепс",
        "подъем на бицепс" to "Подъём штанги на бицепс",
        "сгибание на бицепс" to "Подъём штанги на бицепс",
        "сгибания на бицепс" to "Подъём штанги на бицепс",
        "бицепс со штангой" to "Подъём штанги на бицепс",
        "бицепс с гантелями" to "Подъём гантелей на бицепс",
        "сгибание рук со штангой" to "Подъём штанги на бицепс",
        "сгибание рук с гантелями" to "Подъём гантелей на бицепс",
        "сгибание рук на скамье скотта" to "Сгибания на скамье Скотта",
        "скотт" to "Сгибания на скамье Скотта",
        "скамья скотта" to "Сгибания на скамье Скотта",
        "сгибание рук на блоке" to "Сгибания на нижнем блоке",
        "молотки" to "Молотки с гантелями",
        "молоток" to "Молотки с гантелями",
        "трицепс" to "Разгибания на верхнем блоке",
        "трицепс в блоке" to "Разгибания на верхнем блоке",
        "трицепс на блоке" to "Разгибания на верхнем блоке",
        "разгибание на трицепс" to "Разгибания на верхнем блоке",
        "разгибания на трицепс" to "Разгибания на верхнем блоке",
        "разгибание рук на блоке" to "Разгибания на верхнем блоке",
        "разгибание с канатом" to "Разгибания на блоке с канатом",
        "разгибания с канатом" to "Разгибания на блоке с канатом",
        "французский жим" to "Французский жим лёжа",
        "разгибание рук из-за головы" to "Разгибания из-за головы на блоке",
        "икры" to "Подъём на носки стоя",
        "икры стоя" to "Подъём на носки стоя",
        "икры сидя" to "Подъём на носки сидя",
        "подъем на носки" to "Подъём на носки стоя",
        "подъемы на носки" to "Подъём на носки стоя",
        "подъемы на носки стоя" to "Подъём на носки стоя",
        "подъемы на носки сидя" to "Подъём на носки сидя",
        "носки в жиме ногами" to "Подъём на носки в жиме ногами",
        "гиперэкстензии" to "Гиперэкстензия",
        "пресс" to "Скручивания",
        "скручивания на блоке" to "Скручивания на блоке стоя на коленях",
        "подъем ног" to "Подъём ног в висе",
        "ролик" to "Ролик для пресса",
        "колесо для пресса" to "Ролик для пресса",
        "шраги" to "Шраги с гантелями",
        "предплечья" to "Сгибания запястий со штангой"
    )

    // Убираем только пометки программ, сохраняя собственные варианты упражнения.
    private val programSuffixes = setOf("добивка", "негатив", "тест", "рекорд", "тест 1пм", "тест на время", "плотность")

    private val primaryRoots = setOf(
        "жим", "тяг", "присед", "мах", "разведен", "сведен", "отведен", "сгибан", "разгибан",
        "отжиман", "подтягиван", "выпад", "скручиван", "планк", "пуловер", "шраг", "мост",
        "гиперэкстенз", "молотк", "зашагиван", "берп", "скалолаз", "французск", "ролик",
        "протяжк", "бабочк", "кроссовер", "подъем"
    )

    private val softModifiers = setOf(
        "сто", "сид", "леж", "широк", "узк", "прям", "нейтральн", "параллельн", "средн", "классич"
    )

    private val groupTags = mapOf(
        "chest" to listOf("груд"),
        "back" to listOf("спин", "широчайш"),
        "shoulders" to listOf("дельт"),
        "biceps" to listOf("бицепс", "рук", "сгибан"),
        "triceps" to listOf("трицепс", "рук", "разгибан"),
        "forearms" to listOf("предплеч", "запяст"),
        "quads" to listOf("ног", "квадрицепс", "бедр"),
        "hamstrings" to listOf("ног", "бицепс", "бедр"),
        "glutes" to listOf("ягодиц", "ног"),
        "calves" to listOf("носк", "ног"),
        "abs" to listOf("пресс", "кор")
    )

    private val equipTags = mapOf(
        "barbell" to listOf("штанг"),
        "dumbbell" to listOf("гантел"),
        "cable" to listOf("блок", "кроссовер"),
        "machine" to listOf("тренажер"),
        "smith" to listOf("смит", "тренажер"),
        "kettlebell" to listOf("гир"),
        "ez" to listOf("ez", "штанг")
    )

    private val stopWords = setOf(
        "в", "на", "с", "со", "к", "от", "из", "за", "по", "до", "для", "под", "над", "у", "и", "или", "u",
        "скамье", "скамья", "скамьи", "полу", "пол", "хват", "хватом", "одной", "двумя", "рукой", "руками",
        "удобной", "рукояткой", "зале", "вверх"
    )

    private val stemAliases = mapOf(
        "разводка" to "разведен", "разводки" to "разведен", "разводку" to "разведен",
        "румынка" to "румынск", "румынки" to "румынск",
        "икры" to "носк", "икр" to "носк", "икра" to "носк",
        "присед" to "присед", "приседания" to "присед", "приседание" to "присед", "приседаний" to "присед",
        "жим" to "жим", "жимы" to "жим", "жиме" to "жим",
        "тяга" to "тяг", "тяги" to "тяг", "тягу" to "тяг",
        "мах" to "мах", "махи" to "мах", "маха" to "мах",
        "подъем" to "подъем", "подъемы" to "подъем", "подъема" to "подъем",
        "сгибание" to "сгибан", "сгибания" to "сгибан",
        "разгибание" to "разгибан", "разгибания" to "разгибан",
        "разведение" to "разведен", "разведения" to "разведен",
        "сведение" to "сведен", "сведения" to "сведен",
        "отведение" to "отведен", "отведения" to "отведен",
        "отжимание" to "отжиман", "отжимания" to "отжиман",
        "подтягивание" to "подтягиван", "подтягивания" to "подтягиван",
        "скручивание" to "скручиван", "скручивания" to "скручиван",
        "выпад" to "выпад", "выпады" to "выпад",
        "молоток" to "молотк", "молотки" to "молотк",
        "гантель" to "гантел", "гантели" to "гантел", "гантелей" to "гантел", "гантелями" to "гантел", "гантелью" to "гантел",
        "штанга" to "штанг", "штанги" to "штанг", "штангой" to "штанг", "штангу" to "штанг",
        "тренажер" to "тренажер", "тренажере" to "тренажер", "тренажера" to "тренажер",
        "хаммер" to "тренажер", "хаммере" to "тренажер", "хамере" to "тренажер",
        "наклон" to "наклон", "наклоне" to "наклон", "наклонной" to "наклон", "наклонная" to "наклон",
        "углом" to "наклон", "угол" to "наклон",
        "блок" to "блок", "блоке" to "блок", "блока" to "блок",
        "нога" to "ног", "ноги" to "ног", "ног" to "ног", "ногой" to "ног", "ногами" to "ног",
        "голень" to "ног", "голени" to "ног",
        "рука" to "рук", "руки" to "рук", "рук" to "рук",
        "плечи" to "дельт", "плеч" to "дельт", "плечах" to "дельт", "дельты" to "дельт", "дельт" to "дельт", "дельту" to "дельт",
        "грудь" to "груд", "груди" to "груд"
    )

    private val endings = listOf(
        "ами", "ями", "ого", "его", "ому", "ему", "ыми", "ими", "иях", "иям", "ией", "ием",
        "ая", "яя", "ое", "ее", "ые", "ие", "ой", "ей", "ом", "ем", "ов", "ев", "ах", "ях",
        "ам", "ям", "ия", "ий", "ый", "а", "я", "у", "ю", "ы", "и", "е", "о", "ь"
    )

    private val parenRegex = Regex("\\([^)]*\\)")
    private val nonWordRegex = Regex("[^\\p{L}\\p{N}]+")
    private val spacesRegex = Regex("\\s+")

    private fun stem(word: String): String {
        stemAliases[word]?.let { return it }
        if (word.length <= 4) return word
        for (suffix in endings) {
            if (word.endsWith(suffix) && word.length - suffix.length >= 3) {
                return word.dropLast(suffix.length)
            }
        }
        return word
    }

    private fun matchTokens(text: String): List<String> {
        val rawWords = normalized(text).split(nonWordRegex)
        val result = ArrayList<String>()
        for (word in rawWords) {
            if (word.isEmpty() || word in stopWords) continue
            val st = stem(word)
            if (st.isNotEmpty() && st !in result) result.add(st)
        }
        return result
    }

    private fun tokensMatch(a: String, b: String): Boolean =
        a == b || (a.length >= 4 && b.startsWith(a)) || (b.length >= 4 && a.startsWith(b))

    private fun strippedBase(text: String): String {
        var cleaned = parenRegex.replace(text, " ").replace(spacesRegex, " ").trim()
        if (cleaned.endsWith(" u")) cleaned = cleaned.dropLast(2).trim()
        return cleaned
    }

    /// Подбирает ближайшее базовое упражнение из справочника по короткому или разговорному названию.
    fun matchBuiltIn(name: String): LibraryExercise? {
        val full = normalized(name)
        byName[full]?.let { return it }
        val base = if (" · " in full) normalized(full.substringBefore(" · ")) else full
        val stripped = strippedBase(base)
        for (key in listOf(full, base, stripped)) {
            if (key.isEmpty()) continue
            byName[key]?.let { return it }
            detailAliases[key]?.let { alias -> byName[normalized(alias)]?.let { return it } }
        }
        val q = matchTokens(stripped)
        if (q.isEmpty()) return null
        val allowSuperset = "суперсет" in full || "+" in full
        val qPrimary = q.filter { it in primaryRoots }
        var best: LibraryExercise? = null
        var bestScore = 0.0
        for (item in indexed) {
            if (item.isSuperset && !allowSuperset) continue
            val nameT = item.nameTokens
            if (nameT.isEmpty()) continue
            val allT = nameT + item.auxTokens
            if (qPrimary.isNotEmpty() && qPrimary.none { p -> allT.any { tokensMatch(p, it) } }) continue
            var nameHitCount = 0
            var matchedWeight = 0.0
            var totalWeight = 0.0
            var coverageHit = 0.0
            var coverageDenom = 0.0
            for (qt in q) {
                val isPrimary = qt in primaryRoots
                val isSoft = qt in softModifiers
                val weight = if (isPrimary) 2.2 else if (qt == "наклон") 1.6 else if (isSoft) 1.15 else 1.0
                totalWeight += weight
                val covUnit = if (isSoft) 0.45 else 1.0
                if (nameT.any { tokensMatch(qt, it) }) {
                    nameHitCount++
                    matchedWeight += weight
                    coverageHit += covUnit
                    coverageDenom += covUnit
                } else if (item.auxTokens.any { tokensMatch(qt, it) }) {
                    matchedWeight += weight * 0.7
                    coverageHit += covUnit
                    coverageDenom += covUnit
                } else {
                    coverageDenom += covUnit
                }
            }
            if (nameHitCount == 0 || coverageDenom <= 0.0) continue
            val rawCov = coverageHit / coverageDenom
            if (rawCov < 0.65) continue
            val cHit = nameT.count { ct -> q.any { tokensMatch(it, ct) } }
            val cCov = cHit.toDouble() / nameT.size.toDouble()
            if (q.size == 1 && cCov < 0.34) continue
            val wCov = matchedWeight / totalWeight
            val score = wCov * 3.0 + rawCov * 1.5 + cCov * 2.0 + minOf(nameHitCount, 4) * 0.25 - nameT.size * 0.02
            if (score > bestScore) {
                bestScore = score
                best = item.exercise
            }
        }
        return best
    }

    private fun canonicalKey(key: String): String {
        byName[key]?.let { return normalized(it.name) }
        detailAliases[key]?.let { return normalized(it) }
        matchBuiltIn(key)?.let { return normalized(it.name) }
        return key
    }

    fun detailKey(name: String): String {
        val full = normalized(name)
        val sep = full.indexOf(" · ")
        if (sep >= 0) {
            val base = normalized(full.substring(0, sep))
            val suffix = normalized(full.substring(sep + 3))
            val canonical = canonicalKey(base)
            return if (suffix in programSuffixes) canonical else "$canonical · $suffix"
        }
        return canonicalKey(full)
    }

    fun detail(name: String, custom: List<LibraryExercise>): LibraryExercise {
        val full = normalized(name)
        byName[full]?.let { return it }
        matchBuiltIn(name)?.let { return it.copy(name = name) }
        custom.firstOrNull { normalized(it.name) == full }?.let { return it }
        val key = detailKey(name)
        return LibraryExercise("my-" + key, name)
    }

    fun find(name: String, custom: List<LibraryExercise> = emptyList()): LibraryExercise? {
        val key = normalized(name)
        return custom.firstOrNull { normalized(it.name) == key } ?: byName[key]
    }

    /// Поиск по словам в любом порядке: «жим гант» найдёт «Жим гантелей лёжа».
    fun filter(items: List<LibraryExercise>, query: String, group: String?, equipment: String?): List<LibraryExercise> {
        val words = normalized(query).split(' ').filter { it.isNotEmpty() }
        return items.filter { item ->
            if (group != null && item.group != group && group !in item.secondary) return@filter false
            if (equipment != null && item.equipment != equipment) return@filter false
            val name = normalized(item.name)
            words.all { name.contains(it) }
        }
    }

    /// Разделы по группам мышц в порядке файла. При фильтре по мышце
    /// упражнение со второстепенной мышцей идёт в её раздел.
    fun sections(items: List<LibraryExercise>, group: String? = null): List<Pair<Option, List<LibraryExercise>>> {
        val order = groups + Option("other", "Другое")
        val grouped = items.groupBy { item ->
            group ?: if (order.any { it.id == item.group }) item.group else "other"
        }
        return order.mapNotNull { option -> grouped[option.id]?.takeIf { it.isNotEmpty() }?.let { option to it } }
    }
}

// MARK: - Шаблоны тренировок

/// Подход шаблона. Ноль килограммов — вес возьмётся из прошлого раза.
@Serializable
data class TemplateSet(val weight: Double, val reps: Int)

@Serializable
data class TemplateExercise(
    val id: String = "tx-" + newNutritionId(),
    val name: String,
    val restSeconds: Int = 120,
    val sets: List<TemplateSet> = List(3) { TemplateSet(0.0, 10) }
) {
    /// Упражнение для тренировки: подходов столько, сколько строк; вес — из
    /// первой строки, где он вписан, иначе из истории.
    val prescription: ExercisePrescription
        get() {
            val reps = sets.firstOrNull()?.reps ?: 10
            val weight = sets.firstOrNull { it.weight > 0 }?.weight
            return ExercisePrescription(
                name = name,
                sets = maxOf(sets.size, 1),
                reps = "$reps",
                load = weight?.let { LoadPrescription.Kilograms(it) } ?: LoadPrescription.RepRange("$reps"),
                id = id
            )
        }
}

/// Своя тренировка, как в REBRN. Запускается в любой день и не трогает
/// программу: подходы идут в историю, рекорды и серию.
@Serializable
data class WorkoutTemplate(
    val id: String = newNutritionId(),
    val name: String,
    val exercises: List<TemplateExercise> = emptyList(),
    /// Показывать в профиле — тогда шаблон видят в «Сообществе».
    val isShared: Boolean = false,
    val createdAt: Instant = Instant.now()
) {
    val setCount: Int get() = exercises.sumOf { it.sets.size }

    /// «7 упр · 20 подх» — как в списке REBRN.
    val summary: String get() = "${exercises.size} упр · $setCount подх"

    fun groups(custom: List<LibraryExercise> = emptyList()): List<String> =
        exercises.mapNotNull { ExerciseLibrary.find(it.name, custom)?.group }
            .map { ExerciseLibrary.groupTitle(it) }
            .distinct()

    /// Копия под своим именем — из каталога, сообщества или «Дублировать».
    fun duplicate(named: String? = null): WorkoutTemplate = WorkoutTemplate(
        name = named ?: name,
        exercises = exercises.map { TemplateExercise(name = it.name, restSeconds = it.restSeconds, sets = it.sets) }
    )

    companion object {
        /// Программа из чужого профиля: «4 × 8», «80 кг» — в подходы шаблона.
        fun from(title: String, exercises: List<SocialProgramExercise>): WorkoutTemplate = WorkoutTemplate(
            name = title,
            exercises = exercises.map { item ->
                val reps = Regex("\\d+").find(item.reps)?.value?.toIntOrNull() ?: 10
                val weight = Regex("\\d+(?:[.,]\\d+)?").find(item.load)?.value?.replace(',', '.')?.toDoubleOrNull() ?: 0.0
                TemplateExercise(name = item.name, sets = List(item.sets.coerceIn(1, 10)) { TemplateSet(weight, reps) })
            }
        )
    }
}

/// Упражнение программы из чужого профиля — то, что приходит с сервера.
data class SocialProgramExercise(val name: String, val sets: Int, val reps: String, val load: String)

/// Готовые тренировки — вкладка «Каталог». Как на iOS — `TemplateCatalog`.
object TemplateCatalog {
    private fun ex(name: String, sets: Int, reps: Int, rest: Int = 120) =
        TemplateExercise(id = "cat-$name", name = name, restSeconds = rest, sets = List(sets) { TemplateSet(0.0, reps) })

    private val epoch: Instant = Instant.EPOCH

    val all: List<WorkoutTemplate> = listOf(
        WorkoutTemplate("catalog-fullbody-a", "Фулбади A", listOf(
            ex("Приседания со штангой", 3, 8, 180), ex("Жим штанги лёжа", 3, 8, 180),
            ex("Тяга штанги в наклоне", 3, 10), ex("Жим гантелей сидя", 3, 10),
            ex("Сгибание ног лёжа", 3, 12, 90), ex("Подъём гантелей на бицепс", 2, 12, 90),
            ex("Планка", 3, 45, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-fullbody-b", "Фулбади B", listOf(
            ex("Становая тяга", 3, 5, 180), ex("Жим штанги стоя", 3, 8, 150),
            ex("Тяга верхнего блока", 3, 10), ex("Жим ногами", 3, 12),
            ex("Разведение гантелей лёжа", 3, 12, 90), ex("Разгибания на блоке с канатом", 3, 12, 90),
            ex("Подъём ног в висе", 3, 12, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-fullbody-c", "Фулбади C", listOf(
            ex("Фронтальные приседания", 3, 8, 180), ex("Жим гантелей на наклонной", 3, 10),
            ex("Подтягивания", 3, 8), ex("Румынская тяга", 3, 10, 150),
            ex("Махи гантелями в стороны", 3, 15, 60), ex("Молотки с гантелями", 3, 12, 90),
            ex("Подъём на носки стоя", 3, 15, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-upper", "Верх", listOf(
            ex("Жим штанги лёжа", 4, 6, 180), ex("Тяга штанги в наклоне", 4, 8, 150),
            ex("Жим гантелей сидя", 3, 10), ex("Тяга верхнего блока", 3, 10),
            ex("Подъём штанги на бицепс", 3, 10, 90), ex("Французский жим лёжа", 3, 10, 90)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-lower", "Низ", listOf(
            ex("Приседания со штангой", 4, 6, 180), ex("Румынская тяга", 3, 8, 150),
            ex("Жим ногами", 3, 12), ex("Сгибание ног сидя", 3, 12, 90),
            ex("Подъём на носки стоя", 4, 12, 60), ex("Скручивания на блоке стоя на коленях", 3, 15, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-push", "Жим", listOf(
            ex("Жим штанги лёжа", 4, 8, 180), ex("Жим гантелей на наклонной", 3, 10),
            ex("Жим штанги стоя", 3, 8, 150), ex("Сведение в кроссовере", 3, 12, 90),
            ex("Махи гантелями в стороны", 4, 15, 60), ex("Разгибания на верхнем блоке", 3, 12, 90)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-pull", "Тяга", listOf(
            ex("Становая тяга", 3, 5, 180), ex("Подтягивания", 4, 8, 150),
            ex("Тяга горизонтального блока", 3, 10), ex("Тяга каната к лицу", 3, 15, 60),
            ex("Подъём штанги на бицепс", 3, 10, 90), ex("Молотки с гантелями", 3, 12, 90)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-legs", "Ноги", listOf(
            ex("Приседания со штангой", 4, 8, 180), ex("Жим ногами", 3, 12),
            ex("Румынская тяга", 3, 10, 150), ex("Разгибания ног в тренажёре", 3, 15, 90),
            ex("Сгибание ног лёжа", 3, 12, 90), ex("Подъём на носки сидя", 4, 15, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-arms", "Руки", listOf(
            ex("Жим лёжа узким хватом", 3, 8, 150), ex("Подъём EZ-грифа на бицепс", 3, 10, 90),
            ex("Французский жим лёжа", 3, 10, 90), ex("Молотки с гантелями", 3, 12, 90),
            ex("Разгибания на блоке с канатом", 3, 12, 60), ex("Сгибания на нижнем блоке", 3, 15, 60)
        ), createdAt = epoch),
        WorkoutTemplate("catalog-home", "Дома без железа", listOf(
            ex("Отжимания", 4, 15, 60), ex("Приседания с выпрыгиванием", 4, 15, 60),
            ex("Австралийские подтягивания", 3, 12, 60), ex("Выпады в ходьбе", 3, 20, 60),
            ex("Обратные отжимания от скамьи", 3, 15, 60), ex("Планка", 3, 60, 45),
            ex("Бёрпи", 3, 10, 60)
        ), createdAt = epoch)
    )
}

// MARK: - Свободная тренировка

/// Упражнение свободной тренировки — простыми полями, одинаковыми с iOS.
@Serializable
data class FreeExercise(
    val id: String,
    val name: String,
    val sets: Int,
    val reps: String,
    val kilograms: Double? = null
) {
    val prescription: ExercisePrescription
        get() = ExercisePrescription(
            name = name,
            sets = sets,
            reps = reps,
            load = kilograms?.let { LoadPrescription.Kilograms(it) } ?: LoadPrescription.RepRange(reps),
            id = id
        )

    companion object {
        fun of(prescription: ExercisePrescription) = FreeExercise(
            id = prescription.key,
            name = prescription.name,
            sets = prescription.sets,
            reps = prescription.reps,
            kilograms = (prescription.load as? LoadPrescription.Kilograms)?.value
        )
    }
}

/// Тренировка вне программы: из своего шаблона, каталога или пустая.
/// Живёт в «нулевой неделе»: ключ подходов — `free-N`, программа его не видит.
@Serializable
data class FreeWorkoutDay(
    val number: Int,
    val title: String,
    val templateID: String? = null,
    val date: Instant,
    val exercises: List<FreeExercise> = emptyList(),
    val completed: Boolean = false
) {
    val plan: WorkoutDayPlan
        get() = WorkoutDayPlan(ProgramProfile.freeKey(number), number, title, exercises.map { it.prescription })

    fun epochDay(zone: ZoneId = ZoneId.systemDefault()): Long = date.atZone(zone).toLocalDate().toEpochDay()
}

// MARK: - Профиль

fun ProgramProfile.freeDay(number: Int): FreeWorkoutDay? = freeWorkouts.firstOrNull { it.number == number }

/// Свободные тренировки неделей плана — для истории и рекордов.
val ProgramProfile.freeWeekPlan: WorkoutWeekPlan?
    get() = if (freeWorkouts.isEmpty()) null
    else WorkoutWeekPlan(ProgramProfile.FREE_WEEK, freeWorkouts.map { it.plan })

/// Недели, по которым читается история: программа и свободные тренировки.
val ProgramProfile.historyWeeks: List<WorkoutWeekPlan>
    get() = freeWeekPlan?.let { workoutPlan.weeks + it } ?: workoutPlan.weeks

/// День по неделе и номеру — и в программе, и среди свободных.
fun ProgramProfile.dayPlan(week: Int, day: Int): WorkoutDayPlan? =
    if (week == ProgramProfile.FREE_WEEK) freeDay(day)?.plan
    else workoutPlan.weeks.firstOrNull { it.number == week }?.days?.firstOrNull { it.number == day }

/// Подпись дня в истории: «Неделя 3, день 2» или название своей тренировки.
fun ProgramProfile.historyTitle(week: Int, day: Int): String =
    if (week == ProgramProfile.FREE_WEEK) freeDay(day)?.title ?: "Своя тренировка" else "Неделя $week, день $day"

/// Начинает свободную тренировку: день появляется сразу, чтобы подходы
/// писались по ходу. Возвращает профиль с днём и саму тренировку.
fun ProgramProfile.startFreeWorkout(
    title: String,
    exercises: List<ExercisePrescription>,
    templateID: String? = null,
    now: Instant = Instant.now(),
    zone: ZoneId = ZoneId.systemDefault()
): Pair<ProgramProfile, ScheduledWorkout> {
    val number = (freeWorkouts.maxOfOrNull { it.number } ?: 0) + 1
    val day = FreeWorkoutDay(number, title, templateID, now, exercises.map { FreeExercise.of(it) })
    val date = now.atZone(zone).toLocalDate()
    val workout = ScheduledWorkout(
        week = ProgramProfile.FREE_WEEK,
        day = day.plan,
        date = date,
        weekday = RuDate.weekdayOf(date),
        isCompleted = false
    )
    return copy(freeWorkouts = freeWorkouts + day, workoutNotes = workoutNotes - ProgramProfile.freeKey(number)) to workout
}

fun ProgramProfile.startWorkout(template: WorkoutTemplate, now: Instant = Instant.now()): Pair<ProgramProfile, ScheduledWorkout> =
    startFreeWorkout(template.name, template.exercises.map { it.prescription }, template.id, now)

/// Отменили свободную тренировку, которую ещё не закончили, — её как не было.
fun ProgramProfile.discardFreeWorkout(number: Int): ProgramProfile {
    val day = freeDay(number) ?: return this
    if (day.completed) return this
    return deleteFreeWorkout(number)
}

/// Удаляет закрытую свободную тренировку из истории целиком.
fun ProgramProfile.deleteFreeWorkout(number: Int): ProgramProfile {
    val key = ProgramProfile.freeKey(number)
    return copy(
        setLog = setLog.filterKeys { !it.startsWith("$key|") },
        setProgress = setProgress.filterKeys { !it.startsWith("$key|") },
        completionLog = completionLog.filterNot { it.key == key },
        workoutNotes = workoutNotes - key,
        freeWorkouts = freeWorkouts.filterNot { it.number == number }
    )
}

/// Отметка свободной тренировки: в историю — запись с датой, а дни программы
/// и «последняя тренировка» очереди не трогаются.
fun ProgramProfile.setFreeCompleted(
    number: Int,
    done: Boolean,
    now: Instant = Instant.now(),
    durationSeconds: Int? = null,
    effort: String? = null,
    zone: ZoneId = ZoneId.systemDefault()
): ProgramProfile {
    val day = freeDay(number) ?: return this
    val key = ProgramProfile.freeKey(number)
    val rest = completionLog.filterNot { it.key == key }
    val updated = freeWorkouts.map {
        if (it.number != number) it else it.copy(completed = done, date = if (done) now else it.date)
    }
    if (!done) return copy(freeWorkouts = updated, completionLog = rest)
    val record = CompletionRecord(
        key = key,
        epochDay = now.atZone(zone).toLocalDate().toEpochDay(),
        week = ProgramProfile.FREE_WEEK,
        day = day.number,
        durationSeconds = durationSeconds,
        effort = effort
    )
    return copy(freeWorkouts = updated, completionLog = rest + record)
}

/// Замена упражнения в свободной тренировке — прямо в её дне, без правок программы.
fun ProgramProfile.replaceFreeExercise(number: Int, old: ExercisePrescription, name: String): Pair<ProgramProfile, ExercisePrescription> {
    val fresh = ExercisePrescription(name = name, sets = old.sets, reps = old.reps, load = LoadPrescription.RepRange(old.reps), id = "tx-" + newNutritionId())
    val updated = freeWorkouts.map { day ->
        if (day.number != number) day
        else {
            val index = day.exercises.indexOfFirst { it.id == old.key }
            val list = if (index >= 0) day.exercises.toMutableList().also { it[index] = FreeExercise.of(fresh) }
            else day.exercises + FreeExercise.of(fresh)
            day.copy(exercises = list)
        }
    }
    return copy(freeWorkouts = updated) to fresh
}

/// Добавляет упражнения в идущую свободную тренировку.
fun ProgramProfile.appendFreeExercises(number: Int, list: List<ExercisePrescription>): ProgramProfile =
    copy(freeWorkouts = freeWorkouts.map { day ->
        if (day.number != number) day else day.copy(exercises = day.exercises + list.map { FreeExercise.of(it) })
    })

// MARK: Шаблоны и свои упражнения

fun ProgramProfile.saveTemplate(template: WorkoutTemplate): ProgramProfile =
    if (workoutTemplates.any { it.id == template.id }) copy(workoutTemplates = workoutTemplates.map { if (it.id == template.id) template else it })
    else copy(workoutTemplates = workoutTemplates + template)

fun ProgramProfile.deleteTemplate(id: String): ProgramProfile = copy(workoutTemplates = workoutTemplates.filterNot { it.id == id })

fun ProgramProfile.saveCustomExercise(exercise: LibraryExercise): ProgramProfile =
    if (customExercises.any { it.id == exercise.id }) copy(customExercises = customExercises.map { if (it.id == exercise.id) exercise else it })
    else copy(customExercises = listOf(exercise) + customExercises)

fun ProgramProfile.deleteCustomExercise(id: String): ProgramProfile = copy(customExercises = customExercises.filterNot { it.id == id })

val ProgramProfile.exerciseLibrary: List<LibraryExercise> get() = ExerciseLibrary.all(customExercises)

/// Сегодняшний день — для подписи в истории по дате начала.
fun FreeWorkoutDay.localDate(zone: ZoneId = ZoneId.systemDefault()): LocalDate = date.atZone(zone).toLocalDate()
