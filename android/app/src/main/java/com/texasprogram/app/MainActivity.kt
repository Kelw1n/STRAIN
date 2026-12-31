package com.texasprogram.app

import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import android.view.ViewTreeObserver
import android.os.SystemClock
import androidx.compose.runtime.rememberUpdatedState
import com.texasprogram.app.ui.popIn
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import com.texasprogram.app.ui.rememberEdgeSwipeBack
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.ui.zIndex
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.systemBars
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import com.texasprogram.app.ui.Text
import androidx.compose.foundation.border
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import com.texasprogram.app.ui.TogetherInviteBanner
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.texasprogram.app.ui.LaunchReveal
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.sp
import androidx.compose.ui.platform.LocalContext
import androidx.core.view.WindowCompat
import com.texasprogram.app.data.AppStore
import com.texasprogram.app.data.BackupService
import com.texasprogram.app.data.NutritionStore
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.TrainingProgramKind
import com.texasprogram.app.ui.AppBackground
import com.texasprogram.app.ui.BenchWaveScreen
import com.texasprogram.app.ui.BodyWeightScreen
import com.texasprogram.app.ui.ProfileTabScreen
import com.texasprogram.app.ui.SocialHubScreen
import com.texasprogram.app.service.ChallengeStore
import com.texasprogram.app.service.SocialService
import com.texasprogram.app.ui.DayCustomizeScreen
import com.texasprogram.app.ui.DayDetailScreen
import com.texasprogram.app.ui.ExerciseHistoryListScreen
import com.texasprogram.app.ui.ExerciseHistoryScreen
import com.texasprogram.app.ui.GuideScreen
import com.texasprogram.app.ui.KeepScreenOn
import com.texasprogram.app.service.CSVExport
import com.texasprogram.app.service.ReminderScheduler
import com.texasprogram.app.service.RestTimer
import com.texasprogram.app.ui.Motion
import com.texasprogram.app.ui.OnboardingScreen
import com.texasprogram.app.ui.NotesListScreen
import com.texasprogram.app.ui.PlanScreen
import com.texasprogram.app.ui.ProgressScreen
import com.texasprogram.app.ui.SettingsScreen
import com.texasprogram.app.model.LoadPrescription
import com.texasprogram.app.ui.AppAppearance
import com.texasprogram.app.ui.Theme
import com.texasprogram.app.ui.materialColors
import com.texasprogram.app.ui.TodayScreen
import com.texasprogram.app.ui.RestTimerBar
import com.texasprogram.app.ui.RebrnRestTimerCard
import com.texasprogram.app.ui.pressable
import com.texasprogram.app.service.WorkoutSessionManager
import com.texasprogram.app.ui.ActiveWorkoutSessionScreen
import com.texasprogram.app.ui.rememberTabBackdrop
import com.texasprogram.app.ui.LiquidGlassTabBar
import com.texasprogram.app.ui.MainTabItem
import com.texasprogram.app.ui.MinimizedWorkoutBar
import com.texasprogram.app.ui.WorkoutHubScreen
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {
    /// Самая высокая частота экрана при том же разрешении. Без этой просьбы часть
    /// телефонов (Xiaomi, Samsung в адаптивном режиме) держит приложение на 60 Гц,
    /// даже если экран умеет 90 или 120.
    private fun requestHighestRefreshRate() {
        runCatching {
            val display = if (android.os.Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
            val current = display?.mode ?: return
            val best = display.supportedModes
                .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            if (best.modeId == window.attributes.preferredDisplayModeId) return
            window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // До super: системный экран запуска (чёрный фон и знак) живёт до первого кадра.
        installSplashScreen()
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        // Библиотека упражнений — небольшой файл; нужна и вкладке, и сводке профиля для ленты.
        com.texasprogram.app.model.ExerciseLibrary.load(this)
        requestHighestRefreshRate()
        WorkoutSessionManager.attach(filesDir, RestTimer.get(applicationContext))
        WorkoutSessionManager.attachContext(applicationContext)
        SocialService.init(applicationContext)
        handleDeepLink(intent)
        setContent {
            val store = remember { AppStore.get(applicationContext) }
            val timer = remember { RestTimer.get(applicationContext) }
            // Отсчёт в интерфейсе: сам таймер считает от даты окончания,
            // это лишь перерисовка — на границе каждой секунды до конца.
            LaunchedEffect(timer.endsAtMillis) {
                if (!timer.isRunning) return@LaunchedEffect
                // In the background the alarm owns completion. A UI tick would
                // cancel it before the receiver could show the notification.
                this@MainActivity.lifecycle.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.STARTED) {
                    while (timer.isRunning) {
                        timer.tick()
                        val left = timer.endsAtMillis - System.currentTimeMillis()
                        if (!timer.isRunning) break
                        if (left <= 0) continue
                        val phase = left % 1000L
                        delay(if (phase == 0L) 1000L else phase + 1)
                    }
                }
            }
            // Тема — из настройки, «Как в системе» — по теме телефона. Ставим до
            // первого чтения цветов в этой композиции: экран не мигает чужой темой.
            val light = AppAppearance.load(this@MainActivity).isLight(androidx.compose.foundation.isSystemInDarkTheme())
            if (Theme.isLight != light) Theme.isLight = light
            // Значки строки состояния и навигации — тёмные на светлой теме, светлые на тёмной.
            val view = LocalView.current
            if (!view.isInEditMode) {
                SideEffect {
                    val window = (view.context as? android.app.Activity)?.window ?: return@SideEffect
                    WindowCompat.getInsetsController(window, window.decorView).apply {
                        isAppearanceLightStatusBars = light
                        isAppearanceLightNavigationBars = light
                    }
                }
            }
            val colorScheme = remember(light) { materialColors(light) }
            // Заставка — один раз на запуск, не на каждый поворот экрана.
            var revealed by rememberSaveable { mutableStateOf(false) }
            MaterialTheme(colorScheme = colorScheme, typography = Theme.typography) {
                Box(Modifier.fillMaxSize()) {
                    AppBackground { AppRoot(store, timer) }
                    if (!revealed) LaunchReveal { revealed = true }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // Вернулись из фона: отсчёт сразу догоняет часы, а не ждёт тика.
        RestTimer.get(applicationContext).tick()
        // Неотправленные посты — в путь, как только приложение снова на экране.
        SocialService.flushOutbox()
        val store = AppStore.get(applicationContext)
        runCatching { com.texasprogram.app.service.SocialNotifier.schedule(applicationContext) }
        runCatching { SocialService.maybeAutoBackup(applicationContext, store.profiles, store.active?.id) }
        lifecycleScope.launch {
            SocialService.refreshUnread()
            runCatching { com.texasprogram.app.service.SocialNotifier.checkAndNotify(applicationContext, background = false) }
        }
        // Вышла ли новая версия; вернулись из настроек с разрешением — ставим дальше.
        com.texasprogram.app.service.AppUpdater.onResume(this)
        runCatching { com.texasprogram.app.service.StepsTracker.startIfAuthorized(applicationContext) }
    }

    override fun onStop() {
        super.onStop()
        runCatching { com.texasprogram.app.service.StepsTracker.stop(applicationContext) }
        // Уходим в фон — тренировка ложится на диск сразу, а не через задержку.
        WorkoutSessionManager.writeNow()
        // И профили: система может выгрузить свёрнутое приложение в любой момент.
        AppStore.get(applicationContext).flush()
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        handleDeepLink(intent)
    }

    private fun handleDeepLink(intent: android.content.Intent?) {
        val data = intent?.data ?: return
        if (data.host == "timer") {
            val timer = RestTimer.get(applicationContext)
            when (data.lastPathSegment) {
                "minus30" -> timer.add(-30)
                "add30" -> timer.add(30)
                "stop" -> timer.stop()
            }
            return
        }
    }
}

/// Восстановление из файла копии. Общее для первого экрана и настроек:
/// после переустановки копию можно поднять сразу, не создавая пустой профиль.
@Composable
private fun rememberBackupImport(store: AppStore, onResult: (String) -> Unit): androidx.activity.result.ActivityResultLauncher<Array<String>> {
    val scope = rememberCoroutineScope()
    return rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val context = store.context
        scope.launch {
            val result = try {
                val existingSnapshot = store.profiles
                val parsed = withContext(Dispatchers.IO) {
                    val text = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                    withContext(Dispatchers.Default) {
                        val archive = BackupService.matchExistingProfiles(BackupService.parse(text.orEmpty()), existingSnapshot)
                        archive to archive.profiles.map { BackupService.profile(it) }
                    }
                }
                val (archive, restored) = parsed
                if (restored.isEmpty()) {
                    "В файле нет профилей"
                } else {
                    store.importBackup(archive, restored)
                    SocialService.adoptBackupToken(archive.socialToken)
                    store.active?.let { ReminderScheduler.reschedule(context, it) }
                    "Восстановлено профилей: ${restored.size}. Открыт «${restored.first().name}»."
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: java.io.IOException) {
                "Не удалось восстановить копию STRAIN"
            } catch (_: Exception) {
                "Файл не читается как копия STRAIN"
            }
            onResult(result)
        }
    }
}

@Composable
private fun AppRoot(store: AppStore, timer: RestTimer) {
    if (store.saveFailed) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = store::dismissSaveError,
            title = { Text("Не удалось сохранить профили") },
            text = { Text("Проверь свободное место на телефоне и повтори сохранение.") },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = store::retrySave) { Text("Повторить") }
            },
            dismissButton = {
                androidx.compose.material3.TextButton(onClick = { store.dismissSaveError() }) { Text("Закрыть") }
            }
        )
    }
    val active = store.active
    var addingProfile by remember { mutableStateOf(false) }
    var restoreMessage by remember { mutableStateOf<String?>(null) }
    val restoreLauncher = rememberBackupImport(store) { message ->
        restoreMessage = message
        if (store.active != null) addingProfile = false
    }

    if (active == null || addingProfile) {
        val insets = screenPadding(bottomExtra = 24.dp)
        OnboardingScreen(
            canCancel = store.profiles.isNotEmpty(),
            onCancel = { addingProfile = false },
            onSave = { profile ->
                store.add(profile.copy(name = store.suggestedName()))
                addingProfile = false
            },
            onRestore = { restoreLauncher.launch(arrayOf("application/json", "text/plain", "*/*")) },
            restoreMessage = restoreMessage,
            contentPadding = insets
        )
        return
    }

    MainScaffold(
        store = store,
        profile = active,
        timer = timer,
        onAddProfile = { addingProfile = true }
    )
}

