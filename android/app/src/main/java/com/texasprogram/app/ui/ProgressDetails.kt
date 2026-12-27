package com.texasprogram.app.ui

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.texasprogram.app.model.*
import com.texasprogram.app.data.NutritionStore
import com.texasprogram.app.service.SocialService
import com.texasprogram.app.service.WeeklyReminder
import kotlinx.coroutines.*
import java.io.File
import java.time.*
import java.time.format.DateTimeFormatter
import androidx.compose.ui.graphics.Color

internal enum class Detail(val title: String) {
    GOAL("Моя цель"), WEEK("Итоги недели"), BODY("Моё тело"), LEAGUE("Лига")
}

private fun share(ctx: Context, text: String) {
    ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, text)
    }, "Поделиться"))
}

@Composable
private fun Heading(label: String) = Text(label, color = Theme.ink, fontWeight = FontWeight.Bold, fontSize = 21.sp)

@Composable
private fun Line(label: String) = Text(label, color = Theme.ink.copy(alpha = .85f), fontSize = 15.sp)

@Composable
private fun Field(label: String, value: String, onChange: (String) -> Unit) {
    OutlinedTextField(value, onChange, modifier = Modifier.fillMaxWidth(), singleLine = true,
        label = { Text(label, color = Theme.ink) },
        colors = OutlinedTextFieldDefaults.colors(focusedTextColor = Theme.ink, unfocusedTextColor = Theme.ink,
            focusedBorderColor = Theme.accent, unfocusedBorderColor = Theme.ink.copy(alpha = .4f)))
}

@Composable
private fun Meter(value: Double) {
    Box(Modifier.fillMaxWidth().height(9.dp).background(Theme.ink.copy(alpha = .12f), RoundedCornerShape(8.dp))) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(value.coerceIn(0.0, 1.0).toFloat()).background(Theme.accent, RoundedCornerShape(8.dp)))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ProgressDetail(detail: Detail, profile: ProgramProfile, close: () -> Unit,
                            map: () -> Unit = {}, measures: () -> Unit = {}) {
    val context = LocalContext.current
    val prefs = remember(profile.id) { WeeklyReminder.prefs(context, profile.id) }
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(onDismissRequest = close, sheetState = sheet, containerColor = Theme.canvas) {
        key(profile.id, detail) {
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).imePadding().padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Heading(detail.title)
                    TextButton(onClick = close) { Text("Закрыть", color = Theme.accent) }
                }
                when (detail) {
                    Detail.GOAL -> GoalEditor(profile, prefs)
                    Detail.WEEK -> WeekReport(profile, prefs)
                    Detail.BODY -> BodyDetails(profile, map, measures)
                    Detail.LEAGUE -> League(profile, prefs)
                }
                Spacer(Modifier.height(20.dp))
            }
        }
    }
}

private fun String.amount() = trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it in 0.0..100000.0 }
private fun LocalDate.shortDate() = format(DateTimeFormatter.ofPattern("dd.MM.yyyy"))

private val goalTypes = listOf("Жим лёжа", "Вес тела", "Подтягивания", "До соревнований")
private data class GoalStatus(val start: Long, val end: Long, val initial: Double, val target: Double,
                              val current: Double, val fraction: Double, val unit: String)

private fun goalStatus(p: ProgramProfile, prefs: SharedPreferences, today: LocalDate, kind: Int): GoalStatus? {
    if (kind !in goalTypes.indices) return null
    val start = prefs.getLong("start", today.toEpochDay())
    val end = prefs.getLong("end", start)
    val a = prefs.getString("initial", null)?.amount() ?: return null
    val b = prefs.getString("goal", null)?.amount() ?: return null
    val since = prefs.getLong("since", start)
    val base = prefs.getString("manual", null)?.amount() ?: a
    val logs = p.completionLog.filter { it.epochDay in since..today.toEpochDay() }
    val current = when (kind) {
        0 -> maxOf(base, logs.mapNotNull { it.actualBench }.maxOrNull() ?: 0.0)
        1 -> p.bodyWeightSeries.lastOrNull { it.epochDay >= since }?.weight ?: base
        2 -> {
            val names = PersonalRecords.names(p)
            val sets = TrainingRecap.setsByDay(p.setLog)
            maxOf(base, logs.flatMap { sets[it.key].orEmpty().filterKeys { key ->
                (names[key] ?: key).contains("подтяг", true)
            }.values.flatten() }.maxOfOrNull { it.reps }?.toDouble() ?: 0.0)
        }
        else -> logs.count { it.epochDay <= end }.toDouble()
    }
    if (a == b) return null
    val fraction = (current - a) / (b - a)
    val unit = listOf("кг", "кг", "повт.", "трен.")[kind]
    return GoalStatus(start, end, a, b, current, fraction, unit)
}

