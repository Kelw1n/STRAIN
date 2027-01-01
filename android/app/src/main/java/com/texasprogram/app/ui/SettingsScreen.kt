package com.texasprogram.app.ui

import com.texasprogram.app.service.L10n
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.foundation.layout.heightIn
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.TableChart
import androidx.compose.material.icons.filled.Refresh
import com.texasprogram.app.service.AppLanguage
import com.texasprogram.app.service.FullBodyLevel
import androidx.compose.material.icons.filled.Terrain
import androidx.compose.material.icons.filled.Upload
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.data.AppStore
import com.texasprogram.app.data.BackupService
import com.texasprogram.app.data.NutritionStore
import com.texasprogram.app.model.AdditionalExerciseCategory
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.flexibleCycle
import com.texasprogram.app.model.ScheduleMode
import com.texasprogram.app.model.TrainingLevel
import com.texasprogram.app.model.TrainingProgramKind
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.L
import com.texasprogram.app.service.RuDate
import com.texasprogram.app.service.SocialException
import com.texasprogram.app.service.SocialNotifier
import com.texasprogram.app.service.SocialService
import com.texasprogram.app.service.UpperLowerCalculator
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter


private enum class SettingsPage(val title: String, val icon: androidx.compose.ui.graphics.vector.ImageVector) {
    PROFILES("Профили тренировок", Icons.Filled.Person),
    PROGRAM("Программа тренировок", Icons.Filled.Layers),
    SCHEDULE("Расписание", Icons.Filled.DateRange),
    LOAD("Нагрузка и прогрессия", Icons.Filled.TrendingUp),
    SESSION("Во время тренировки", Icons.Filled.Timer),
    ALERTS("Уведомления", Icons.Filled.Notifications),
    APPEARANCE("Оформление", Icons.Filled.Palette),
    LANGUAGE("Язык", Icons.Filled.Language),
    BACKUP("Данные и копии", Icons.Filled.Storage),
    ABOUT("О приложении", Icons.Filled.Info),
    AI("ИИ-тренер", Icons.Filled.AutoAwesome),
    GUIDE("Помощь", Icons.Filled.Book)
}