@Composable
private fun MainScaffold(store: AppStore, profile: ProgramProfile, timer: RestTimer, onAddProfile: () -> Unit) {
    var tab by remember(profile.id) { mutableStateOf(MainTabItem.WORKOUT) }
    var benchFocus by remember { mutableStateOf<Int?>(null) }
    var showBenchWave by remember { mutableStateOf(false) }
    var showPlan by remember { mutableStateOf(false) }
    var dayDetail by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var customizing by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var entryTarget by remember { mutableStateOf<com.texasprogram.app.ui.SetEntryTarget?>(null) }
    // Разделы поверх вкладок: список движений, история одного и заметки.
    var showHistoryList by remember { mutableStateOf(false) }
    var historyFor by remember { mutableStateOf<String?>(null) }
    var showNotes by remember { mutableStateOf(false) }
    var showBodyWeight by remember { mutableStateOf(false) }
    // Прежний экран «Сегодня» — из «Тренировки»; профиль — по аватарке; настройки — в профиле.
    var showToday by remember { mutableStateOf(false) }
    var showProfile by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var showGuide by remember { mutableStateOf(false) }

    val isUpperLower = profile.programKind == TrainingProgramKind.UPPER_LOWER

    val openBench: ((Int) -> Unit)? = if (isUpperLower) {
        { session ->
            benchFocus = session
            showBenchWave = true
            dayDetail = null
        }
    } else null

    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    /// Программа, медали и вес — в профиль ленты, когда что-то поменялось.
    fun syncProfileInBackground() {
        store.active?.let { SocialService.scheduleSync(it) }
    }

    var backupMessage by remember { mutableStateOf<String?>(null) }

    // Системные диалоги файлов: приложению не нужны разрешения на хранилище.
    val exportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            backupMessage = withContext(Dispatchers.IO) {
                try {
                    val nutrition = NutritionStore.directory(context)
                    val bytes = BackupService.export(store.profiles, SocialService.token, store.active?.id) { id ->
                        NutritionStore.readDiary(nutrition, id)
                    }.toByteArray()
                    requireNotNull(context.contentResolver.openOutputStream(uri, "wt")).use { it.write(bytes) }
                    "Копия сохранена"
                } catch (_: Exception) {
                    "Не удалось сохранить копию"
                }
            }
        }
    }

    val csvLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("text/csv")
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            backupMessage = withContext(Dispatchers.IO) {
                try {
                    val bytes = CSVExport.bytes(store.profiles)
                    requireNotNull(context.contentResolver.openOutputStream(uri, "wt")).use { it.write(bytes) }
                    "Таблица сохранена"
                } catch (_: Exception) {
                    "Не удалось собрать таблицу"
                }
            }
        }
    }

    val importLauncher = rememberBackupImport(store) { backupMessage = it }

    val miniWorkout = WorkoutSessionManager.isRunning && !WorkoutSessionManager.isPresented
    val standaloneRest = timer.isRunning && !WorkoutSessionManager.isRunning
    val hasAccessory = !SocialService.hidesTabBar && (miniWorkout || standaloneRest)
    val contentPadding = screenPadding(bottomExtra = if (hasAccessory) 190.dp else 110.dp)

    // Поднимаем тренировку, прерванную выгрузкой приложения, — свёрнутой.
    LaunchedEffect(profile.id) {
        // Тренировка другого профиля в этот не пишет.
        WorkoutSessionManager.detachIfOtherProfile(profile)
        WorkoutSessionManager.restoreIfNeeded(profile) { updated -> store.update(updated.id) { updated } }
    }

    // Лента: неотправленные посты — в путь, программа, медали и вес — в профиль.
    LaunchedEffect(Unit) {
        SocialService.flushOutbox()
        SocialService.refreshMe()
        SocialService.scheduleSync(store.active ?: profile)
        // Непрочитанные сообщения и активность — сразу и потом раз в минуту.
        // Идущая тренировка заодно напоминает о себе, чтобы статус у друзей не протух.
        while (true) {
            SocialService.refreshUnread()
            SocialService.reportLive(WorkoutSessionManager.liveStatus)
            delay(60_000)
        }
    }
    // Друзья видят, что идёт тренировка и какой подход.
    LaunchedEffect(Unit) {
        snapshotFlow { WorkoutSessionManager.liveStatus }.collect { SocialService.reportLive(it) }
    }
    LaunchedEffect(profile, SocialService.token, SocialService.connectionVersion) {
        SocialService.scheduleSync(profile)
    }
    // Счёт в челленджах — после каждой тренировки и при запуске; опыт за места
    // дописывается к свежему профилю, без повторов.
    LaunchedEffect(profile.id, profile.completionLog, SocialService.token) {
        ChallengeStore.sync(profile) { awards ->
            store.update(profile.id) { current ->
                current.copy(challengeAwards = current.challengeAwards + awards.filter { award -> current.challengeAwards.none { it.id == award.id } })
            }
        }
    }

    // Профиль на момент нажатия, а не на момент последней перерисовки:
    // два быстрых нажатия по подходам не затирают друг друга.
    val freshProfile = remember(store) { { store.active } }
    val updateProfile = remember(store) { { updated: ProgramProfile -> store.update(updated.id) { updated } } }

    // На Android 13+ уведомления (конец отдыха, отсчёт в шторке) нужно разрешить.
    val notificationPermission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { }
    // Одна и та же функция между перерисовками: иначе вкладка «Тренировка»,
    // которой она передаётся, пересобиралась бы на каждое изменение экрана.
    val currentProfile by rememberUpdatedState(profile)
    val startWorkout = remember(store, notificationPermission) {
        { workout: com.texasprogram.app.service.ScheduledWorkout ->
            if (android.os.Build.VERSION.SDK_INT >= 33 &&
                androidx.core.content.ContextCompat.checkSelfPermission(
                    context, android.Manifest.permission.POST_NOTIFICATIONS
                ) != android.content.pm.PackageManager.PERMISSION_GRANTED
            ) {
                runCatching { notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS) }
            }
            dayDetail = null
            showPlan = false
            showToday = false
            WorkoutSessionManager.requestStart(workout, store.active ?: currentProfile)
        }
    }

    val covered = WorkoutSessionManager.isPresented || showPlan || dayDetail != null || customizing != null ||
        showBenchWave || showHistoryList || historyFor != null || showNotes || showBodyWeight ||
        showToday || showProfile || showSettings || showGuide
    var backAnimation by remember { mutableIntStateOf(0) }
    var horizontalBack by remember { mutableStateOf(false) }
    LaunchedEffect(backAnimation) {
        if (horizontalBack) {
            delay(340)
            horizontalBack = false
        }
    }
    fun backExit(normal: androidx.compose.animation.ExitTransition): androidx.compose.animation.ExitTransition =
        if (horizontalBack) Motion.pushExit() else normal

    BackHandler(enabled = covered) {
        horizontalBack = true
        backAnimation++
        // Match the drawing order so Back always removes the foremost surface.
        when {
            showBodyWeight -> showBodyWeight = false
            showNotes -> showNotes = false
            historyFor != null -> historyFor = null
            showHistoryList -> showHistoryList = false
            WorkoutSessionManager.isPresented -> when {
                WorkoutSessionManager.showingNoteSheet -> WorkoutSessionManager.showingNoteSheet = false
                WorkoutSessionManager.showingSummary -> WorkoutSessionManager.showingSummary = false
                WorkoutSessionManager.showingZeroSetsAlert -> WorkoutSessionManager.showingZeroSetsAlert = false
                else -> WorkoutSessionManager.minimize()
            }
            showBenchWave -> {
                showBenchWave = false
                benchFocus = null
            }
            customizing != null -> customizing = null
            dayDetail != null -> dayDetail = null
            showPlan -> showPlan = false
            showGuide -> showGuide = false
            showSettings -> showSettings = false
            showProfile -> showProfile = false
            showToday -> showToday = false
        }
    }

    // Телефон лежит на лавке между подходами — гасить экран тут незачем.
    KeepScreenOn(profile.keepScreenOn)
    val tabBackdrop = rememberTabBackdrop()
    val density = LocalDensity.current
    var bannerHeight by remember { mutableStateOf(0.dp) }

    Box(Modifier.fillMaxSize().then(rememberEdgeSwipeBack())) {
        // Открытые вкладки живут дальше: при возврате экран не собирается заново —
        // без пустого кадра, перезагрузки ленты и рывка анимации.
        // Пока поверх вкладок открыт полноэкранный раздел, вкладку под ним
        // не пересчитываем — её не видно, а отметки подходов идут часто.
        // Вкладка передаётся лямбдой: её смена перестраивает только KeepAliveTabs,
        // а не весь этот экран — и открываемая вкладка не пересобирается заново.
        KeepAliveTabs(selectedTab = { tab }, frozen = covered, modifier = tabBackdrop.source()) { current ->
            when (current) {
                MainTabItem.WORKOUT -> WorkoutHubScreen(
                    profile = profile,
                    contentPadding = contentPadding,
                    onStartWorkout = { workout -> startWorkout(workout) },
                    onOpenPlan = { showPlan = true },
                    onOpenToday = { showToday = true },
                    onUpdateProfile = { updated -> store.update(updated.id) { updated } },
                    onOpenProfile = { showProfile = true },
                    onOpenNutrition = { tab = MainTabItem.NUTRITION },
                    onOpenSettings = { showSettings = true }
                )
                // Плашка обновления не должна перекрывать переключатель разделов.
                MainTabItem.PROGRESS -> Box(Modifier.padding(top = bannerHeight)) {
                    ProgressScreen(
                        profile = profile,
                        contentPadding = contentPadding,
                        onOpenHistory = { showHistoryList = true },
                        onOpenNotes = { showNotes = true },
                        onOpenBodyWeight = { showBodyWeight = true },
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        onOpenProfile = { showProfile = true }
                    )
                }
                MainTabItem.NUTRITION -> com.texasprogram.app.ui.NutritionScreen(
                    profile = profile,
                    contentPadding = contentPadding,
                    onUpdate = { updated -> store.update(updated.id) { updated } },
                    onOpenProfile = { showProfile = true }
                )
                MainTabItem.COMMUNITY -> key(SocialService.accountVersion) {
                    SocialHubScreen(
                        profile = profile,
                        contentPadding = contentPadding,
                        onOpenProfile = { showProfile = true }
                    )
                }
            }
        }

        // Плашки сверху поверх любой вкладки: друг зовёт тренироваться вместе
        // и вышла новая версия приложения.
        Column(
            Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 4.dp)
                .onSizeChanged { bannerHeight = with(density) { it.height.toDp() } },
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            val invite = SocialService.together.incoming.firstOrNull()
            AnimatedVisibility(
                visible = invite != null,
                enter = slideInVertically { -it } + fadeIn(),
                exit = slideOutVertically { -it } + fadeOut()
            ) {
                invite?.let { TogetherInviteBanner(it) }
            }
            com.texasprogram.app.ui.AppUpdateBanner()
        }

        Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding()) {
            // Панель скрывается в переписке, чтобы освободить место для ввода.
            val chrome = !SocialService.hidesTabBar
            AnimatedVisibility(
                visible = chrome,
                enter = fadeIn(tween(150)),
                exit = fadeOut(tween(120))
            ) {
                RebrnRestTimerCard(timer, Modifier.padding(bottom = 12.dp), visible = standaloneRest)
            }
            AnimatedVisibility(
                visible = chrome && miniWorkout,
                enter = fadeIn(tween(150)),
                exit = fadeOut(tween(120))
            ) {
                MinimizedWorkoutBar(timer = timer)
            }
            // Карточка сама прячется и показывается с анимацией.
            AnimatedVisibility(
                visible = chrome,
                enter = fadeIn(tween(150)),
                exit = fadeOut(tween(120))
            ) {
                LiquidGlassTabBar(
                    backdrop = tabBackdrop,
                    selectedTab = tab,
                    onTabSelected = { tab = it },
                    // Повторное нажатие: из вложенного экрана — к началу вкладки, на нём — наверх.
                    onReselect = { com.texasprogram.app.ui.TabReselect.fire(it) },
                    // Новая активность, сообщения или вызовы — на «Сообществе».
                    badges = buildSet {
                        if (SocialService.unseenActivity > 0 || SocialService.unreadMessages > 0 || SocialService.challengeInvites > 0) {
                            add(MainTabItem.COMMUNITY)
                        }
                    }
                )
            }
        }

        // Экран «Сегодня» с точками подходов и настройки — поверх вкладок.
        AnimatedContent(
            targetState = showToday,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "today"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    TodayScreen(
                        profile = profile,
                        timer = timer,
                        onToggleDay = { workout ->
                            store.updateActive { it.toggleCompleted(workout.week, workout.day.number, scheduledBench = workout.benchSession) }
                            syncProfileInBackground()
                        },
                        onToggleSet = { workout, exercise, dot ->
                            val latest = store.active ?: profile
                            val adds = latest.willAddSet(workout.week, workout.day.number, exercise, dot)
                            store.updateActive { it.toggleSet(workout.week, workout.day.number, exercise, dot) }
                            if (adds) {
                                val updated = store.active
                                if (updated != null && !updated.isCompleted(workout.week, workout.day.number) && updated.allSetsDone(workout)) {
                                    timer.stop()
                                    store.updateActive { it.toggleCompleted(workout.week, workout.day.number, scheduledBench = workout.benchSession) }
                                    syncProfileInBackground()
                                } else {
                                    val completedCount = updated?.completedSets(workout.week, workout.day.number, exercise) ?: 0
                                    val weightVal = (exercise.load as? LoadPrescription.Kilograms)?.value
                                    val weightStr = if (weightVal != null) "${com.texasprogram.app.model.formatWeight(weightVal)} кг" else ""
                                    val details = if (weightStr.isNotEmpty()) "$weightStr × ${exercise.reps}" else "${exercise.reps} повт."
                                    timer.start(
                                        seconds = latest.defaultRestSeconds.toLong(),
                                        exerciseName = exercise.name,
                                        setDetails = details,
                                        completedSets = completedCount,
                                        totalSets = exercise.sets
                                    )
                                }
                            }
                        },
                        onSelectRest = { seconds -> store.updateActive { it.copy(defaultRestSeconds = seconds) } },
                        onOpenBench = openBench,
                        onOpenDay = { week, day -> dayDetail = week to day },
                        onCustomize = { week, day -> customizing = week to day },
                        onUpdateProfile = { updated -> store.update(updated.id) { updated } },
                        onHoldSet = { workout, exercise, dot ->
                            entryTarget = com.texasprogram.app.ui.SetEntryTarget(
                                workout.week, workout.day.number, exercise, dot
                            )
                        },
                        onOpenHistory = { name -> historyFor = name },
                        onSettings = { showSettings = true },
                        onStartWorkout = { workout -> startWorkout(workout) },
                        contentPadding = screenPadding(bottomExtra = 110.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showToday = false }
                }
            }
        }

        AnimatedContent(
            targetState = showProfile,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "profile"
        ) { visible ->
            if (visible) {
                androidx.compose.runtime.CompositionLocalProvider(
                    com.texasprogram.app.ui.LocalTabActive provides (!showSettings && !showGuide)
                ) {
                    Box(Modifier.fillMaxSize().background(Theme.base)) {
                        ProfileTabScreen(
                            profile = profile,
                            contentPadding = screenPadding(bottomExtra = 32.dp),
                            onSettings = { showSettings = true },
                            onUpdateProfile = { updated ->
                                store.updateActive { current -> if (current.id == updated.id) updated else current }
                            },
                            onClose = { showProfile = false }
                        )
                    }
                }
            }
        }

        AnimatedContent(
            targetState = showSettings,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "settings"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    SettingsScreen(
                        profile = profile,
                        profiles = store.profiles,
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        onSwitchProfile = { id -> store.setActive(id) },
                        onAddProfile = { onAddProfile() },
                        onDeleteProfile = {
                            // Начатая тренировка удаляемого профиля уходит вместе с ним.
                            WorkoutSessionManager.forgetProfile(profile.id)
                            store.delete(profile.id)
                        },
                        onExportBackup = { exportLauncher.launch(BackupService.FILE_NAME) },
                        onImportBackup = { importLauncher.launch(arrayOf("application/json", "text/plain", "*/*")) },
                        onExportCsv = { csvLauncher.launch(CSVExport.FILE_NAME) },
                        backupMessage = backupMessage,
                        onClose = { showSettings = false },
                        onOpenGuide = { showGuide = true },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                }
            }
        }

        // Инструкция — поверх настроек, из которых её открыли.
        AnimatedContent(
            targetState = showGuide,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "guide"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    GuideScreen(programKind = profile.programKind, contentPadding = screenPadding(bottomExtra = 32.dp))
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showGuide = false }
                }
            }
        }

        // Модальный экран плана тренировок. Ниже дня и его правки: день,
        // открытый из плана, должен лечь поверх плана, а не под него.
        AnimatedContent(
            targetState = showPlan,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "plan"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    PlanScreen(
                        profile = profile,
                        onOpenDay = { week, day -> dayDetail = week to day },
                        onCycleUpdate = { updated ->
                            store.update(profile.id) { latest ->
                                if (WorkoutSessionManager.isRunning || latest.cycleNumber != profile.cycleNumber ||
                                    latest.programKind != profile.programKind || latest.planEdits != profile.planEdits ||
                                    latest.customProgram != profile.customProgram || latest.cycleWeeks != profile.cycleWeeks ||
                                    latest.completedDayKeys != profile.completedDayKeys || latest.skipped != profile.skipped) latest
                                else latest.copy(cycleWeeks = updated.cycleWeeks, customProgram = updated.customProgram,
                                    pausedRules = updated.pausedRules, planEdits = updated.planEdits)
                            }
                            syncProfileInBackground()
                        },
                        onSkipChange = { week, day, skipID ->
                            store.update(profile.id) { latest ->
                                val active = WorkoutSessionManager.activeWorkout
                                if (latest.cycleNumber != profile.cycleNumber || latest.isPeaking != profile.isPeaking ||
                                    latest.isCompleted(week, day) || (active?.week == week && active.day.number == day)) latest
                                else if (skipID == null) latest.markSkipped(week, day, false)
                                else latest.activeSkips.firstOrNull { it.id == skipID }?.let { latest.removeSkip(it) } ?: latest
                            }
                            syncProfileInBackground()
                        },
                        onSetCurrent = { week, day ->
                            store.update(profile.id) { it.setCurrentWorkout(week, day) }
                            syncProfileInBackground()
                        },
                        onSwitchProgram = { selected ->
                            store.update(profile.id) { it.switchProgram(selected) }
                            syncProfileInBackground()
                        },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showPlan = false }
                }
            }
        }

        // Детали дня и настройки — поверх вкладок, как модальные экраны в iOS.
        AnimatedContent(
            targetState = dayDetail,
            transitionSpec = {
                Motion.pushEnter() togetherWith Motion.pushExit()
            },
            label = "detail"
        ) { detail ->
            if (detail != null) {
                val (week, dayNumber) = detail
                val day = profile.workoutPlan.weeks
                    .firstOrNull { it.number == week }?.days?.firstOrNull { it.number == dayNumber }
                if (day != null) {
                    val scheduled = profile.schedule().allPending
                        .firstOrNull { it.week == week && it.day.number == dayNumber }
                    Box(Modifier.fillMaxSize().background(Theme.base)) {
                        DayDetailScreen(
                            profile = profile,
                            week = week,
                            day = day,
                            scheduled = scheduled,
                            onStartWorkout = startWorkout,
                            onToggleDay = { w, d ->
                                store.updateActive { it.toggleCompleted(w, d, scheduledBench = scheduled?.benchSession) }
                                syncProfileInBackground()
                            },
                            onToggleSet = { exercise, dot ->
                                val latest = store.active ?: profile
                                val adds = latest.willAddSet(week, dayNumber, exercise, dot)
                                store.updateActive { it.toggleSet(week, dayNumber, exercise, dot) }
                                if (adds) {
                                    // С названием и подходами — как на «Главном»: в шторке
                                    // и на карточке отдыха видно, после чего отдыхаешь.
                                    val updated = store.active
                                    if (updated != null && scheduled != null && !updated.isCompleted(week, dayNumber) && updated.allSetsDone(scheduled)) {
                                        timer.stop()
                                        store.updateActive { it.toggleCompleted(week, dayNumber, scheduledBench = scheduled.benchSession) }
                                        syncProfileInBackground()
                                    } else {
                                        timer.start(
                                            seconds = latest.defaultRestSeconds.toLong(),
                                            exerciseName = exercise.name,
                                            completedSets = updated?.completedSets(week, dayNumber, exercise) ?: 0,
                                            totalSets = exercise.sets
                                        )
                                    }
                                }
                            },
                            onOpenBench = openBench,
                            onCustomize = { customizing = week to dayNumber },
                            onUpdateProfile = { updated -> store.update(updated.id) { updated } },
                            onHoldSet = { exercise, dot ->
                                entryTarget = com.texasprogram.app.ui.SetEntryTarget(week, dayNumber, exercise, dot)
                            },
                            onOpenHistory = { name -> historyFor = name },
                            contentPadding = screenPadding(bottomExtra = 32.dp)
                        )
                        CloseButton(Modifier.align(Alignment.TopEnd)) { dayDetail = null }
                    }
                }
            }
        }

        entryTarget?.let { target ->
            com.texasprogram.app.ui.SetEntryDialog(
                profile = profile,
                target = target,
                onDismiss = { entryTarget = null },
                onUpdate = { updated -> store.update(updated.id) { updated } }
            )
        }

        AnimatedContent(
            targetState = customizing,
            transitionSpec = {
                Motion.sheetEnter() togetherWith backExit(Motion.sheetExit())
            },
            label = "customize"
        ) { target ->
            if (target != null) {
                val (week, dayNumber) = target
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    var editorCloseRequest by remember(target) { mutableIntStateOf(0) }
                    DayCustomizeScreen(
                        sourceProfile = profile,
                        week = week,
                        dayNumber = dayNumber,
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        contentPadding = screenPadding(bottomExtra = 32.dp),
                        closeRequest = editorCloseRequest,
                        onClose = { customizing = null }
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { editorCloseRequest++ }
                }
            }
        }

        // Модальный экран жимовой волны
        AnimatedContent(
            targetState = showBenchWave,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "benchFocus"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    BenchWaveScreen(
                        profile = profile,
                        focused = benchFocus,
                        onFocusHandled = { benchFocus = null },
                        onToggleBench = { index ->
                            store.updateActive { it.toggleBenchCompleted(index) }
                        },
                        onSetCurrentBench = { index ->
                            store.updateActive { it.setCurrentBenchSession(index) }
                        },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) {
                        showBenchWave = false
                        benchFocus = null
                    }
                }
            }
        }

        // Полноэкранный режим активной тренировки
        AnimatedContent(
            targetState = WorkoutSessionManager.isPresented,
            transitionSpec = {
                Motion.sheetEnter() togetherWith backExit(Motion.sheetExit())
            },
            label = "activeWorkout"
        ) { presented ->
            if (presented) {
                ActiveWorkoutSessionScreen(
                    profile = freshProfile,
                    restTimer = timer,
                    onUpdateProfile = updateProfile
                )
            }
        }

        // Просят начать другую тренировку, пока идёт эта: не подменяем молча.
        WorkoutSessionManager.pendingWorkout?.let { next ->
            val current = WorkoutSessionManager.activeWorkout
            androidx.compose.material3.AlertDialog(
                modifier = Modifier.popIn(),
                onDismissRequest = { WorkoutSessionManager.cancelReplace(store.active ?: profile, updateProfile) },
                containerColor = Theme.dialog,
                title = { Text("Идёт другая тренировка", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
                text = {
                    Text(
                        "Сейчас идёт «${current?.fullTitle.orEmpty()}». Начать «${next.fullTitle}»? Отметки текущей тренировки будут отменены.",
                        color = Theme.textSecondary
                    )
                },
                confirmButton = {
                    androidx.compose.material3.TextButton(onClick = {
                        WorkoutSessionManager.confirmReplace(store.active ?: profile, updateProfile)
                    }) { Text("Начать новую", color = Theme.record, fontWeight = FontWeight.Bold) }
                },
                dismissButton = {
                    androidx.compose.material3.TextButton(onClick = { WorkoutSessionManager.cancelReplace(store.active ?: profile, updateProfile) }) {
                        Text("Продолжить текущую", color = Theme.accent)
                    }
                }
            )
        }

        // Список движений, история одного и заметки — тоже поверх вкладок.
        AnimatedContent(
            targetState = showHistoryList,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "historyList"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    ExerciseHistoryListScreen(
                        profile = profile,
                        onOpen = { name -> historyFor = name },
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showHistoryList = false }
                }
            }
        }

        AnimatedContent(
            targetState = historyFor,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "history"
        ) { name ->
            if (name != null) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    ExerciseHistoryScreen(
                        profile = profile,
                        name = name,
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { historyFor = null }
                }
            }
        }

        AnimatedContent(
            targetState = showNotes,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "notes"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    NotesListScreen(
                        profile = profile,
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showNotes = false }
                }
            }
        }

        AnimatedContent(
            targetState = showBodyWeight,
            transitionSpec = { Motion.modalEnter() togetherWith backExit(Motion.modalExit()) },
            label = "bodyWeight"
        ) { visible ->
            if (visible) {
                Box(Modifier.fillMaxSize().background(Theme.base)) {
                    BodyWeightScreen(
                        profile = profile,
                        onUpdate = { updated -> store.update(updated.id) { updated } },
                        contentPadding = screenPadding(bottomExtra = 32.dp)
                    )
                    CloseButton(Modifier.align(Alignment.TopEnd)) { showBodyWeight = false }
                }
            }
        }

        // Опыт за тренировку — когда её экран уже уехал вниз.
        val gain = com.texasprogram.app.service.ProgressionEvents.pending
        androidx.compose.animation.AnimatedVisibility(
            visible = gain != null && !WorkoutSessionManager.isPresented,
            enter = androidx.compose.animation.fadeIn(),
            exit = androidx.compose.animation.fadeOut()
        ) {
            // На выходе pending уже пуст — дорисовываем последнее значение.
            val last = remember { arrayOfNulls<com.texasprogram.app.service.ProgressionEvents.Gain>(1) }
            if (gain != null) last[0] = gain
            last[0]?.let { current ->
                com.texasprogram.app.ui.LevelUpOverlay(current) {
                    com.texasprogram.app.service.ProgressionEvents.pending = null
                }
            }
        }
    }

    // Напоминания пересобираем при запуске и на каждое изменение настроек:
    // будильники не переживают перезагрузку телефона.
    // Профиль и режим расписания — тоже ключи: сменил профиль или очередь
    // на дни недели — напоминания должны встать по новым дням и с новым текстом.
    LaunchedEffect(
        profile.id,
        profile.reminderEnabled,
        profile.reminderHour,
        profile.reminderMinute,
        profile.weekdays,
        profile.scheduleMode,
        profile.trainingTimes,
        profile.reminderOffsets,
        profile.pauseStartEpochDay,
        profile.skipped,
        profile.deferredEpochDay
    ) {
        ReminderScheduler.reschedule(context, profile)
        // Напоминания о добавках — по дневнику этого профиля.
        NutritionStore.get(context).open(profile.id)
        NutritionStore.get(context).rescheduleReminders()
        // Будильник без разрешения на уведомления срабатывает молча: на Android 13+
        // просим его, как только напоминания включены, а не только при старте тренировки.
        if (profile.reminderEnabled && android.os.Build.VERSION.SDK_INT >= 33 &&
            androidx.core.content.ContextCompat.checkSelfPermission(
                context, android.Manifest.permission.POST_NOTIFICATIONS
            ) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            runCatching { notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS) }
        }
    }
}