@Composable
internal fun GoalPreview(profile: ProgramProfile, detail: Detail?, open: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember(profile.id) { WeeklyReminder.prefs(context, profile.id) }
    val today = LocalDate.now()
    val kind = prefs.getInt("kind", 0)
    val status = remember(profile, detail, today, kind) { goalStatus(profile, prefs, today, kind) }
    CardView(modifier = Modifier.clip(RoundedCornerShape(18.dp)).clickable(onClick = open), padding = 16.dp, spacing = 9.dp) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Моя цель", fontSize = 15.sp, color = Theme.ink, fontWeight = FontWeight.Bold)
            Text("›", color = Theme.textSecondary, fontSize = 18.sp)
        }
        if (status != null) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(goalTypes[kind], Modifier.weight(1f), fontSize = 13.sp, color = Theme.textSecondary)
                Text(formatWeight(status.current) + " / " + formatWeight(status.target) + " " + com.texasprogram.app.service.L(status.unit),
                    color = Theme.ink, fontSize = 13.sp)
            }
            Meter(status.fraction)
        }
    }
}

@Composable
private fun GoalEditor(p: ProgramProfile, prefs: SharedPreferences) {
    val today = LocalDate.now()
    val types = goalTypes
    var kind by remember { mutableIntStateOf(prefs.getInt("kind", 0)) }
    var editing by remember { mutableStateOf(!prefs.contains("goal")) }
    var initial by remember { mutableStateOf("") }
    var target by remember { mutableStateOf("") }
    var update by remember { mutableStateOf("") }
    var deadline by remember { mutableStateOf(today.plusMonths(3)) }
    val context = LocalContext.current
    if (editing) {
        types.forEachIndexed { index, name ->
            NutritionButton(name, primary = index == kind) { kind = index }
        }
        if (kind == 3) {
            NutritionButton(deadline.shortDate(), primary = false) {
                val picker = android.app.DatePickerDialog(context, { _, y, m, d -> deadline = LocalDate.of(y, m + 1, d) },
                    deadline.year, deadline.monthValue - 1, deadline.dayOfMonth)
                picker.datePicker.minDate = System.currentTimeMillis()
                picker.show()
            }
        } else Field(if (kind == 2) "Сейчас, повторений" else "Сейчас, кг", initial) { initial = it }
        Field(when (kind) { 2 -> "Цель, повторений"; 3 -> "Число тренировок"; else -> "Цель, кг" }, target) { target = it }
        val a = if (kind == 3) 0.0 else initial.amount()
        val b = target.amount()
        val valid = a != null && b != null && b > 0 && b != a &&
            (if (kind == 1) a > 0 else b > a) && (kind < 2 || (a % 1 == 0.0 && b % 1 == 0.0))
        NutritionButton("Сохранить цель", enabled = valid) {
            prefs.edit().putString("goal", b.toString()).putString("initial", a.toString()).putInt("kind", kind)
                .putLong("start", today.toEpochDay()).putLong("end", deadline.toEpochDay())
                .remove("manual").remove("since").remove("goalHistory").apply()
            update = ""
            editing = false
        }
        if (prefs.contains("goal")) NutritionButton("Отмена", primary = false) {
            kind = prefs.getInt("kind", 0)
            editing = false
        }
        return
    }
    val (start, end, a, b, current, fraction, unit) = goalStatus(p, prefs, today, kind) ?: return
    HighlightCard {
        Line(types[kind])
        Heading("${formatWeight(current)} из ${formatWeight(b)} $unit")
        Meter(fraction)
        val observations = prefs.getString("goalHistory", "").orEmpty().split(",").mapNotNull { it.amount() }
        val trend = listOf(a) + when (kind) {
            0 -> p.completionLog.filter { it.epochDay >= start }.sortedBy { it.epochDay }.mapNotNull { it.actualBench }
            1 -> p.bodyWeightSeries.filter { it.epochDay >= start }.map { it.weight }
            3 -> (1..current.toInt()).map { it.toDouble() }
            else -> emptyList()
        } + observations + current
        val samples = trend.takeLast(60)
        val low = samples.minOrNull() ?: a
        val high = samples.maxOrNull() ?: b
        val tint = Theme.accent
        Canvas(Modifier.fillMaxWidth().height(78.dp).padding(5.dp)) {
            val points = samples.mapIndexed { i, value ->
                Offset(size.width * i / (samples.size - 1), if (high == low) size.height / 2 else size.height * ((high - value) / (high - low)).toFloat())
            }
            points.zipWithNext().forEach { (from, to) -> drawLine(tint, from, to, strokeWidth = 3.dp.toPx()) }
            drawCircle(tint, 4.dp.toPx(), points.last())
        }
        val step = if (kind == 0) 2.5 else 1.0
        val next = if (a < b) minOf(b, current + step) else maxOf(b, current - step)
        Line(if (fraction >= 1) "Цель достигнута" else "Следующий рубеж — ${formatWeight(next)} $unit")
        if (kind == 3) Line("Дата соревнований · ${LocalDate.ofEpochDay(end).shortDate()}")
        val elapsed = today.toEpochDay() - start
        if (elapsed >= 7 && fraction > 0 && fraction < 1 && elapsed / fraction < 36500)
            Line("Прогноз · ${LocalDate.ofEpochDay(start + (elapsed / fraction).toLong()).shortDate()}")
    }
    if (kind != 3) {
        Field("Уточнить результат, $unit", update) { update = it }
        val value = update.amount()
        NutritionButton("Записать", enabled = value != null && (kind != 1 || value > 0) && (kind != 2 || value % 1 == 0.0)) {
            val history = (prefs.getString("goalHistory", "").orEmpty().split(",").filter { it.isNotBlank() } + value.toString()).takeLast(60)
            prefs.edit().putString("goalHistory", history.joinToString(",")).putString("manual", value.toString()).putLong("since", today.toEpochDay() + 1).apply()
            update = ""
        }
    }
    NutritionButton("Выбрать другую цель", primary = false) { editing = true }
}
@Composable
private fun WeekReport(p: ProgramProfile, prefs: SharedPreferences) {
    val context = LocalContext.current
    var previous by rememberSaveable { mutableStateOf(false) }
    val today = LocalDate.now()
    val start = today.minusDays(today.dayOfWeek.value - 1L + if (previous) 7L else 0L)
    val end = minOf(today, start.plusDays(6))
    val range = start.toEpochDay()..end.toEpochDay()
    val logs = p.completionLog.filter { it.epochDay in range }
    val earlier = p.completionLog.filter { it.epochDay in (range.first - 7) until range.first }
    val scope = rememberCoroutineScope()
    val store = NutritionStore.get(context)
    val zone = ZoneId.systemDefault()
    val report = remember(p, start, end, store.data, store.profileId) {
        buildList<String> {
            add("STRAIN · ${start.shortDate()} — ${end.shortDate()}")
            add("Тренировок — ${logs.size} · ${logs.sumOf { it.durationSeconds ?: 0 } / 60} мин")
            add("Тоннаж · ${formatWeight(logs.sumOf { p.tonnage(it.key) })} кг")
            fun lift(name: String, get: (CompletionRecord) -> Double?) {
                val weight = logs.mapNotNull(get).maxOrNull() ?: return
                val old = earlier.mapNotNull(get).maxOrNull()?.let { formatWeight(it) + " → " }.orEmpty()
                add("$name · $old${formatWeight(weight)} кг")
            }
            lift("Жим лёжа") { it.actualBench }
            lift("Присед") { it.actualSquat }
            lift("Тяга") { it.actualDeadlift }
            val records = PersonalRecords.records(p).filter { Instant.ofEpochMilli(it.date.toLong()).atZone(zone).toLocalDate().toEpochDay() in range }
            if (records.isNotEmpty()) add("Рекорды · " + records.take(4).joinToString { it.name + " " + formatWeight(it.weight) + " кг" })
            val mass = p.bodyWeightSeries.filter { it.epochDay in range }
            if (mass.isNotEmpty()) add("Вес тела · ${formatWeight(mass.first().weight)} → ${formatWeight(mass.last().weight)} кг")
            if (store.profileId == p.id) {
                val meals = store.data.entries.groupBy { it.date.atZone(zone).toLocalDate().toEpochDay() }.filterKeys { it in range }
                if (meals.isNotEmpty()) {
                    val food = meals.values.flatten()
                    add("В среднем за день · ${(food.sumOf { it.nutrients.kcal } / meals.size).toInt()} ккал · ${(food.sumOf { it.nutrients.protein } / meals.size).toInt()} г белка")
                }
            }
            val sets = TrainingRecap.setsByDay(p.setLog)
            val names = PersonalRecords.names(p)
            val groups = mutableMapOf<String, Int>()
            for (record in logs) for ((key, entries) in sets[record.key].orEmpty()) {
                for (muscle in MuscleRecoveryEngine.regions(names[key] ?: key, p.customExercises).primary) {
                    groups[muscle.title] = (groups[muscle.title] ?: 0) + entries.size
                }
            }
            groups.entries.sortedByDescending { it.value }.take(3).forEach { add("${it.key} · ${it.value} подх.") }
            val goal = p.weekGoal(end)
            add(if (goal.first >= goal.second) "Цель недели выполнена" else "Тренировочные дни · ${goal.first} из ${goal.second}")
        }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        NutritionButton("Эта неделя", Modifier.weight(1f), primary = !previous) { previous = false }
        NutritionButton("Прошлая", Modifier.weight(1f), primary = previous) { previous = true }
    }
    HighlightCard {
        for (i in 0..6) {
            val day = start.plusDays(i.toLong())
            val volume = logs.filter { it.epochDay == day.toEpochDay() }.sumOf { p.tonnage(it.key) }
            val max = logs.groupBy { it.epochDay }.values.maxOfOrNull { rows -> rows.sumOf { p.tonnage(it.key) } } ?: 0.0
            Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                Text(listOf("Пн","Вт","Ср","Чт","Пт","Сб","Вс")[i], Modifier.width(36.dp), color = Theme.ink)
                Box(Modifier.weight(1f)) { Meter(if (max > 0) volume / max else 0.0) }
                if (volume > 0) Line("  ${formatWeight(volume)} кг")
            }
        }
        report.forEach { Line(it) }
        NutritionButton("Поделиться итогами") {
            val counts = List(7) { i -> logs.count { it.epochDay == range.first + i } }
            val prior = List(7) { i -> earlier.count { it.epochDay == range.first + i - 7 } }
            scope.launch {
                WorkoutShareCard.renderAndShare(context, "Итоги недели", "strain-week.png") {
                    weekPoster(report, counts, prior)
                }
            }
        }
    }
    var enabled by remember { mutableStateOf(prefs.getBoolean("weekly", false)) }
    fun set(value: Boolean) {
        enabled = value
        prefs.edit().putBoolean("weekly", value).apply()
        WeeklyReminder.schedule(context, p.id)
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { set(it) }
    Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
        Text("Напомнить в воскресенье в 20:00", Modifier.weight(1f), color = Theme.ink)
        Switch(checked = enabled, onCheckedChange = {
            if (it && android.os.Build.VERSION.SDK_INT >= 33) permission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
            else set(it)
        })
    }
}