@Composable
private fun SettingsGroup(vararg pages: SettingsPage, profile: ProgramProfile, openPage: (SettingsPage) -> Unit) {
    CardView(padding = 0.dp, spacing = 0.dp, corner = 18.dp) {
        pages.forEachIndexed { index, page ->
            if (index > 0) androidx.compose.material3.HorizontalDivider(
                modifier = Modifier.padding(start = 52.dp), color = Theme.hairline)
            Row(Modifier.fillMaxWidth().pressable { openPage(page) }
                .heightIn(min = 54.dp).padding(horizontal = 16.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Icon(page.icon, null, tint = Theme.textSecondary, modifier = Modifier.size(22.dp))
                Text(page.title, Modifier.weight(1f), color = Theme.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Medium)
                val value = when (page) {
                    SettingsPage.PROFILES -> profile.name
                    SettingsPage.PROGRAM -> profile.programKind.title
                    SettingsPage.APPEARANCE -> AppAppearance.current.title
                    SettingsPage.LANGUAGE -> AppLanguage.current(androidx.compose.ui.platform.LocalContext.current).title
                    else -> ""
                }
                if (value.isNotEmpty()) Text(value, Modifier.widthIn(max = 110.dp), maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, color = Theme.textSecondary, fontSize = 13.sp)
                Icon(Icons.Filled.ChevronRight, null, tint = Theme.textTertiary, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
fun SettingsScreen(
    profile: ProgramProfile,
    profiles: List<ProgramProfile>,
    onUpdate: (ProgramProfile) -> Unit,
    onSwitchProfile: (String) -> Unit,
    onAddProfile: () -> Unit,
    onDeleteProfile: () -> Unit,
    onExportBackup: () -> Unit,
    onImportBackup: () -> Unit,
    onExportCsv: () -> Unit,
    backupMessage: String?,
    onClose: () -> Unit,
    onOpenGuide: () -> Unit,
    contentPadding: PaddingValues
) {
    var showAISettings by remember { mutableStateOf(false) }
    if (showAISettings) GeminiKeySheet(onDismiss = { showAISettings = false })
    var resetBench by remember(profile.id) { mutableStateOf(false) }
    var showDelete by remember { mutableStateOf(false) }
    var showNewCycle by remember { mutableStateOf(false) }

    var page by rememberSaveable { mutableStateOf<SettingsPage?>(null) }
    val rootScroll = rememberLazyListState()
    val subScroll = androidx.compose.runtime.key(page) { rememberLazyListState() }
    val back: () -> Unit = { if (page == null) onClose() else page = null }
    BackHandler(enabled = page != null, onBack = back)
    val openPage: (SettingsPage) -> Unit = {
        when (it) {
            SettingsPage.AI -> showAISettings = true
            SettingsPage.GUIDE -> onOpenGuide()
            else -> page = it
        }
    }
    LazyColumn(
        state = if (page == null) rootScroll else subScroll,
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        item(key = "title") {
            ScreenTitle(page?.title ?: "Настройки") {
                Box(
                    Modifier
                        .size(48.dp)
                        .pressable(onClick = back)
                        .clip(CircleShape)
                        .background(Theme.surfaceSoft),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(if (page == null) Icons.Filled.Close else Icons.Filled.ArrowBack, contentDescription = if (page == null) "Готово" else "Назад", tint = Theme.textPrimary, modifier = Modifier.size(20.dp))
                }
            }
        }

        if (page == null) {
            item(key = "group-profiles") { SettingsGroup(SettingsPage.PROFILES, profile = profile, openPage = openPage) }
            item(key = "group-program") { SettingsGroup(SettingsPage.PROGRAM, SettingsPage.SCHEDULE, SettingsPage.LOAD, SettingsPage.SESSION, profile = profile, openPage = openPage) }
            item(key = "group-alerts") { SettingsGroup(SettingsPage.ALERTS, SettingsPage.APPEARANCE, SettingsPage.LANGUAGE, profile = profile, openPage = openPage) }
            item(key = "group-ai") { SettingsGroup(SettingsPage.AI, SettingsPage.BACKUP, profile = profile, openPage = openPage) }
            item(key = "group-guide") { SettingsGroup(SettingsPage.GUIDE, SettingsPage.ABOUT, profile = profile, openPage = openPage) }
        }
        if (page == SettingsPage.PROFILES) {
            item(key = "profiles") {
                CardView(Modifier.appearIn(0)) {
                    SectionLabel("Профили")
                    TextRow(
                        value = profile.name,
                        label = "Имя профиля",
                        onValueChange = { onUpdate(profile.copy(name = it)) }
                    )
                    profiles.forEach { item ->
                        val isActive = item.id == profile.id
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .pressable(enabled = !isActive) { onSwitchProfile(item.id) }
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (isActive) Theme.accent.copy(alpha = 0.10f) else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                Modifier
                                    .size(30.dp)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(if (isActive) Theme.accentGradient else SolidColor(Theme.surfaceSoft)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Filled.Person, contentDescription = null, tint = if (isActive) Color.White else Theme.ink, modifier = Modifier.size(15.dp))
                            }
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(item.name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                Text(item.programKind.title, color = Theme.textSecondary, fontSize = 11.sp)
                            }
                            if (isActive) {
                                Icon(Icons.Filled.Check, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                    SecondaryButton("Добавить профиль", icon = Icons.Filled.PersonAdd, onClick = onAddProfile)
                    Text(
                        "У каждого профиля своя программа, максимумы, расписание и отметки.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }

            item(key = "delete") {
                CardView(Modifier.appearIn(9)) {
                    SecondaryButton(
                        if (profiles.size > 1) "Удалить тренировочный профиль" else "Сбросить тренировочный профиль",
                        icon = Icons.Filled.Delete,
                        tint = Theme.record
                    ) { showDelete = true }
                    Text(
                        if (profiles.size > 1)
                            "Удалит максимумы, программу и отметки этого профиля. Остальные профили останутся."
                        else
                            "Удалит максимумы, выбранную программу и все отметки, затем вернёт на стартовый выбор.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
        if (page == SettingsPage.PROGRAM) {
            if (profile.flexibleCycle) item(key = "length") { CyclePlanControl(profile, onUpdate) }
            if (profile.programKind == TrainingProgramKind.TEXAS) {
                item(key = "level") {
                    CardView(Modifier.appearIn(4)) {
                        SectionLabel("Уровень пикирования")
                        SegmentedControl(
                            options = TrainingLevel.entries.map { it.title },
                            selectedIndex = TrainingLevel.entries.indexOf(profile.level)
                        ) { onUpdate(profile.copy(level = TrainingLevel.entries[it])) }
                    }
                }
            }

            item(key = "cycle") {
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("Цикл ${profile.cycleNumber}")
                    SecondaryButton("Начать новый цикл", icon = Icons.Filled.Refresh) { showNewCycle = true }
                    Text(
                        "Программа начнётся заново с новыми максимумами. Отметки прошлого цикла спрячутся, история и графики останутся сквозными.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }

            if (profile.programKind == TrainingProgramKind.FULL_BODY) {
                item(key = "fullBodyLevel") {
                    CardView(Modifier.appearIn(5)) {
                        SectionLabel("Тренировочный стаж")
                        SegmentedControl(
                            options = FullBodyLevel.entries.map { it.title },
                            selectedIndex = FullBodyLevel.entries.indexOf(profile.fullBodyLevel)
                        ) { onUpdate(profile.copy(fullBodyLevel = FullBodyLevel.entries[it])) }
                        Text(profile.fullBodyLevel.explanation, color = Theme.textTertiary, fontSize = 11.sp)
                        // Слоты зависят от стажа: сменил стаж — список меняется,
                        // а выбранные названия остаются на своих местах.
                        profile.fullBodyLevel.accessorySlots.forEach { category ->
                            val current = when (category) {
                                AdditionalExerciseCategory.PULL -> profile.pull
                                AdditionalExerciseCategory.ARMS -> profile.arms
                                AdditionalExerciseCategory.CORE -> profile.core
                                AdditionalExerciseCategory.BACK -> profile.back
                                AdditionalExerciseCategory.PRESS -> profile.press
                            }
                            ExercisePicker(category, current) { value ->
                                onUpdate(
                                    when (category) {
                                        AdditionalExerciseCategory.PULL -> profile.copy(pull = value)
                                        AdditionalExerciseCategory.ARMS -> profile.copy(arms = value)
                                        AdditionalExerciseCategory.CORE -> profile.copy(core = value)
                                        AdditionalExerciseCategory.BACK -> profile.copy(back = value)
                                        AdditionalExerciseCategory.PRESS -> profile.copy(press = value)
                                    }
                                )
                            }
                        }
                    }
                }
            }

            if (profile.programKind == TrainingProgramKind.TEXAS) {
                item(key = "extra") {
                    CardView(Modifier.appearIn(5)) {
                        SectionLabel("Дополнительные упражнения")
                        AdditionalExerciseCategory.entries.forEach { category ->
                            val current = when (category) {
                                AdditionalExerciseCategory.PULL -> profile.pull
                                AdditionalExerciseCategory.ARMS -> profile.arms
                                AdditionalExerciseCategory.CORE -> profile.core
                                AdditionalExerciseCategory.BACK -> profile.back
                                AdditionalExerciseCategory.PRESS -> profile.press
                            }
                            ExercisePicker(category, current) { value ->
                                onUpdate(
                                    when (category) {
                                        AdditionalExerciseCategory.PULL -> profile.copy(pull = value)
                                        AdditionalExerciseCategory.ARMS -> profile.copy(arms = value)
                                        AdditionalExerciseCategory.CORE -> profile.copy(core = value)
                                        AdditionalExerciseCategory.BACK -> profile.copy(back = value)
                                        AdditionalExerciseCategory.PRESS -> profile.copy(press = value)
                                    }
                                )
                            }
                        }
                    }
                }
            }

            if (profile.programKind == TrainingProgramKind.UPPER_LOWER) {
                item(key = "bench") {
                    CardView(Modifier.appearIn(6)) {
                        SectionLabel("Жим 14")
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Отмечено тренировок", color = Theme.textPrimary, fontSize = 14.sp)
                            Spacer(Modifier.weight(1f))
                            GradientText(
                                "${profile.completedBenchCount} / ${profile.cycleBenchCount}",
                                fontSize = 15.sp,
                                weight = FontWeight.Bold,
                                gradient = Theme.recordGradient
                            )
                        }
                        if (profile.completedBenchCount > 0) {
                            SecondaryButton("Сбросить отметки жима", tint = Theme.warning) { resetBench = true }
                        }
                    }
                }
            }

            if (profile.programKind == TrainingProgramKind.TEXAS) {
                item(key = "peaking") {
                    CardView(Modifier.appearIn(6)) {
                        SectionLabel("Пикирование")
                        Text(
                            if (profile.peakingActive)
                                "«Сегодня» и «План» показывают пиковый цикл. Отметки основной программы сохранены отдельно и вернутся после отмены."
                            else
                                "Три-четыре недели подготовки к тесту 1ПМ после основной программы.",
                            color = Theme.textSecondary,
                            fontSize = 12.sp
                        )
                        if (profile.peakingActive) {
                            SecondaryButton("Отменить пикирование", tint = Theme.record) {
                                com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(profile.id)
                                // Отметки пикового цикла уходят ДО сброса peakingActive, пока isOwnKey указывает на него.
                                val remainingDays = profile.completedDayKeys.filterNot { profile.isOwnKey(it) }
                                onUpdate(
                                    profile.copy(
                                        peakingActive = false,
                                        deloadWeek = null,
                                        peakSquat5RM = null,
                                        peakBench5RM = null,
                                        peakDeadlift5RM = null,
                                        completedDayKeys = remainingDays
                                    )
                                )
                            }
                        } else {
                            SecondaryButton("Запустить пикирование", icon = Icons.Filled.Terrain) {
                                com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(profile.id)
                                onUpdate(
                                    profile.copy(
                                        peakingActive = true,
                                        peakSquat5RM = profile.peakSquat5RM ?: profile.squat5RM,
                                        peakBench5RM = profile.peakBench5RM ?: profile.bench5RM,
                                        peakDeadlift5RM = profile.peakDeadlift5RM ?: profile.deadlift5RM
                                    )
                                )
                            }
                        }
                    }
                }
            }
        }
        if (page == SettingsPage.SCHEDULE) {
            item(key = "order") {
                CardView(Modifier.appearIn(2)) {
                    SectionLabel("Порядок тренировок")
                    SegmentedControl(
                        options = ScheduleMode.entries.map { it.title },
                        selectedIndex = ScheduleMode.entries.indexOf(profile.scheduleMode)
                    ) { onUpdate(profile.copy(scheduleMode = ScheduleMode.entries[it])) }
                    Text(profile.scheduleMode.explanation, color = Theme.textTertiary, fontSize = 11.sp)
                }
            }

            item(key = "weekdays") {
                CardView(Modifier.appearIn(3)) {
                    SectionLabel("Дни недели")
                    (1..profile.trainingDayCount).forEach { day ->
                        WeekdayRow(
                            label = dayLabel(profile, day),
                            weekday = profile.weekday(day),
                            onSelect = { onUpdate(profile.setWeekday(it, day)) }
                        )
                    }
                    Text(
                        if (profile.scheduleMode == ScheduleMode.QUEUE)
                            "Дни, в которые ты ходишь в зал. Очередь раздаёт тренировки именно по ним."
                        else
                            "День недели задаёт тип тренировки. Поменяешь здесь — поменяется и то, что приложение предложит в этот день.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }

            if (profile.activeSkips.isNotEmpty()) {
                item(key = "skips") {
                    CardView(Modifier.appearIn(5)) {
                        SectionLabel("Пропущено")
                        profile.activeSkips.forEach { item ->
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(item.title, color = Theme.textPrimary, fontSize = 13.sp)
                                    Text(
                                        if (item.holdsProgression) "веса задержаны" else "без задержки",
                                        color = Theme.textSecondary,
                                        fontSize = 11.sp
                                    )
                                }
                                SecondaryButton("Убрать", tint = Theme.record) { onUpdate(profile.removeSkip(item)) }
                            }
                        }
                        Text(
                            "Пока пропуск с задержкой не закрыт, веса следующих недель стоят на месте. Отметишь тренировку — задержка снимется сама.",
                            color = Theme.textTertiary,
                            fontSize = 11.sp
                        )
                    }
                }
            }
        }
        if (page == SettingsPage.LOAD) {
            if (profile.programKind != TrainingProgramKind.EUTHANASIA && profile.programKind != TrainingProgramKind.CUSTOM) {
                item(key = "maxes") {
                    CardView(Modifier.appearIn(1)) {
                        SectionLabel(profile.maximumLabel)
                        NumberRow("Приседания", profile.squat5RM) { onUpdate(profile.copy(squat5RM = it)) }
                        NumberRow("Жим лёжа", profile.bench5RM) { onUpdate(profile.copy(bench5RM = it)) }
                        NumberRow("Становая тяга", profile.deadlift5RM) { onUpdate(profile.copy(deadlift5RM = it)) }
                    }
                }
            }

            if (profile.supportsAutoregulation) {
                item(key = "autoregulation") {
                    CardView(Modifier.appearIn(5)) {
                        SectionLabel("Автоматическая корректировка нагрузки")
                        SegmentedControl(
                            options = listOf("Подстраивать веса", "Обычная прибавка"),
                            selectedIndex = if (profile.autoregulationEnabled) 0 else 1
                        ) { onUpdate(profile.copy(autoregulationEnabled = it == 0)) }
                        Text(
                            "После тяжёлого дня приложение спросит, как прошёл рабочий подход по каждому движению, и посчитает следующую неделю от ответа. Каждое движение идёт своим темпом. Пока не отвечаешь, прибавка обычная — 2,5 кг.",
                            color = Theme.textTertiary,
                            fontSize = 11.sp
                        )
                    }
                }
            }

            item(key = "accessory") {
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("Дополнительные упражнения")
                    SegmentedControl(
                        options = listOf("Вести вес", "Только повторы"),
                        selectedIndex = if (profile.accessoryProgressionEnabled) 0 else 1
                    ) { onUpdate(profile.copy(accessoryProgressionEnabled = it == 0)) }
                    Text(
                        "После всех подходов с максимальным числом повторов STRAIN предложит увеличить вес. После трёх тренировок без роста предложит снизить его.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }

            item(key = "plates") {
                val options = com.texasprogram.app.model.ProgramProfile.weightStepOptions
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("Блины в зале · шаг прибавки, кг")
                    SegmentedControl(
                        options = options.map { L10n.decimal(com.texasprogram.app.model.formatWeight(it)) },
                        selectedIndex = options.indexOf(profile.defaultWeightStep).coerceAtLeast(0)
                    ) { onUpdate(profile.copy(defaultWeightStep = options[it])) }
                    Text(
                        com.texasprogram.app.model.ProgramProfile.weightStepHint(profile.defaultWeightStep) +
                            " Для отдельного упражнения шаг меняется в его меню на тренировке или в подсказке под упражнением — например, 2,5 кг на блоке и 5 кг на жиме, если мелких блинов нет.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
        if (page == SettingsPage.SESSION) {
            item(key = "screen") {
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("В зале")
                    SegmentedControl(
                        options = listOf("Не гасить экран", "Гасить как обычно"),
                        selectedIndex = if (profile.keepScreenOn) 0 else 1
                    ) { onUpdate(profile.copy(keepScreenOn = it == 0)) }
                    Text(
                        "Пока приложение открыто, экран не уходит в сон. Телефон на лавке между подходами перестанет тухнуть.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                    val restTimer = com.texasprogram.app.service.RestTimer.get(androidx.compose.ui.platform.LocalContext.current)
                    SegmentedControl(
                        options = listOf("Отдых в шторке", "Только в приложении"),
                        selectedIndex = if (restTimer.liveNotification) 0 else 1
                    ) { restTimer.updateLiveNotification(it == 0) }
                    Text(
                        "Отсчёт отдыха с упражнением и кнопками −30 с, +30 с и «Пропустить» — в шторке и на экране блокировки, пока телефон лежит.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                    SegmentedControl(
                        options = listOf("Звук отдыха", "Без звука"),
                        selectedIndex = if (restTimer.soundEnabled) 0 else 1
                    ) { restTimer.updateSound(it == 0) }
                    Text(
                        "Короткий отсчёт за 3, 2, 1 секунды до конца отдыха и сигнал завершения.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                    val context = androidx.compose.ui.platform.LocalContext.current
                    SegmentedControl(
                        options = listOf("С разминкой", "Без разминки"),
                        selectedIndex = if (com.texasprogram.app.model.WarmUp.enabled(context)) 0 else 1
                    ) { com.texasprogram.app.model.WarmUp.setEnabled(context, it == 0) }
                    Text(
                        "Перед рабочим весом в упражнениях со штангой — разминка: пустой гриф, 40, 60 и 80% от рабочего. В записи тренировки, объём и рекорды она не идёт.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
        if (page == SettingsPage.ALERTS) {
            item(key = "reminder") {
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("Напоминания")
                    SegmentedControl(
                        options = listOf("Напоминать", "Не напоминать"),
                        selectedIndex = if (profile.reminderEnabled) 0 else 1
                    ) { onUpdate(profile.copy(reminderEnabled = it == 0)) }
                    if (profile.reminderEnabled) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Время", color = Theme.textPrimary, fontSize = 14.sp)
                            Spacer(Modifier.weight(1f))
                            StepButton("−") {
                                onUpdate(profile.copy(reminderHour = (profile.reminderHour + 23) % 24))
                            }
                            Spacer(Modifier.width(8.dp))
                            Text(
                                "%02d:%02d".format(profile.reminderHour, profile.reminderMinute),
                                color = Theme.textPrimary,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Spacer(Modifier.width(8.dp))
                            StepButton("+") {
                                onUpdate(profile.copy(reminderHour = (profile.reminderHour + 1) % 24))
                            }
                        }
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Минуты", color = Theme.textPrimary, fontSize = 14.sp)
                            Spacer(Modifier.weight(1f))
                            StepButton("−") {
                                onUpdate(profile.copy(reminderMinute = (profile.reminderMinute + 45) % 60))
                            }
                            Spacer(Modifier.width(8.dp))
                            Text(
                                "%02d".format(profile.reminderMinute),
                                color = Theme.textPrimary,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Spacer(Modifier.width(8.dp))
                            StepButton("+") {
                                onUpdate(profile.copy(reminderMinute = (profile.reminderMinute + 15) % 60))
                            }
                        }
                    }
                    Text(
                        if (profile.reminderEnabled)
                            "Придёт в дни расписания: " + profile.weekdays.joinToString(", ") { RuDate.short(it) } +
                                ". Дни можно изменить в разделе «Расписание»."
                        else "Уведомление в дни, которые стоят в расписании. Веса в нём не пишутся: они меняются каждую неделю, а уведомление система повторяет одно и то же.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }

            if (SocialService.isSignedIn) {
                item(key = "social-notifications") {
                    val context = androidx.compose.ui.platform.LocalContext.current
                    var socialNotify by remember { mutableStateOf(SocialNotifier.isEnabled(context)) }
                    val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
                    CardView(Modifier.appearIn(5)) {
                        SectionLabel("Уведомления друзей")
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text("Сообщения и приглашения", color = Theme.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    "Периодическая фоновая проверка новых сообщений и приглашений без сторонних сервисов.",
                                    color = Theme.textTertiary,
                                    fontSize = 11.sp
                                )
                            }
                            Spacer(Modifier.width(12.dp))
                            Switch(
                                checked = socialNotify,
                                onCheckedChange = { enabled ->
                                    socialNotify = enabled
                                    SocialNotifier.setEnabled(context, enabled)
                                    if (enabled && android.os.Build.VERSION.SDK_INT >= 33 &&
                                        androidx.core.content.ContextCompat.checkSelfPermission(
                                            context,
                                            android.Manifest.permission.POST_NOTIFICATIONS
                                        ) != android.content.pm.PackageManager.PERMISSION_GRANTED
                                    ) {
                                        runCatching { askPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS) }
                                    }
                                },
                                colors = SwitchDefaults.colors(checkedTrackColor = Theme.accent)
                            )
                        }
                    }
                }
            }
        }
        if (page == SettingsPage.APPEARANCE) {
            item(key = "appearance") {
                CardView(Modifier.appearIn(5)) {
                    SectionLabel("Оформление")
                    val context = androidx.compose.ui.platform.LocalContext.current
                    val options = AppAppearance.entries
                    SegmentedControl(
                        options = options.map { it.title },
                        selectedIndex = options.indexOf(AppAppearance.load(context))
                    ) { AppAppearance.set(context, options[it]) }
                    Text(
                        "«Как в системе» — тема меняется вместе с телефоном: днём светлая, вечером тёмная, если так настроено.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
        if (page == SettingsPage.LANGUAGE) {
            item(key = "language") {
                CardView(Modifier.appearIn(5)) {
                    val context = androidx.compose.ui.platform.LocalContext.current
                    SectionLabel("Язык")
                    val languages = AppLanguage.entries
                    val language = AppLanguage.current(context)
                    SegmentedControl(
                        // Названия языков — каждое на своём языке, без перевода.
                        options = languages.map { it.title },
                        selectedIndex = languages.indexOf(language)
                    ) { index ->
                        val chosen = languages[index]
                        if (chosen != language) {
                            AppLanguage.save(context, chosen)
                            // Экраны пересобираются заново уже на новом языке.
                            context.findActivity()?.recreate()
                        }
                    }
                }
            }
        }
        if (page == SettingsPage.BACKUP) {
            item(key = "cloud-backup") {
                CloudBackupCard(profiles = profiles, activeProfileId = profile.id)
            }

            item(key = "backup") {
                CardView(Modifier.appearIn(7)) {
                    SectionLabel("Резервная копия")
                    SecondaryButton("Сохранить в файл", icon = Icons.Filled.Upload, onClick = onExportBackup)
                    SecondaryButton("Восстановить из файла", icon = Icons.Filled.Download, onClick = onImportBackup)
                    SecondaryButton("Экспорт тренировок (CSV)", icon = Icons.Filled.TableChart, onClick = onExportCsv)
                    if (backupMessage != null) {
                        Text(backupMessage, color = Theme.textSecondary, fontSize = 12.sp)
                    }
                    Text(
                        "Копия — файл со всеми профилями, максимумами, расписанием и историей; тот же формат читает версия для iPhone. Таблица — записанные подходы в CSV, открывается в Excel.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
        if (page == SettingsPage.ABOUT) {
            item(key = "version") {
                AppVersionCard(Modifier.appearIn(8))
            }

            item(key = "github") {
                val uri = androidx.compose.ui.platform.LocalUriHandler.current
                SecondaryButton("GitHub") { uri.openUri("https://github.com/Kelw1n/STRAIN") }
            }
        }
    }

    if (showNewCycle) {
        // У своей программы максимумов нет — новый цикл считается от её весов.
        if (profile.programKind == TrainingProgramKind.CUSTOM) {
            CycleFinishSheet(profile, onUpdate = onUpdate) { showNewCycle = false }
        } else {
            NewCycleDialog(profile, onDismiss = { showNewCycle = false }, onUpdate = onUpdate)
        }
    }

    if (resetBench) {
        AlertDialog(
            onDismissRequest = { resetBench = false },
            title = { Text("Сбросить отметки «Жим 14»?", color = Theme.ink) },
            text = { Text("Сами тренировки останутся в журнале.", color = Theme.textSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    resetBench = false
                    onUpdate(profile.copy(completedBenchSessions = emptyList()))
                }) { Text("Сбросить", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { resetBench = false }) { Text("Отмена", color = Theme.ink) } },
            containerColor = Theme.dialog
        )
    }

    if (showDelete) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { showDelete = false },
            title = { Text(if (profiles.size > 1) "Удалить профиль «${profile.name}»?" else "Полностью сбросить профиль?") },
            text = { Text("Действие нельзя отменить.") },
            confirmButton = {
                TextButton(onClick = {
                    showDelete = false
                    onDeleteProfile()
                }) { Text("Удалить", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { showDelete = false }) { Text("Отмена") } },
            containerColor = Theme.dialog,
            titleContentColor = Theme.textPrimary,
            textContentColor = Theme.textSecondary
        )
    }
}

private fun dayLabel(profile: ProgramProfile, day: Int): String {
    val title = profile.workoutPlan.weeks.firstOrNull()?.days?.firstOrNull { it.number == day }?.title
    if (title == null || profile.programKind != TrainingProgramKind.UPPER_LOWER) return "День $day"
    return "День $day · " + title.take(1) + title.drop(1).lowercase()
}

@Composable
fun SectionLabel(text: String) {
    Text(text, color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
}

@Composable
private fun ModeChip(text: String, selected: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(
        modifier
            .pressable(onClick = onClick)
            .clip(RoundedCornerShape(12.dp))
            .selectionFill(selected, Theme.accentGradient, Theme.surfaceSoft, RoundedCornerShape(12.dp))
            .padding(vertical = 10.dp, horizontal = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text,
            color = if (selected) Theme.ink else Theme.textSecondary,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun WeekdayRow(label: String, weekday: Int, onSelect: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier
                .fillMaxWidth()
                .pressable { open = true }
                .clip(RoundedCornerShape(12.dp))
                .background(Theme.surfaceSoft)
                .padding(horizontal = 12.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                label,
                color = Theme.textPrimary,
                fontSize = 13.sp,
                maxLines = 2,
                modifier = Modifier.weight(1f, fill = false)
            )
            Spacer(Modifier.weight(1f))
            Text(
                RuDate.full(weekday).replaceFirstChar { it.uppercase() },
                color = Theme.accent,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1
            )
            Spacer(Modifier.width(6.dp))
            Icon(Icons.Filled.ExpandMore, contentDescription = null, tint = Theme.textSecondary, modifier = Modifier.size(16.dp))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, containerColor = Theme.surface, shape = RoundedCornerShape(16.dp)) {
            RuDate.weekOrder.forEach { value ->
                DropdownMenuItem(
                    text = { Text(RuDate.full(value).replaceFirstChar { it.uppercase() }) },
                    onClick = { onSelect(value); open = false }
                )
            }
        }
    }
}

@Composable
fun ExercisePicker(category: AdditionalExerciseCategory, value: String?, onSelect: (String?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier
                .fillMaxWidth()
                .pressable { open = true }
                .clip(RoundedCornerShape(12.dp))
                .background(Theme.surfaceSoft)
                .padding(horizontal = 12.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            // Заголовок сжимается первым: без weight длинные названия
            // выдавливали значение и шеврон за край карточки.
            Text(
                category.title,
                color = Theme.accent,
                fontSize = 14.sp,
                maxLines = 2,
                modifier = Modifier.weight(1f, fill = false)
            )
            Spacer(Modifier.weight(1f))
            Text(
                value ?: "Не выбрано",
                color = Theme.textSecondary,
                fontSize = 13.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.End,
                modifier = Modifier.widthIn(max = 150.dp)
            )
            Spacer(Modifier.width(6.dp))
            Icon(Icons.Filled.UnfoldMore, contentDescription = null, tint = Theme.textSecondary, modifier = Modifier.size(15.dp))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, containerColor = Theme.surface, shape = RoundedCornerShape(16.dp)) {
            DropdownMenuItem(text = { Text("Не выбрано") }, onClick = { onSelect(null); open = false })
            category.options.forEach { option ->
                DropdownMenuItem(text = { Text(option) }, onClick = { onSelect(option); open = false })
            }
        }
    }
}

@Composable
fun NumberRow(title: String, value: Double, onChange: (Double) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(title, color = Theme.textPrimary, fontSize = 14.sp)
        Spacer(Modifier.weight(1f))
        StepButton("−") { onChange((value - 2.5).coerceIn(20.0, 500.0)) }
        Spacer(Modifier.width(8.dp))
        Text(
            "${formatWeight(value)} кг",
            color = Theme.textPrimary,
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier
                .clip(RoundedCornerShape(10.dp))
                .background(Theme.surfaceSoft)
                .padding(horizontal = 12.dp, vertical = 7.dp)
        )
        Spacer(Modifier.width(8.dp))
        StepButton("+") { onChange((value + 2.5).coerceIn(20.0, 500.0)) }
    }
}

@Composable
internal fun StepButton(symbol: String, onClick: () -> Unit) {
    Box(
        Modifier
            .size(30.dp)
            .pressable(onClick = onClick)
            .clip(CircleShape)
            .background(Theme.accent.copy(alpha = 0.14f)),
        contentAlignment = Alignment.Center
    ) {
        Text(symbol, color = Theme.accent, fontSize = 15.sp, fontWeight = FontWeight.Black)
    }
}

@Composable
fun TextRow(value: String, label: String, onValueChange: (String) -> Unit) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        modifier = Modifier.fillMaxWidth(),
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = Theme.textPrimary,
            unfocusedTextColor = Theme.textPrimary,
            focusedBorderColor = Theme.accent,
            unfocusedBorderColor = Theme.hairline,
            focusedLabelColor = Theme.accent,
            unfocusedLabelColor = Theme.textSecondary,
            cursorColor = Theme.accent
        )
    )
}

@Composable
fun DecimalField(value: String, label: String, onValueChange: (String) -> Unit, modifier: Modifier = Modifier) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
        modifier = modifier.fillMaxWidth(),
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = Theme.textPrimary,
            unfocusedTextColor = Theme.textPrimary,
            focusedBorderColor = Theme.accent,
            unfocusedBorderColor = Theme.hairline,
            focusedLabelColor = Theme.accent,
            unfocusedLabelColor = Theme.textSecondary,
            cursorColor = Theme.accent
        )
    )
}

/// Activity под Compose-контекстом: он бывает обёрнут в ContextWrapper.
private fun android.content.Context.findActivity(): android.app.Activity? {
    var current: android.content.Context? = this
    while (current is android.content.ContextWrapper) {
        if (current is android.app.Activity) return current
        current = current.baseContext
    }
    return null
}

private data class PendingCloudUpload(val raw: String, val revision: String?, val account: String)

@Composable
private fun CloudBackupCard(profiles: List<ProgramProfile>, activeProfileId: String) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<String?>(null) }
    var isError by remember { mutableStateOf(false) }
    var confirmRestore by remember { mutableStateOf(false) }
    var pendingUpload by remember { mutableStateOf<PendingCloudUpload?>(null) }

    LaunchedEffect(SocialService.isSignedIn) {
        if (SocialService.isSignedIn) {
            runCatching { SocialService.fetchCloudBackupMeta() }
        }
    }

    CardView(Modifier.appearIn(7)) {
        SectionLabel("Облачная копия STRAIN")
        if (!SocialService.isSignedIn) {
            Text(
                "Для облачной копии войди в аккаунт через аватар на главном экране.",
                color = Theme.textSecondary,
                fontSize = 12.sp
            )
            return@CardView
        }

        val lastTs = SocialService.lastCloudBackupAt
        if (SocialService.cloudBackupNeedsReview) {
            Text(
                "Автосохранение приостановлено: в облаке другая копия. Восстанови её или подтверди замену данными этого телефона.",
                color = Theme.warning, fontSize = 12.sp
            )
        }
        if (lastTs > 0L) {
            val formatted = remember(lastTs, com.texasprogram.app.service.L10n.isEnglish) {
                Instant.ofEpochMilli(lastTs)
                    .atZone(ZoneId.systemDefault())
                    .format(DateTimeFormatter.ofPattern("d MMM, HH:mm", com.texasprogram.app.service.L10n.locale))
            }
            Text(
                L("Последняя копия:") + " $formatted",
                color = Theme.textSecondary,
                fontSize = 12.sp
            )
        } else {
            Text(
                "Копия в облаке пока не создавалась.",
                color = Theme.textTertiary,
                fontSize = 12.sp
            )
        }

        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Автосохранение раз в день", color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                Text("Фоном после входа в приложение", color = Theme.textTertiary, fontSize = 11.sp)
            }
            Spacer(Modifier.width(10.dp))
            Switch(
                checked = SocialService.autoCloudBackupEnabled,
                onCheckedChange = { SocialService.setAutoCloudBackup(it) },
                colors = SwitchDefaults.colors(checkedTrackColor = Theme.accent)
            )
        }

        SecondaryButton(
            if (busy) "Подожди…" else "Сохранить в облако",
            icon = Icons.Filled.Upload
        ) {
            if (busy) return@SecondaryButton
            val account = SocialService.token ?: return@SecondaryButton
            busy = true
            status = null
            isError = false
            scope.launch {
                try {
                    val raw = withContext(Dispatchers.Default) {
                        val dir = NutritionStore.directory(context)
                        BackupService.export(profiles, socialToken = null, activeProfileId = activeProfileId) { id ->
                            NutritionStore.readDiary(dir, id)
                        }
                    }
                    val remote = SocialService.fetchCloudBackupMeta()
                    if (SocialService.token != account) return@launch
                    if (remote.exists == true && remote.revision != SocialService.cloudBackupRevision) {
                        pendingUpload = PendingCloudUpload(raw, remote.revision, account)
                        return@launch
                    }
                    SocialService.uploadCloudBackup(raw, expectedRevision = remote.revision, useToken = account)
                    status = "Копия сохранена в облаке"
                } catch (e: SocialException) {
                    status = e.message ?: "Не удалось сохранить копию"
                    isError = true
                } catch (_: Exception) {
                    status = "Не удалось сохранить копию"
                    isError = true
                } finally {
                    busy = false
                }
            }
        }

        SecondaryButton("Восстановить из облака", icon = Icons.Filled.Download) {
            if (!busy) confirmRestore = true
        }

        status?.let { message ->
            Text(message, color = if (isError) Theme.record else Theme.success, fontSize = 12.sp)
        }
    }

    pendingUpload?.let { upload ->
        AlertDialog(
            onDismissRequest = { pendingUpload = null },
            title = { Text("Заменить облачную копию данными этого телефона?") },
            text = { Text("В облаке есть другая копия. Чтобы сохранить её историю на телефоне, выбери «Восстановить из облака». Замена запишет в облако данные этого телефона.") },
            confirmButton = {
                TextButton(onClick = {
                    pendingUpload = null
                    busy = true
                    status = null
                    isError = false
                    scope.launch {
                        try {
                            SocialService.uploadCloudBackup(upload.raw, expectedRevision = upload.revision, useToken = upload.account)
                            status = "Копия сохранена в облаке"
                        } catch (e: SocialException) {
                            status = e.message ?: "Не удалось сохранить копию"
                            isError = true
                        } catch (_: Exception) {
                            status = "Не удалось сохранить копию"
                            isError = true
                        } finally {
                            busy = false
                        }
                    }
                }) { Text("Заменить копию", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { pendingUpload = null }) { Text("Отмена") } }
        )
    }

    if (confirmRestore) {
        AlertDialog(
            onDismissRequest = { confirmRestore = false },
            containerColor = Theme.dialog,
            title = { Text("Восстановить из облака?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            text = {
                Text(
                    "Локальные профили будут заменены данными из последней облачной копии STRAIN.",
                    color = Theme.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmRestore = false
                    val account = SocialService.token ?: return@TextButton
                    SocialService.cancelAutoBackup()
                    busy = true
                    status = null
                    isError = false
                    scope.launch {
                        try {
                            val payload = SocialService.downloadCloudBackup()
                            val store = AppStore.get(context)
                            val archive = withContext(Dispatchers.Default) {
                                BackupService.matchExistingProfiles(BackupService.parse(payload.data), store.profiles)
                            }
                            if (SocialService.token != account) return@launch
                            val restored = archive.profiles.map { BackupService.profile(it) }
                            if (restored.isEmpty()) {
                                status = "В облачной копии нет профилей"
                                isError = true
                            } else {
                                if (!store.importBackup(archive, restored, account)) return@launch
                                SocialService.didRestoreCloudBackup(payload, account)
                                store.active?.let { com.texasprogram.app.service.ReminderScheduler.reschedule(context, it) }
                                status = "Восстановлено профилей: ${restored.size}"
                            }
                        } catch (cancelled: kotlinx.coroutines.CancellationException) {
                            throw cancelled
                        } catch (e: SocialException) {
                            status = e.message ?: "Не удалось загрузить копию"
                            isError = true
                        } catch (_: Exception) {
                            status = "Не удалось восстановить копию STRAIN"
                            isError = true
                        } finally {
                            busy = false
                        }
                    }
                }) {
                    Text("Восстановить", color = Theme.accent, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmRestore = false }) {
                    Text("Отмена", color = Theme.textSecondary)
                }
            }
        )
    }
}