@Composable
private fun CloseButton(modifier: Modifier = Modifier, onClick: () -> Unit) {
    val topInset = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    Box(
        modifier
            .padding(top = topInset + 12.dp, end = 16.dp)
            .size(40.dp)
            .pressable(onClick = onClick)
            .background(Theme.surfaceSoft, androidx.compose.foundation.shape.CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Text("✕", color = Theme.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    }
}

/// Отступы под системные панели плюс поля экрана.
@Composable
private fun screenPadding(bottomExtra: androidx.compose.ui.unit.Dp): PaddingValues {
    val insets = WindowInsets.systemBars.asPaddingValues()
    return PaddingValues(
        start = 16.dp,
        end = 16.dp,
        top = insets.calculateTopPadding() + 8.dp,
        bottom = insets.calculateBottomPadding() + bottomExtra
    )
}

/// Вкладки, открытые хотя бы раз, остаются в памяти; видна только выбранная.
/// Переход — короткое проявление и сдвиг на 24 dp, рисуется слоем без пересборки
/// экранов.
///
/// Скрытая вкладка остаётся размещённой, но прозрачной: прозрачный слой система
/// не рисует, а при показе его не надо заново раскладывать и записывать — смена
/// вкладки, даже на ходу под пальцем, это только смена прозрачности. Касания
/// скрытой вкладке не достаются: выбранная лежит сверху и ловит их целиком,
/// а скрытая гасит всё, что до неё дошло.
///
/// Скрытая вкладка ещё и «заморожена»: она держит прежний экран и не
/// пересчитывается на каждую отметку подхода. Так же — видимая, пока поверх
/// открыт полноэкранный раздел (`frozen`): её всё равно не видно.
@Composable
private fun KeepAliveTabs(
    selectedTab: () -> MainTabItem,
    frozen: Boolean,
    modifier: Modifier,
    content: @Composable (MainTabItem) -> Unit
) {
    val selected = selectedTab()
    val visited = remember { mutableStateListOf(selected) }
    if (selected !in visited) visited.add(selected)
    // Остальные вкладки собираются заранее, по одной: когда ведёшь пальцем
    // по панели, они открываются мгновенно, без сборки на лету. Собираем только
    // в паузу — когда экран ничего не рисует. Пока листают ленту или идёт
    // анимация, не мешаем; если пауз нет (идёт отдых с таймером), ждём не дольше 5 с.
    val view = LocalView.current
    LaunchedEffect(Unit) {
        var lastDraw = SystemClock.uptimeMillis()
        val onDraw = ViewTreeObserver.OnDrawListener { lastDraw = SystemClock.uptimeMillis() }
        view.viewTreeObserver.addOnDrawListener(onDraw)
        try {
            for (item in MainTabItem.entries) {
                if (item in visited) continue
                delay(900)
                val waitUntil = SystemClock.uptimeMillis() + 5_000
                while (SystemClock.uptimeMillis() - lastDraw < 350 && SystemClock.uptimeMillis() < waitUntil) delay(120)
                if (item !in visited) visited.add(item)
            }
        } finally {
            if (view.viewTreeObserver.isAlive) view.viewTreeObserver.removeOnDrawListener(onDraw)
        }
    }
    Box(modifier.fillMaxSize()) {
        for (item in MainTabItem.entries) {
            if (item !in visited) continue
            key(item) {
                val active = item == selected
                // Новый экран берём, только пока вкладку видно и её ничто не закрывает.
                val held = remember { arrayOfNulls<@Composable (MainTabItem) -> Unit>(1) }
                if ((active && !frozen) || held[0] == null) held[0] = content
                Box(
                    Modifier
                        .fillMaxSize()
                        .zIndex(if (active) 1f else 0f)
                        .graphicsLayer { alpha = if (active) 1f else 0f }
                        .then(if (active) CatchTouches else SwallowTouches)
                ) {
                    androidx.compose.runtime.CompositionLocalProvider(com.texasprogram.app.ui.LocalTabActive provides (active && !frozen)) {
                        TabContent(held[0]!!, item)
                    }
                }
            }
        }
    }
}

/// Выбранная вкладка «ловит» касание в любой своей точке, даже пустой: иначе
/// оно провалилось бы к скрытой вкладке под ней.
private val CatchTouches = Modifier.pointerInput(Unit) {
    awaitPointerEventScope { while (true) awaitPointerEvent(PointerEventPass.Final) }
}

/// Скрытая вкладка гасит касания раньше своих кнопок и списков — и не читается TalkBack.
private val SwallowTouches = Modifier
    .pointerInput(Unit) {
        awaitPointerEventScope {
            while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
        }
    }
    .clearAndSetSemantics {}

/// Отдельная функция — чтобы Compose мог пропустить её целиком, когда экран
/// вкладки тот же самый (заморожен).
@Composable
private fun TabContent(content: @Composable (MainTabItem) -> Unit, item: MainTabItem) {
    content(item)
}