@Composable
private fun League(p: ProgramProfile, prefs: SharedPreferences) {
    val context = LocalContext.current
    val today = LocalDate.now()
    val start = Season.start(today)
    val season = start.toString()
    val tiers = listOf("Бронза", "Серебро", "Золото", "Алмаз", "Элита", "Легенда")
    val score = remember(p, today) {
        val records = p.completionLog.filter { it.epochDay in start.toEpochDay()..today.toEpochDay() }.sortedBy { it.epochDay }
        val days = records.map { (it.epochDay - start.toEpochDay()).toInt() }.toSet()
        val met = records.any { p.weekGoal(LocalDate.ofEpochDay(it.epochDay)).let { goal -> goal.first >= goal.second } }
        val improved = listOf(records.mapNotNull { it.actualBench }, records.mapNotNull { it.actualSquat }, records.mapNotNull { it.actualDeadlift })
            .any { values -> values.isNotEmpty() && values.any { it > values.first() } }
        Season.points(days, improved, met)
    }
    val tier = minOf(5, score / 25)
    val award = "award-$season"
    val best = maxOf(tier, prefs.getInt(award, 0))
    LaunchedEffect(award, best) { prefs.edit().putInt(award, best).apply() }
    var nick by remember { mutableStateOf(prefs.getString("nickname", p.name).orEmpty().replace('|',' ').take(40)) }
    var input by remember { mutableStateOf("") }
    var error by remember { mutableStateOf(false) }
    var friends by remember(season) {
        mutableStateOf(prefs.getStringSet("friends", emptySet()).orEmpty().mapNotNull { Season.parse(it, season) }.toMap())
    }
    HighlightCard {
        Line("Сезон · ${start.shortDate()} — ${start.plusDays(29).shortDate()}")
        Heading("${tiers[tier]} · $score очк.")
        Meter(if (tier == 5) 1.0 else (score % 25) / 25.0)
        if (tier < 5) Line("До уровня «${tiers[tier + 1]}» · ${25 - score % 25} очк.")
        Line("10 очков за день с тренировкой, до трёх дней за каждые 7 дней сезона. По 10 бонусных очков за цель недели и рост рабочего веса в базовом упражнении один раз за сезон.")
    }
    Heading("Таблица друзей")
    (friends + ("Вы" to score)).toList().sortedByDescending { it.second }.forEachIndexed { index, pair ->
        Line("${index + 1}.  ${pair.first}    ·    ${pair.second} очк.")
    }
    Field("Имя в лиге", nick) {
        nick = it.replace('|',' ').take(40)
        prefs.edit().putString("nickname", nick).apply()
    }
    NutritionButton("Поделиться результатом", enabled = nick.isNotBlank() && nick.trim() != "Вы") {
        share(context, "STRAIN32|$season|$score|${nick.trim()}")
    }
    Field("Код друга", input) { input = it.take(128); error = false }
    NutritionButton("Обновить таблицу", primary = false) {
        val parsed = Season.parse(input, season)
        error = parsed == null || parsed.first == nick.trim() || parsed.first == "Вы"
        if (!error && parsed != null) {
            friends = friends + parsed
            prefs.edit().putStringSet("friends", friends.map { "STRAIN32|$season|${it.value}|${it.key}" }.toSet()).apply()
            input = ""
        }
    }
    if (error) Line("Проверь код друга и сезон")
    Line("Результаты обновляются по имени без проверки сервером.")
    Heading("Мои награды")
    val awards = prefs.all.filterKeys { it.startsWith("award-") }.mapValues { it.value as? Int ?: 0 } + (award to best)
    Line(tiers.take((awards.values.maxOrNull() ?: 0) + 1).joinToString(" · "))
    awards.toSortedMap(reverseOrder()).forEach { (key, rank) ->
        Line("${key.removePrefix("award-")} · ${tiers[rank.coerceIn(0, tiers.lastIndex)]}")
    }
}
@Composable
private fun BodyDetails(p: ProgramProfile, map: () -> Unit, measures: () -> Unit) {
    val snapshot = remember(p) { MuscleRecoveryEngine.snapshot(p) }
    var selected by remember { mutableStateOf(snapshot.orderedStates.firstOrNull()?.region) }
    HighlightCard {
        Heading("Готовность · ${snapshot.readinessScore}%")
        Row {
            BodySide.entries.forEach { side ->
                AnatomicalBodyCanvas(side, snapshot, selected, Modifier.weight(1f).height(230.dp)) { selected = it }
            }
        }
        selected?.let { snapshot.muscles[it] }?.let {
            Line("${it.region.title} · ${it.recoveryPercent}%")
            Meter(it.recoveryPercent / 100.0)
            Line("${it.statusTitle} · за неделю подходов — ${it.weeklySetsRounded}")
            if (it.recentExercises.isNotEmpty()) Line(it.recentExercises.joinToString())
        }
        NutritionButton("Вся карта мышц", primary = false, onClick = map)
    }
    val rows = p.bodyMeasurementSeries
    val latest = rows.lastOrNull { it.shoulders != null && it.waist != null && it.waist > 0 }
    Heading("Плечи / талия")
    if (latest != null) {
        Line("${formatWeight(latest.shoulders!!)} / ${formatWeight(latest.waist!!)} см · ${String.format(java.util.Locale.getDefault(), "%.2f", latest.shoulders / latest.waist)}")
    } else Line("Запиши обхват плеч и талии в один день, чтобы сравнить пропорции.")
    NutritionButton("Записать замеры", onClick = measures)
    BodyPhotos(p.id)
    if (rows.isNotEmpty()) {
        Heading("История обхватов · см")
        val fields = listOf("Плечи", "Талия", "Грудь", "Бицепс", "Бедро")
        var field by remember { mutableIntStateOf(0) }
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            fields.forEachIndexed { index, name ->
                Text(name, Modifier.clickable { field = index }.padding(10.dp), color = if (index == field) Theme.accent else Theme.ink)
            }
        }
        val points = rows.mapNotNull { row ->
            listOf(row.shoulders, row.waist, row.chest, row.biceps, row.thigh)[field]?.let { row.epochDay to it }
        }
        if (points.isEmpty()) Line("Нет замеров")
        val max = points.maxOfOrNull { it.second } ?: 1.0
        points.takeLast(20).reversed().forEach { (day, value) ->
            Line("${LocalDate.ofEpochDay(day).shortDate()} · ${formatWeight(value)}")
            Meter(value / max)
        }
    }
}

@Composable
private fun BodyPhotos(id: String) {
    val context = LocalContext.current
    val prefs = remember(id) { WeeklyReminder.prefs(context, id) }
    val dir = remember(id) { WeeklyReminder.gallery(context, id) }
    val scope = rememberCoroutineScope()
    var files by remember { mutableStateOf(dir.listFiles()?.filter { it.extension == "jpg" }?.sortedByDescending { it.name }.orEmpty()) }
    var first by remember { mutableStateOf(files.find { it.name == prefs.getString("before", null) }) }
    var second by remember { mutableStateOf(files.find { it.name == prefs.getString("after", null) }) }
    var before by rememberSaveable { mutableStateOf(true) }
    var error by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    fun select(file: File, left: Boolean) {
        if (left) first = file else second = file
        prefs.edit().putString(if (left) "before" else "after", file.name).apply()
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) scope.launch {
            busy = true
            val file = withContext(Dispatchers.IO) {
                runCatching {
                    val bytes = requireNotNull(SocialService.jpeg(context, uri, 1280, 85))
                    dir.mkdirs()
                    val temp = File.createTempFile("photo", ".tmp", dir)
                    try {
                        temp.writeBytes(bytes)
                        val result = File(dir, "${System.currentTimeMillis()}.jpg")
                        check(temp.renameTo(result))
                        result
                    } finally { temp.delete() }
                }.getOrNull()
            }
            error = file == null
            if (file != null) {
                files = listOf(file) + files
                select(file, before)
            }
            busy = false
        }
    }
    Heading("Фото формы")
    Line("Фото сохраняются только на этом устройстве.")
    if (first != null && second != null) {
        var split by remember { mutableFloatStateOf(.5f) }
        BoxWithConstraints(Modifier.fillMaxWidth().height(360.dp)) {
            val width = maxWidth
            AsyncImage(second, "После", Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            AsyncImage(first, "До", Modifier.fillMaxSize().drawWithContent {
                clipRect(right = size.width * split) { this@drawWithContent.drawContent() }
            }, contentScale = ContentScale.Crop)
            Box(Modifier.offset(x = width * split).width(2.dp).fillMaxHeight().background(Color.White))
        }
        Slider(split, { split = it })
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        listOf(first, second).forEachIndexed { i, file ->
            Column(Modifier.weight(1f)) {
                if (file != null) AsyncImage(file, null, Modifier.fillMaxWidth().height(135.dp), contentScale = ContentScale.Crop)
                NutritionButton(if (i == 0) "До" else "После", enabled = !busy) {
                    before = i == 0
                    picker.launch("image/*")
                }
            }
        }
    }
    if (error) Line("Не удалось сохранить фото")
    if (files.isNotEmpty()) {
        androidx.compose.foundation.lazy.LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            items(files.size, key = { files[it].name }) { index ->
                val file = files[index]
                Column(Modifier.width(120.dp)) {
                    AsyncImage(file, null, Modifier.size(120.dp), contentScale = ContentScale.Crop)
                    Row {
                        TextButton({ select(file, true) }) { Text("До", color = Theme.accent) }
                        TextButton({ select(file, false) }) { Text("После", color = Theme.accent) }
                    }
                }
            }
        }
        TextButton({ deleting = true }, enabled = !busy) { Text("Удалить все фото формы", color = Theme.accent) }
    }
    if (deleting) AlertDialog(
        onDismissRequest = { deleting = false }, title = { Text("Удалить все фото формы?") },
        confirmButton = { TextButton({
            error = !dir.deleteRecursively()
            files = files.filter { it.exists() }
            first = null
            second = null
            prefs.edit().remove("before").remove("after").apply()
            deleting = false
        }) { Text("Удалить") } },
        dismissButton = { TextButton({ deleting = false }) { Text("Отмена") } }
    )
}

// Shared as an image so the weekly comparison also works in stories.
private fun weekPoster(rows: List<String>, counts: List<Int>, prior: List<Int>): android.graphics.Bitmap {
    val ink = android.graphics.Color.WHITE
    val accent = android.graphics.Color.rgb(255, 108, 48)
    val paint = android.text.TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        color = ink
        textSize = 38f
        typeface = PosterFonts.regular
    }
    val lines = rows.map { text ->
        android.text.StaticLayout.Builder.obtain(text, 0, text.length, paint, 936)
            .setMaxLines(4).setEllipsize(android.text.TextUtils.TruncateAt.END).build()
    }
    val bitmap = android.graphics.Bitmap.createBitmap(1080, 620 + lines.sumOf { it.height + 30 }, android.graphics.Bitmap.Config.ARGB_8888)
    val canvas = android.graphics.Canvas(bitmap)
    canvas.drawColor(android.graphics.Color.rgb(19,19,21))
    val heading = android.graphics.Paint(paint).apply { textSize = 62f; typeface = PosterFonts.bold }
    canvas.drawText("Итоги недели", 72f, 115f, heading)
    val bar = android.graphics.Paint(paint)
    val scale = 200f / maxOf(1, counts.maxOrNull() ?: 0, prior.maxOrNull() ?: 0)
    listOf("Пн","Вт","Ср","Чт","Пт","Сб","Вс").forEachIndexed { index, label ->
        val x = 84f + index * 133f
        bar.color = android.graphics.Color.GRAY
        canvas.drawRoundRect(x, 370f - maxOf(5f, prior[index] * scale), x + 36f, 370f, 12f, 12f, bar)
        bar.color = accent
        canvas.drawRoundRect(x + 40f, 370f - maxOf(5f, counts[index] * scale), x + 76f, 370f, 12f, 12f, bar)
        canvas.drawText(label, x + 10f, 427f, paint)
    }
    canvas.drawText("Выбранная неделя", 72f, 506f, bar)
    canvas.drawText("Предыдущая неделя", 566f, 506f, paint)
    canvas.translate(72f, 555f)
    lines.forEach { it.draw(canvas); canvas.translate(0f, it.height + 30f) }
    return bitmap
}
