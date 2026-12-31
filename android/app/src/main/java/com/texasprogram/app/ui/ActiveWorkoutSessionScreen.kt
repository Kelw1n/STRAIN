package com.texasprogram.app.ui

import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import com.texasprogram.app.model.suggestedCycle
import com.texasprogram.app.model.resizeCycle
import com.texasprogram.app.model.PersonalRule
import com.texasprogram.app.model.PersonalStage
import com.texasprogram.app.model.personalRule
import com.texasprogram.app.model.TrainingProgramKind
import com.texasprogram.app.service.FullBodyLevel
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.draw.drawBehind
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.expandVertically
import com.texasprogram.app.service.L
import com.texasprogram.app.service.PlateCalculator
import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.snapshotFlow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListItemInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Scale
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.Notes
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.AvTimer
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.VolumeOff
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.onClick
import com.texasprogram.app.service.L10n
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import kotlin.math.cos
import kotlin.math.sin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.AwaitPointerEventScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalViewConfiguration
import kotlin.math.abs
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.formatTonnage
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.ActiveExerciseState
import com.texasprogram.app.service.ActiveSetState
import com.texasprogram.app.service.RecordNotice
import com.texasprogram.app.service.RestTimer
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.WorkoutSessionManager
import com.texasprogram.app.model.WarmUp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import java.util.Locale
import kotlin.math.roundToInt

// Цвета экрана — как в iOS-версии: чистый чёрный фон и карточки чуть светлее.
private val ScreenBlack: Color get() = Theme.tone(0xFF000000)
private val CardColor: Color get() = Theme.tone(0xFF161616)
private val CardLifted: Color get() = Theme.tone(0xFF1F1F1F)
private val FieldColor: Color get() = Theme.tone(0xFF242424)
private val FieldFocused: Color get() = Theme.tone(0xFF303030)

/// Высота свёрнутой карточки при перестановке и зазор между ними.
private val ROW_HEIGHT = 76.dp
private val ROW_SPACING = 10.dp

// MARK: - Секундомер

/// Секундомер тренировки. Тикает сам: раз в секунду перерисовывается только
/// этот текст, а не весь экран, как было, когда время читалось в корне.
@Composable
fun SessionClock(
    modifier: Modifier = Modifier,
    fontSize: TextUnit = 26.sp,
    color: Color = Theme.ink,
    rolling: Boolean = false
) {
    val start = WorkoutSessionManager.startMillis
    var seconds by remember(start) { mutableIntStateOf(WorkoutSessionManager.elapsedSeconds()) }
    LaunchedEffect(start) {
        while (true) {
            val now = System.currentTimeMillis()
            seconds = WorkoutSessionManager.elapsedSeconds(now)
            // До следующей целой секунды от старта — цифры не «плывут» относительно часов.
            val phase = Math.floorMod(now - start, 1000L)
            delay((1000L - phase).coerceAtLeast(16L))
        }
    }
    val style = TextStyle(
        color = color,
        fontSize = fontSize,
        fontWeight = FontWeight.Black,
        fontFeatureSettings = "tnum"
    )
    if (rolling) {
        RollingText(formatClock(seconds), style, modifier)
    } else {
        Text(formatClock(seconds), style = style, modifier = modifier, maxLines = 1)
    }
}

fun formatClock(seconds: Int): String {
    val hours = seconds / 3600
    val mins = (seconds % 3600) / 60
    val secs = seconds % 60
    return if (hours > 0) String.format(Locale.US, "%d:%02d:%02d", hours, mins, secs)
    else String.format(Locale.US, "%02d:%02d", mins, secs)
}

// MARK: - Свёрнутая панель активной тренировки

@Composable
fun MinimizedWorkoutBar(modifier: Modifier = Modifier, timer: RestTimer? = null) {
    val workout = WorkoutSessionManager.activeWorkout ?: return
    val haptics = rememberHapticEngine()
    val total = WorkoutSessionManager.totalSetsCount
    val shape = RoundedCornerShape(20.dp)

    Row(
        modifier = modifier
            .fillMaxWidth()
            // Снизу зазор побольше: линза выбранной вкладки выпирает над панелью
            // и иначе налезала на плашку — выглядело, будто кнопки слились.
            .padding(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 12.dp)
            .pressable {
                haptics.medium()
                WorkoutSessionManager.expand()
            }
            .graphicsLayer {
                shadowElevation = 12.dp.toPx()
                this.shape = shape
                clip = true
            }
            .background(Theme.tone(0xF21A1A1E))
            .border(
                1.dp,
                Brush.linearGradient(listOf(Theme.ink.copy(alpha = 0.28f), Theme.ink.copy(alpha = 0.06f))),
                shape
            )
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(Icons.Filled.FitnessCenter, null, tint = Theme.ink,
            modifier = Modifier.size(30.dp).background(Theme.ink.copy(alpha = 0.08f), CircleShape).padding(6.dp))
        Spacer(Modifier.width(10.dp))

        Column(Modifier.weight(1f)) {
            Text(
                text = "${workout.weekdayName.lowercase().replaceFirstChar { it.titlecase() }} · ${workout.day.title}",
                color = Theme.ink,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = "${WorkoutSessionManager.totalCompletedSets} из $total " +
                    RuPlural.word(total, "подхода", "подходов", "подходов"),
                color = Theme.ink.copy(alpha = 0.55f),
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
        }

        Spacer(Modifier.width(8.dp))

        Row(
            Modifier
                .background(Theme.accent.copy(alpha = 0.15f), CircleShape)
                .padding(horizontal = 10.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            if (timer != null && timer.isRunning) {
                Text("Отдых", color = Theme.accent, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                Text(timer.remainingText, color = Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            } else {
                Icon(Icons.Filled.Timer, null, tint = Theme.accent, modifier = Modifier.size(12.dp))
                SessionClock(fontSize = 13.sp, color = Theme.accent, rolling = true)
            }
        }

        Spacer(Modifier.width(6.dp))

        Icon(
            Icons.Filled.KeyboardArrowUp,
            contentDescription = "Развернуть",
            tint = Theme.ink.copy(alpha = 0.7f),
            modifier = Modifier.size(20.dp)
        )
    }
}

// MARK: - Действия экрана

/// Все действия экрана в одном неизменном объекте. Карточкам передаётся он,
/// а не профиль: профиль меняется на каждый отмеченный подход, и с ним
/// перерисовывались бы все карточки и строки. Профиль берётся свежий
/// в момент нажатия — два быстрых нажатия не затирают друг друга.
@Stable
private class SessionActions(
    private val profile: () -> ProgramProfile?,
    private val update: (ProgramProfile) -> Unit,
    private val timer: RestTimer,
    private val haptics: Haptics
) {
    private val manager = WorkoutSessionManager

    private inline fun withProfile(block: (ProgramProfile) -> Unit) {
        profile()?.let(block)
    }

    fun toggle(ex: Int, set: Int) = withProfile {
        val wasDone = manager.exercises.getOrNull(ex)?.sets?.getOrNull(set)?.isDone ?: return@withProfile
        if (wasDone) haptics.light() else haptics.success()
        manager.toggleSetDone(ex, set, it, timer, update)
    }

    fun weight(ex: Int, set: Int, value: Double) = withProfile { manager.setWeight(value, ex, set, it, update) }
    fun reps(ex: Int, set: Int, value: Int) = withProfile { manager.setReps(value, ex, set, it, update) }

    fun toggleWarmUp(exerciseId: Long, step: WarmUp.Step): Boolean {
        if (profile() == null) return false
        haptics.light()
        return manager.toggleWarmUp(step, exerciseId)
    }

    fun previous(ex: Int, set: Int) = withProfile {
        haptics.light()
        manager.applyPrevious(ex, set, it, update)
    }

    fun delete(ex: Int, set: Int) = withProfile {
        haptics.medium()
        manager.deleteSet(ex, set, it, update)
    }

    fun addSet(ex: Int) = withProfile {
        haptics.light()
        manager.addSet(ex)
    }

    fun move(from: Int, to: Int) = withProfile {
        haptics.light()
        manager.moveExercise(from, to)
    }

    fun chooseRest(ex: Int) = withProfile {
        manager.customRestTargetExerciseIndex = ex
    }

    fun chooseArt(name: String) = withProfile {
        manager.artTarget = name
    }

    fun chooseSwap(ex: Int) = withProfile {
        manager.swapTarget = ex
    }

    fun swap(ex: Int, suggestion: com.texasprogram.app.model.ExerciseSwap.Suggestion, scope: com.texasprogram.app.model.SwapScope) = withProfile {
        haptics.success()
        manager.swapExercise(ex, suggestion, scope, it, update)
    }

    fun joinSuperset(keys: Set<String>) = withProfile { manager.joinSuperset(keys, it, update) }
    fun splitSuperset(index: Int) = withProfile { manager.splitSuperset(index, it, update) }

    fun currentProfile(): ProgramProfile? = profile()

    fun step(name: String): Double = profile()?.weightStep(name) ?: com.texasprogram.app.model.AccessoryHint.STEP

    fun changeRule(lift: String, rule: PersonalRule?, extendTo: Int? = null): Boolean {
        val current = profile() ?: return false
        val active = if (extendTo != null && extendTo > current.workoutPlan.weeks.size) current.resizeCycle(extendTo) else current
        return manager.changeRule(rule, lift, active, update)
    }

    fun changeStep(ex: Int, step: Double) = withProfile {
        haptics.light()
        manager.changeWeightStep(step, ex, it, update)
    }

    fun adjustWeight(ex: Int, delta: Double) = withProfile {
        haptics.light()
        manager.adjustActiveSetWeight(ex, delta, it, update)
    }

    fun applyExactWeight(ex: Int, sIdx: Int, value: Double) = withProfile {
        haptics.light()
        manager.setWeight(value, ex, sIdx, it, update)
    }

    fun adjustExactWeight(ex: Int, sIdx: Int, delta: Double) = withProfile {
        val current = manager.exercises.getOrNull(ex)?.sets?.getOrNull(sIdx)?.weight ?: return@withProfile
        val next = (kotlin.math.round((current + delta) * 4.0) / 4.0).coerceIn(0.0, 1000.0)
        haptics.selection()
        manager.setWeight(next, ex, sIdx, it, update)
    }

    fun adjustExactReps(ex: Int, sIdx: Int, delta: Int) = withProfile {
        val current = manager.exercises.getOrNull(ex)?.sets?.getOrNull(sIdx)?.reps ?: return@withProfile
        val next = (current + delta).coerceIn(0, 999)
        haptics.selection()
        manager.setReps(next, ex, sIdx, it, update)
    }

    fun exerciseNote(name: String): String = profile()?.exerciseNote(name).orEmpty()

    fun setExerciseNote(name: String, note: String) = withProfile {
        haptics.success()
        update(it.withExerciseNote(name, note))
    }
}

// MARK: - Перестановка упражнений

/// Перетаскивание упражнения пальцем — как в iOS-версии.
///
/// Удержание шапки сворачивает все карточки до строк одной высоты: место,
/// куда встанет упражнение, считается делением. Пока палец ведёт, список
/// не трогаем — соседи расступаются смещением в слое (без перекомпоновки).
/// На отпускании строка доезжает до места, и только тогда порядок меняется —
/// в том же кадре смещения сбрасываются, поэтому картинка не дёргается.
@Stable
private class ExerciseReorder(
    private val scope: CoroutineScope,
    private val listState: LazyListState,
    private val haptics: Haptics,
    private val onBegin: () -> Unit
) {
    var stepPx = 0f

    var draggingId by mutableStateOf<Long?>(null)
        private set
    private var startIndex by mutableIntStateOf(0)
    private var target by mutableIntStateOf(0)
    private var translation by mutableFloatStateOf(0f)
    private val shifts = mutableStateMapOf<Long, Float>()
    private val shiftJobs = HashMap<Long, Job>()
    private var ending = false

    val isActive: Boolean get() = draggingId != null

    /// Карточка под точкой касания. Смещения в `visibleItemsInfo` отсчитываются
    /// от начала содержимого, а касание — от края списка: разница в отступ сверху.
    fun itemAt(y: Float): LazyListItemInfo? {
        val info = listState.layoutInfo
        val localY = y + info.viewportStartOffset
        return info.visibleItemsInfo.firstOrNull { localY >= it.offset && localY < it.offset + it.size }
    }

    fun localY(y: Float): Float = y + listState.layoutInfo.viewportStartOffset

    fun begin(position: Offset): Boolean {
        if (draggingId != null || ending) return false
        val item = itemAt(position.y) ?: return false
        val id = item.key as? Long ?: return false
        val index = WorkoutSessionManager.exercises.indexOfFirst { it.id == id }
        if (index < 0) return false
        onBegin()
        haptics.medium()
        draggingId = id
        startIndex = index
        target = index
        translation = 0f
        // Карточки сворачиваются в этом же кадре — сразу просим список поставить
        // схваченную туда, где была её шапка, чтобы она осталась под пальцем.
        listState.requestScrollToItem(index, -item.offset)
        return true
    }

    fun drag(dy: Float) {
        if (draggingId == null || ending) return
        translation += dy
        val last = WorkoutSessionManager.exercises.lastIndex.coerceAtLeast(0)
        val next = (startIndex + (translation / stepPx).roundToInt()).coerceIn(0, last)
        if (next != target) {
            target = next
            haptics.selection()
            retarget()
        }
    }

    private fun desiredShift(index: Int): Float = when {
        startIndex < target && index > startIndex && index <= target -> -stepPx
        target < startIndex && index >= target && index < startIndex -> stepPx
        else -> 0f
    }

    private fun retarget() {
        WorkoutSessionManager.exercises.forEachIndexed { index, exercise ->
            val id = exercise.id
            if (id == draggingId) return@forEachIndexed
            val goal = desiredShift(index)
            val current = shifts[id] ?: 0f
            if (current == goal && shiftJobs[id]?.isActive != true) return@forEachIndexed
            shiftJobs[id]?.cancel()
            shiftJobs[id] = scope.launch {
                animate(current, goal, animationSpec = Motion.reorder()) { value, _ -> shifts[id] = value }
            }
        }
    }

    /// Смещение карточки: схваченная едет за пальцем, соседи уступают место.
    fun offset(id: Long): Float = if (id == draggingId) translation else shifts[id] ?: 0f

    fun end() {
        val id = draggingId ?: return
        if (ending) return
        ending = true
        val from = startIndex
        val to = target
        val startOffset = listState.layoutInfo.visibleItemsInfo.firstOrNull { it.key == id }?.offset ?: 0
        scope.launch {
            try {
                animate(translation, (to - from) * stepPx, animationSpec = Motion.reorder()) { value, _ ->
                    translation = value
                }
                shiftJobs.values.toList().joinAll()
            } finally {
                // Всё одним куском, без приостановок: порядок, смещения и размер
                // карточек меняются в одном кадре.
                shiftJobs.clear()
                val rows = WorkoutSessionManager.exercises
                val valid = rows.getOrNull(from)?.id == id && to in rows.indices
                if (valid && from != to) WorkoutSessionManager.moveExercise(from, to)
                shifts.clear()
                translation = 0f
                startIndex = to
                target = to
                draggingId = null
                // Развернувшиеся карточки выше могут унести упражнение с экрана —
                // ставим его шапку туда, где отпустили, но не ниже трети экрана.
                val landing = startOffset + ((to - from) * stepPx).roundToInt()
                val limit = (listState.layoutInfo.viewportSize.height * 0.35f).roundToInt()
                if (valid) {
                    listState.requestScrollToItem(to, -landing.coerceIn(0, limit.coerceAtLeast(0)))
                    haptics.light()
                }
                ending = false
            }
        }
    }
}

/// Удержание и ведение по списку. Ловим на ранней фазе (Initial), до прокрутки:
/// пока палец держит упражнение, лента не уезжает из-под него. Короткое
/// касание и обычная прокрутка проходят мимо.
private suspend fun PointerInputScope.detectReorder(
    reorder: ExerciseReorder,
    canStart: (Offset) -> Boolean
) {
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
        if (!canStart(down.position)) return@awaitEachGesture
        val slop = viewConfiguration.touchSlop
        val released = withTimeoutOrNull(320L) { holdsStill(down, slop) }
        // Вернулось значение — палец отпустили или повели раньше времени.
        if (released != null) return@awaitEachGesture
        if (!reorder.begin(down.position)) return@awaitEachGesture
        try {
            while (true) {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                if (!change.pressed) {
                    change.consume()
                    break
                }
                val dy = change.position.y - change.previousPosition.y
                change.consume()
                if (dy != 0f) reorder.drag(dy)
            }
        } finally {
            reorder.end()
        }
    }
}

/// Ждёт, пока палец лежит на месте. Возвращает `false`, если его подняли
/// или сдвинули; пока держат — не возвращается вовсе (её прерывает тайм-аут).
private suspend fun AwaitPointerEventScope.holdsStill(down: PointerInputChange, slop: Float): Boolean {
    while (true) {
        val event = awaitPointerEvent(PointerEventPass.Initial)
        val change = event.changes.firstOrNull { it.id == down.id } ?: return false
        if (!change.pressed || change.isConsumed) return false
        if ((change.position - down.position).getDistance() > slop) return false
    }
}

// MARK: - Экран активной тренировки

@Composable
fun ActiveWorkoutSessionScreen(
    profile: () -> ProgramProfile?,
    restTimer: RestTimer,
    onUpdateProfile: (ProgramProfile) -> Unit
) {
    val workout = WorkoutSessionManager.activeWorkout ?: return
    val haptics = rememberHapticEngine()
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    val focusManager = LocalFocusManager.current
    val density = LocalDensity.current

    val currentProfile by rememberUpdatedState(profile)
    val currentUpdate by rememberUpdatedState(onUpdateProfile)
    val startedAt = WorkoutSessionManager.startMillis
    val actions = remember(restTimer, haptics, workout, startedAt) {
        SessionActions({
            currentProfile()?.takeIf {
                WorkoutSessionManager.startMillis == startedAt && WorkoutSessionManager.owns(workout, it)
            }
        }, { currentUpdate(it) }, restTimer, haptics)
    }
    val reorder = remember(listState, haptics) {
        ExerciseReorder(scope, listState, haptics) { focusManager.clearFocus() }
    }
    reorder.stepPx = with(density) { (ROW_HEIGHT + ROW_SPACING).toPx() }
    // Своя тренировка вне программы — в неё можно добавлять упражнения по ходу.
    val isFree = workout.week == ProgramProfile.FREE_WEEK
    var addingExercises by remember { mutableStateOf(false) }
    val headerZonePx = with(density) { 84.dp.toPx() }
    val trailingZonePx = with(density) { 124.dp.toPx() }

    val topInset = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottomInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val keyboardVisible = WindowInsets.ime.getBottom(density) > 0
    var confirmingFinish by remember(workout) { mutableStateOf(false) }
    if (confirmingFinish) {
        FinishWorkoutPrompt(
            cancel = { confirmingFinish = false },
            proceed = {
                confirmingFinish = false
                WorkoutSessionManager.showingSummary = true
            }
        )
    }
    val exercises = WorkoutSessionManager.exercises
    val compact = reorder.isActive
    var focusedField by remember { mutableStateOf<FocusedWorkoutField?>(null) }
    var keyboardPlateTarget by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var plateConfigTick by remember { mutableIntStateOf(0) }

    LaunchedEffect(keyboardVisible) {
        if (!keyboardVisible) focusedField = null
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(ScreenBlack)
    ) {
        Column(Modifier.fillMaxSize().imePadding()) {
            SessionHeader(
                initialRest = currentProfile()?.defaultRestSeconds ?: 180,
                restTimer = restTimer,
                topInset = topInset,
                editingNumbers = keyboardVisible,
                onMinimize = {
                    haptics.light()
                    focusManager.clearFocus()
                    WorkoutSessionManager.minimize()
                },
                onFinish = {
                    haptics.medium()
                    focusManager.clearFocus()
                    if (!keyboardVisible) {
                        if (WorkoutSessionManager.totalCompletedSets == 0) WorkoutSessionManager.showingZeroSetsAlert = true
                        else confirmingFinish = true
                    }
                }
            )


            val workoutContext = LocalContext.current
            val hintPrefs = remember(workoutContext) { workoutContext.getSharedPreferences("strain_hints", Context.MODE_PRIVATE) }
            var hidWorkoutHint by remember(hintPrefs) { mutableStateOf(hintPrefs.getBoolean("hint_active_workout_v1", false)) }
            AnimatedVisibility(visible = !hidWorkoutHint) {
                Row(
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 4.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(Theme.tone(0xFF1A1A1D))
                        .padding(horizontal = 12.dp, vertical = 10.dp)
                ) {
                    Icon(
                        Icons.Filled.Info,
                        contentDescription = null,
                        tint = Theme.accent,
                        modifier = Modifier.padding(top = 1.dp).size(16.dp)
                    )
                    Text(
                        L("↓ сверху сворачивает тренировку без потери прогресса · ⇄ заменяет занятый тренажёр · … — суперсеты и заметки"),
                        color = Theme.ink.copy(alpha = 0.78f),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier.weight(1f)
                    )
                    Box(
                        Modifier
                            .size(26.dp)
                            .clip(CircleShape)
                            .pressable {
                                hidWorkoutHint = true
                                hintPrefs.edit().putBoolean("hint_active_workout_v1", true).apply()
                            },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Filled.Close,
                            contentDescription = L("Скрыть подсказку"),
                            tint = Theme.ink.copy(alpha = 0.5f),
                            modifier = Modifier.size(14.dp)
                        )
                    }
                }
            }

            // Совместная тренировка: что сейчас делает напарник. Над списком,
            // чтобы не сбивать перетаскивание упражнений.
            PartnerStrip(Modifier.padding(horizontal = 16.dp, vertical = 4.dp))

            if (WorkoutSessionManager.isStale()) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 4.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(Theme.ink.copy(alpha = 0.06f))
                        .border(1.dp, Theme.ink.copy(alpha = 0.10f), RoundedCornerShape(16.dp))
                        .padding(horizontal = 12.dp, vertical = 10.dp)
                ) {
                    Icon(
                        Icons.Filled.History,
                        contentDescription = null,
                        tint = Theme.accent,
                        modifier = Modifier.size(18.dp)
                    )
                    Text(
                        L("Прошло больше 2 часов с последнего подхода"),
                        color = Theme.ink,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f)
                    )
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Theme.accent)
                            .clickable {
                                haptics.medium()
                                focusManager.clearFocus()
                                if (WorkoutSessionManager.totalCompletedSets == 0) {
                                    WorkoutSessionManager.showingZeroSetsAlert = true
                                } else {
                                    confirmingFinish = true
                                }
                            }
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                    ) {
                        Text(
                            L("Завершить"),
                            color = Color.White,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                }
            }

            LazyColumn(
                state = listState,
                userScrollEnabled = !compact,
                contentPadding = PaddingValues(
                    start = 16.dp,
                    end = 16.dp,
                    top = 8.dp,
                    bottom = bottomInset + if (restTimer.isRunning && !keyboardVisible) 90.dp else 24.dp
                ),
                verticalArrangement = Arrangement.spacedBy(if (compact) ROW_SPACING else 16.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .pointerInput(reorder) {
                        detectReorder(reorder) { position ->
                            // Только шапка карточки и не кнопки справа.
                            val item = reorder.itemAt(position.y) ?: return@detectReorder false
                            val withinItem = reorder.localY(position.y) - item.offset
                            withinItem < headerZonePx && position.x < size.width - trailingZonePx
                        }
                    }
            ) {
                itemsIndexed(exercises, key = { _, exercise -> exercise.id }) { index, exercise ->
                    val lifted = reorder.draggingId == exercise.id
                    val lift by animateFloatAsState(if (lifted) 1f else 0f, Motion.sheet(), label = "lift")
                    ExerciseSessionCard(
                        exercise = exercise,
                        index = index,
                        count = exercises.size,
                        compact = compact,
                        lifted = lifted,
                        actions = actions,
                        onFocusChange = { field, isFocused ->
                            if (isFocused) focusedField = field
                            else if (focusedField == field) focusedField = null
                        },
                        onAutoCollapsed = {
                            if (focusedField?.exIndex == index) focusManager.clearFocus()
                        },
                        modifier = Modifier
                            .zIndex(if (lifted) 1f else 0f)
                            .graphicsLayer {
                                // Смещение читается здесь, в слое: перетаскивание
                                // не перекомпоновывает карточки, только двигает их.
                                translationY = reorder.offset(exercise.id)
                                val scale = 1f + 0.03f * lift
                                scaleX = scale
                                scaleY = scale
                                shadowElevation = 18.dp.toPx() * lift
                                shape = RoundedCornerShape(24.dp)
                            }
                    )
                }
                if (isFree && !compact) {
                    item(key = "add-exercise") {
                        NutritionButton(
                            "Добавить упражнение",
                            icon = Icons.Filled.Add,
                            primary = exercises.isEmpty()
                        ) { addingExercises = true }
                    }
                }
            }

            AnimatedVisibility(
                visible = keyboardVisible && focusedField != null,
                enter = fadeIn(tween(140)) + slideInVertically { it },
                exit = fadeOut(tween(120)) + slideOutVertically { it }
            ) {
                val target = focusedField
                val targetExercise = target?.let { exercises.getOrNull(it.exIndex) }
                val targetSet = target?.let { targetExercise?.sets?.getOrNull(it.setIndex) }
                if (target != null && targetExercise != null && targetSet != null) {
                    val context = LocalContext.current
                    val customExercises = remember(currentProfile()?.customExercises) {
                        currentProfile()?.customExercises.orEmpty()
                    }
                    val plateHint: String? = remember(targetSet.weight, targetExercise.prescription.name, plateConfigTick, customExercises) {
                        PlateCalculator.compactPerSideHint(
                            weight = targetSet.weight,
                            exerciseName = targetExercise.prescription.name,
                            bar = PlateCalculator.savedBarWeight(context),
                            available = PlateCalculator.savedEnabledPlates(context).toList(),
                            custom = customExercises
                        )
                    }
                    WorkoutKeyboardBar(
                        target = target,
                        step = actions.step(targetExercise.prescription.name),
                        plateHint = plateHint,
                        onAdjustWeight = { delta -> actions.adjustExactWeight(target.exIndex, target.setIndex, delta) },
                        onAdjustReps = { delta -> actions.adjustExactReps(target.exIndex, target.setIndex, delta) },
                        onOpenPlates = {
                            focusManager.clearFocus()
                            keyboardPlateTarget = target.exIndex to target.setIndex
                        },
                        onDone = { focusManager.clearFocus() }
                    )
                }
            }
        }

        // Карточка отдыха в стиле REBRN
        RebrnRestTimerCard(
            timer = restTimer,
            visible = restTimer.isRunning && !keyboardVisible,
            bottomInset = bottomInset,
            modifier = Modifier.align(Alignment.BottomCenter)
        )

        RecordBanner(
            record = WorkoutSessionManager.lastRecord,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = topInset + 60.dp)
        )

        LiveCheerHost(
            hasRecord = WorkoutSessionManager.lastRecord != null,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = topInset + 60.dp)
        )

        AnimatedVisibility(
            visible = WorkoutSessionManager.showingZeroSetsAlert,
            enter = fadeIn(tween(180)) + scaleIn(initialScale = 0.95f),
            exit = fadeOut(tween(160)) + scaleOut(targetScale = 0.95f)
        ) {
            ZeroSetsAlertOverlay(
                onConfirm = {
                    val current = currentProfile() ?: return@ZeroSetsAlertOverlay
                    haptics.medium()
                    WorkoutSessionManager.discardWorkout(current, currentUpdate)
                },
                onDismiss = { WorkoutSessionManager.showingZeroSetsAlert = false }
            )
        }

        if (addingExercises) {
            val current = currentProfile()
            if (current != null) {
                ExerciseLibrarySheet(current, currentUpdate, onDismiss = { addingExercises = false }, pickTitle = "Добавить") { items ->
                    currentProfile()?.let { WorkoutSessionManager.addExercises(items, it, currentUpdate) }
                }
            }
        }

        if (WorkoutSessionManager.showingSummary) {
            val current = currentProfile()
            if (current != null) {
                WorkoutCompletionSummaryScreen(
                    profile = current,
                    workout = workout,
                    onUpdateProfile = onUpdateProfile,
                    onDismiss = { WorkoutSessionManager.showingSummary = false }
                )
            }
        }

        if (WorkoutSessionManager.showingNoteSheet) {
            WorkoutNoteDialog(
                initialNote = WorkoutSessionManager.noteText,
                onSave = { text ->
                    WorkoutSessionManager.updateNote(text)
                    WorkoutSessionManager.showingNoteSheet = false
                },
                onDismiss = { WorkoutSessionManager.showingNoteSheet = false }
            )
        }

        WorkoutSessionManager.customRestTargetExerciseIndex?.let { target ->
            val exercise = WorkoutSessionManager.exercises.getOrNull(target) ?: return@let
            RestDurationDialog(
                initial = exercise.restSeconds,
                onSelect = { seconds ->
                    if (WorkoutSessionManager.exercises.getOrNull(target)?.id == exercise.id) {
                        WorkoutSessionManager.setRestDuration(seconds, dismiss = false)
                    }
                },
                onDismiss = { WorkoutSessionManager.customRestTargetExerciseIndex = null }
            )
        }

        WorkoutSessionManager.artTarget?.let { name ->
            actions.currentProfile()?.let { current ->
                val item = com.texasprogram.app.model.ExerciseLibrary.detail(name, current.customExercises)
                ExerciseDetailSheet(current, item) { WorkoutSessionManager.artTarget = null }
            }
        }

        WorkoutSessionManager.swapTarget?.let { index ->
            val current = actions.currentProfile()
            if (current != null) {
                ExerciseSwapSheet(
                    profile = current,
                    workout = workout,
                    index = index,
                    onSwap = { suggestion, scope -> actions.swap(index, suggestion, scope) },
                    onDismiss = { WorkoutSessionManager.swapTarget = null }
                )
            }
        }

        keyboardPlateTarget?.let { (exIdx, sIdx) ->
            val ex = exercises.getOrNull(exIdx)
            val set = ex?.sets?.getOrNull(sIdx)
            if (ex != null && set != null) {
                PlateCalculatorDialog(
                    initialWeight = maxOf(0.0, set.weight),
                    exerciseName = ex.prescription.name,
                    onApplyWeight = { newWeight -> actions.applyExactWeight(exIdx, sIdx, newWeight) },
                    onDismiss = {
                        plateConfigTick++
                        keyboardPlateTarget = null
                    }
                )
            } else {
                keyboardPlateTarget = null
            }
        }
    }
}

private data class FocusedWorkoutField(
    val exIndex: Int,
    val setIndex: Int,
    val isWeight: Boolean
)

@Composable
private fun WorkoutKeyboardBar(
    target: FocusedWorkoutField,
    step: Double,
    plateHint: String? = null,
    onAdjustWeight: (Double) -> Unit,
    onAdjustReps: (Int) -> Unit,
    onOpenPlates: () -> Unit,
    onDone: () -> Unit
) {
    Column(Modifier.fillMaxWidth().background(Theme.tone(0xFF1A1A1D))) {
        HorizontalDivider(color = Theme.hairline)
        Row(
            Modifier
                .fillMaxWidth()
                .height(48.dp)
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            if (target.isWeight) {
                KeyboardChip("−${formatWeight(step)}", Theme.ink) { onAdjustWeight(-step) }
                KeyboardChip("+${formatWeight(step)}", Theme.accent) { onAdjustWeight(step) }
                Row(
                    Modifier
                        .weight(1f)
                        .height(34.dp)
                        .pressable(onClick = onOpenPlates)
                        .clip(RoundedCornerShape(10.dp))
                        .background(Theme.ink.copy(alpha = 0.08f))
                        .padding(horizontal = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(Icons.Filled.Scale, null, tint = Theme.ink, modifier = Modifier.size(14.dp))
                    if (plateHint != null) {
                        Text(
                            plateHint,
                            color = Theme.ink.copy(alpha = 0.85f),
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    } else {
                        Text(L("Блины"), color = Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    }
                }
            } else {
                KeyboardChip("−1", Theme.ink) { onAdjustReps(-1) }
                KeyboardChip("+1", Theme.accent) { onAdjustReps(1) }
            }
            if (!target.isWeight) Spacer(Modifier.weight(1f))
            Text(
                L("Готово"),
                maxLines = 1,
                color = Theme.accent,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .pressable(onClick = onDone)
                    .padding(horizontal = 8.dp, vertical = 6.dp)
            )
        }
    }
}

@Composable
private fun KeyboardChip(label: String, color: Color, onClick: () -> Unit) {
    Box(
        Modifier
            .height(34.dp)
            .pressable(onClick = onClick)
            .clip(RoundedCornerShape(10.dp))
            .background(Theme.ink.copy(alpha = 0.08f))
            .padding(horizontal = 11.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = color, fontSize = 13.sp, fontWeight = FontWeight.Bold)
    }
}

// MARK: - Шапка

@Composable
private fun SessionHeader(initialRest: Int, restTimer: RestTimer, topInset: Dp, editingNumbers: Boolean, onMinimize: () -> Unit, onFinish: () -> Unit) {
    var timerPicker by remember { mutableStateOf(false) }
    var stopwatchOpen by remember { mutableStateOf(false) }
    val manager = WorkoutSessionManager
    val english = L10n.isEnglish
    val stopwatch = if (english) "Stopwatch" else "Секундомер"
    if (timerPicker) {
        RestDurationDialog(initial = initialRest, manual = true, onSelect = {
            timerPicker = false
            restTimer.start(it.toLong())
        }, onDismiss = { timerPicker = false })
    }
    if (stopwatchOpen) {
        AlertDialog(
            onDismissRequest = { stopwatchOpen = false },
            containerColor = Theme.tone(0xFF171717),
            title = { Text(stopwatch, color = Theme.ink, fontWeight = FontWeight.Bold) },
            text = {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    StopwatchTime(manager.stopwatchStart, manager.stopwatchBank)
                    Row {
                        TextButton(onClick = { manager.stopwatchBank = 0L; manager.stopwatchStart = null; manager.saveStopwatch() }) {
                            Text(if (english) "Reset" else "Сброс", color = Theme.ink)
                        }
                        TextButton(onClick = {
                            val now = android.os.SystemClock.elapsedRealtime()
                            val previous = manager.stopwatchStart
                            if (previous == null) manager.stopwatchStart = now else {
                                manager.stopwatchBank += now - previous
                                manager.stopwatchStart = null
                            }
                            manager.saveStopwatch()
                        }) {
                            Text(if (manager.stopwatchStart == null) (if (english) "Start" else "Старт")
                                else (if (english) "Pause" else "Пауза"), color = Theme.accent)
                        }
                    }
                    SessionProgressStrip()
                }
            },
            confirmButton = {
                TextButton(onClick = { stopwatchOpen = false }) { Text("Готово", color = Theme.accent) }
            }
        )
    }
    var menuExpanded by remember { mutableStateOf(false) }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = topInset + 4.dp, start = 11.dp, end = 14.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        // Как у REBRN: свернуть и крупный секундомер слева, действия справа.
        CircleIconButton(Icons.Filled.KeyboardArrowDown, "Свернуть тренировку", onMinimize)
        Spacer(Modifier.width(5.dp))
        BoxWithConstraints(Modifier.weight(1f)) {
            val available = maxWidth.value / LocalDensity.current.fontScale
            val clockSize = (available / 4.25f).coerceIn(12f, 24f)
            SessionClock(modifier = Modifier.clickable { stopwatchOpen = true }.padding(vertical = 8.dp),
                fontSize = clockSize.sp, rolling = true)
        }

        Box {
            CircleIconButton(Icons.Filled.MoreHoriz, if (english) "Menu" else "Меню") { menuExpanded = true }
            DropdownMenu(
                expanded = menuExpanded,
                onDismissRequest = { menuExpanded = false },
                modifier = Modifier.background(Theme.tone(0xFF1C1C1F))
            ) {
                DropdownMenuItem(
                    text = { Text(if (english) "Timer" else "Таймер", color = Theme.ink) },
                    leadingIcon = { Icon(Icons.Filled.AvTimer, null, tint = Theme.ink) },
                    onClick = { menuExpanded = false; timerPicker = true }
                )
                DropdownMenuItem(
                    text = { Text(stopwatch, color = Theme.ink) },
                    leadingIcon = { Icon(Icons.Filled.Timer, null, tint = Theme.ink) },
                    onClick = { menuExpanded = false; stopwatchOpen = true }
                )
                DropdownMenuItem(
                    text = {
                        Text(if (restTimer.soundEnabled) (if (english) "Mute" else "Выключить звук")
                            else (if (english) "Unmute" else "Включить звук"), color = Theme.ink)
                    },
                    leadingIcon = {
                        Icon(if (restTimer.soundEnabled) Icons.Filled.VolumeOff else Icons.Filled.VolumeUp, null, tint = Theme.ink)
                    },
                    onClick = { menuExpanded = false; restTimer.updateSound(!restTimer.soundEnabled) }
                )
                DropdownMenuItem(
                    text = { Text("Заметка к тренировке", color = Theme.ink) },
                    leadingIcon = { Icon(Icons.Filled.Notes, null, tint = Theme.ink) },
                    onClick = {
                        menuExpanded = false
                        WorkoutSessionManager.showingNoteSheet = true
                    }
                )
                DropdownMenuItem(
                    text = { Text("Отменить тренировку", color = Color(0xFFFF5252)) },
                    leadingIcon = { Icon(Icons.Filled.Delete, null, tint = Color(0xFFFF5252)) },
                    onClick = {
                        menuExpanded = false
                        WorkoutSessionManager.showingZeroSetsAlert = true
                    }
                )
            }
        }

        Spacer(Modifier.width(6.dp))

        Box(
            Modifier
                .height(48.dp)
                .pressable(onClick = onFinish)
                .padding(vertical = 5.dp)
                .background(Theme.ink, RoundedCornerShape(12.dp))
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(if (editingNumbers) "Готово" else "Завершить", color = Theme.canvas, fontSize = (15f / LocalDensity.current.fontScale.coerceAtLeast(1f)).sp, fontWeight = FontWeight.Bold, maxLines = 1)
        }
    }
}

@Composable
private fun CircleIconButton(icon: ImageVector, description: String, onClick: () -> Unit) {
    Box(
        Modifier
            .size(48.dp)
            .pressable(onClick = onClick)
            .padding(5.dp)
            .background(Theme.ink.copy(alpha = 0.08f), CircleShape)
            .clip(CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = description, tint = Theme.ink, modifier = Modifier.size(20.dp))
    }
}

@Composable
private fun StopwatchTime(start: Long?, bank: Long) {
    var elapsed by remember(start, bank) { mutableStateOf(bank + (start?.let { android.os.SystemClock.elapsedRealtime() - it } ?: 0L)) }
    LaunchedEffect(start) {
        if (start != null) while (true) {
            elapsed = bank + android.os.SystemClock.elapsedRealtime() - start
            delay(100)
        }
    }
    Text(formatClock((elapsed / 1000).toInt()) + "." + (elapsed / 100 % 10),
        color = Theme.ink, fontSize = 36.sp, fontWeight = FontWeight.Bold)
}

@Composable
private fun SessionProgressStrip() {
    val done = WorkoutSessionManager.totalCompletedSets
    val total = maxOf(WorkoutSessionManager.totalSetsCount, 1)
    val fraction by animateFloatAsState(
        targetValue = (done.toFloat() / total.toFloat()).coerceIn(0f, 1f),
        animationSpec = Motion.snappy(),
        label = "sessionProgress"
    )
    val tonnage = WorkoutSessionManager.totalTonnage
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 2.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            RollingText(
                text = "$done/$total ${L("подходов")}",
                style = TextStyle(
                    color = Theme.ink.copy(alpha = 0.55f),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    fontFeatureSettings = "tnum"
                )
            )
            Spacer(Modifier.weight(1f))
            RollingText(
                text = if (tonnage > 0) formatTonnage(tonnage) else "0 ${L("кг")}",
                style = TextStyle(
                    color = if (tonnage > 0) Theme.accent else Theme.ink.copy(alpha = 0.45f),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    fontFeatureSettings = "tnum"
                )
            )
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(CircleShape)
                .background(Theme.ink.copy(alpha = 0.08f))
        ) {
            Box(
                Modifier
                    .fillMaxWidth(fraction)
                    .height(4.dp)
                    .clip(CircleShape)
                    .background(Theme.accent)
            )
        }
    }
}

// MARK: - Карточка упражнения

/// Значения на входе, без профиля: при вводе цифры перерисуется только
/// карточка этого упражнения, а в ней — только изменившаяся строка.
@Composable
private fun ExerciseSessionCard(
    exercise: ActiveExerciseState,
    index: Int,
    count: Int,
    compact: Boolean,
    lifted: Boolean,
    actions: SessionActions,
    onFocusChange: (FocusedWorkoutField, Boolean) -> Unit,
    onAutoCollapsed: () -> Unit,
    modifier: Modifier = Modifier
) {
    val haptics = rememberHapticEngine()
    val allDone = exercise.sets.isNotEmpty() && exercise.doneCount == exercise.sets.size
    var autoCollapsed by remember(exercise.id) { mutableStateOf(allDone) }
    val isDoneCollapsed = !compact && allDone && autoCollapsed

    val recordCount = exercise.sets.count { it.isDone && it.isRecord }
    var prevRecords by remember(exercise.id) { mutableIntStateOf(recordCount) }
    var prFlash by remember(exercise.id) { mutableStateOf(false) }

    LaunchedEffect(recordCount) {
        if (recordCount > prevRecords) {
            haptics.success()
            prFlash = true
        }
        prevRecords = recordCount
    }
    LaunchedEffect(prFlash) {
        if (!prFlash) return@LaunchedEffect
        delay(1100)
        prFlash = false
    }

    val currentOnAutoCollapsed by rememberUpdatedState(onAutoCollapsed)
    LaunchedEffect(allDone) {
        if (allDone) {
            delay(420)
            currentOnAutoCollapsed()
            autoCollapsed = true
        } else {
            autoCollapsed = false
        }
    }

    val shape = RoundedCornerShape(24.dp)
    val background by animateColorAsState(if (lifted) CardLifted else CardColor, Motion.fade(200), label = "card")
    val borderAlpha by animateFloatAsState(if (lifted) 0.7f else 0f, Motion.fade(200), label = "border")
    val prBorderAlpha by animateFloatAsState(if (prFlash) 1f else 0f, Motion.fade(260), label = "prBorder")

    val cardModifier = modifier
        .fillMaxWidth()
        .then(if (compact) Modifier.height(ROW_HEIGHT) else Modifier.animateContentSize(Motion.card()))
        .background(background, shape)
        .then(
            if (prBorderAlpha > 0.01f) {
                Modifier.border(
                    2.dp,
                    Brush.linearGradient(
                        listOf(
                            Theme.warning.copy(alpha = prBorderAlpha),
                            Theme.accent.copy(alpha = prBorderAlpha),
                            Theme.warning.copy(alpha = prBorderAlpha)
                        )
                    ),
                    shape
                )
            } else {
                Modifier.border(1.5.dp, Theme.accent.copy(alpha = borderAlpha), shape)
            }
        )

    if (isDoneCollapsed) {
        val doneSets = exercise.sets.filter { it.isDone }
        val best = doneSets.maxWithOrNull(compareBy<ActiveSetState> { it.weight }.thenBy { it.reps })
        val summary = when {
            best != null && best.weight > 0 -> "${exercise.doneCount}/${exercise.sets.size} · ${formatWeight(best.weight)} ${L("кг")} × ${best.reps}"
            best != null && best.reps > 0 -> "${exercise.doneCount}/${exercise.sets.size} · ${best.reps}"
            else -> "${exercise.doneCount}/${exercise.sets.size}"
        }
        Row(
            modifier = cardModifier
                .clip(shape)
                .clickable { autoCollapsed = false }
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = Theme.success, modifier = Modifier.size(22.dp))
            SessionArtwork(exercise.prescription.name, 44.dp, actions)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = exercise.prescription.name,
                    modifier = Modifier.clickable { actions.chooseArt(exercise.prescription.name) },
                    color = Theme.ink.copy(alpha = 0.9f),
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = summary,
                    color = Theme.ink.copy(alpha = 0.55f),
                    style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum")
                )
            }
            Icon(Icons.Filled.KeyboardArrowDown, contentDescription = L("Развернуть"), tint = Theme.ink.copy(alpha = 0.4f), modifier = Modifier.size(18.dp))
        }
    } else {
        Column(
            modifier = cardModifier.padding(if (compact) 12.dp else 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            ExerciseHeader(
                exercise = exercise,
                index = index,
                count = count,
                compact = compact,
                lifted = lifted,
                canCollapse = allDone && !compact,
                onCollapse = { autoCollapsed = true },
                actions = actions
            )
            if (!compact) {
                // Разминка — пока не сделан первый рабочий подход.
                val context = LocalContext.current
                if (WarmUp.enabled(context) && exercise.doneCount == 0) {
                    val warmUp = exercise.warmUpSteps
                    if (warmUp.isNotEmpty()) {
                        WarmUpRow(warmUp, exercise.completedWarmUp) { step ->
                            if (!actions.toggleWarmUp(exercise.id, step)) {
                                android.widget.Toast.makeText(context, L("Не удалось сохранить файл"), android.widget.Toast.LENGTH_LONG).show()
                            }
                        }
                    }
                }
                exercise.advice?.let { offer ->
                    val ctx = LocalContext.current
                    val base = com.texasprogram.app.model.formatWeight(offer.base)
                    val next = com.texasprogram.app.model.formatWeight(offer.proposed)
                    Text("Три тренировки по плану · $base → $next кг", color = Theme.ink, fontWeight = FontWeight.Bold)
                    if (offer.easing) Text("Нагрузка стала ощущаться легче", color = Theme.ink)
                    NutritionButton(if (offer.accepted) "Вернуть $base кг" else "Применить ко всем подходам") {
                        if (!WorkoutSessionManager.toggleAdvice(index, exercise.id, offer))
                            android.widget.Toast.makeText(ctx, "Не удалось изменить вес", android.widget.Toast.LENGTH_SHORT).show()
                    }
                }
                SetsTable(exercise, index, actions, onFocusChange)
            }
        }
    }
}

/// Разминочные подходы перед рабочими: «20×10 · 40×5 · 60×3». Нажатие отмечает
/// подход — только для себя: в записи тренировки, объём и рекорды разминка не идёт.
@Composable
private fun WarmUpRow(steps: List<WarmUp.Step>, done: Set<WarmUp.Step>, onToggle: (WarmUp.Step) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            "Разминка",
            color = Theme.ink.copy(alpha = 0.45f),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold
        )
        Row(
            Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            steps.forEach { step ->
                val isDone = step in done
                Row(
                    Modifier
                        .height(28.dp)
                        .pressable { onToggle(step) }
                        .semantics { selected = isDone }
                        .background(if (isDone) Theme.accent.copy(alpha = 0.16f) else Theme.ink.copy(alpha = 0.05f), CircleShape)
                        .border(1.dp, if (isDone) Theme.accent.copy(alpha = 0.35f) else Theme.ink.copy(alpha = 0.08f), CircleShape)
                        .padding(horizontal = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    if (isDone) {
                        Icon(Icons.Filled.Check, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(11.dp))
                    }
                    Text(
                        "${formatWeight(step.weight)}×${step.reps}",
                        color = if (isDone) Theme.accent else Theme.ink.copy(alpha = 0.62f),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }
    }
}

@Composable
private fun SessionArtwork(name: String, size: Dp, actions: SessionActions) {
    val label = L("Техника") + ", " + name
    ExerciseThumb(
        name = name, size = size,
        modifier = Modifier.semantics { contentDescription = label }.pressable { actions.chooseArt(name) }
    )
}

@Composable
private fun ExerciseHeader(
    exercise: ActiveExerciseState,
    index: Int,
    count: Int,
    compact: Boolean,
    lifted: Boolean,
    canCollapse: Boolean,
    onCollapse: () -> Unit,
    actions: SessionActions
) {
    var menuExpanded by remember { mutableStateOf(false) }
    var stepMenuExpanded by remember { mutableStateOf(false) }
    var grouping by remember { mutableStateOf(false) }
    var editingNote by remember { mutableStateOf(false) }
    var showingPlateCalc by remember { mutableStateOf(false) }
    var showingQuickHistory by remember { mutableStateOf(false) }
    var plateCalcWeight by remember { mutableStateOf(60.0) }
    val name = exercise.prescription.name
    var showingRule by remember(name) { mutableStateOf(false) }
    val owner = actions.currentProfile()
    val lift = if (owner?.programKind == TrainingProgramKind.CUSTOM &&
        WorkoutSessionManager.activeWorkout?.week != ProgramProfile.FREE_WEEK) PersonalRule.liftID(name) else null
    val existing = if (lift != null) owner?.personalRule(lift) else null
    if (showingRule && lift != null && owner != null) {
        PersonalRuleDialog(name, lift, existing, WorkoutSessionManager.canChangeRule(lift, owner),
            onSave = { actions.changeRule(lift, it) }, dismiss = { showingRule = false },
            activeProfile = owner, saveExtended = { rule, count -> actions.changeRule(lift, rule, count) })
    }
    val savedNote = actions.exerciseNote(name)
    if (grouping) SupersetSelectionDialog(exercise.key, actions) { grouping = false }
    if (showingQuickHistory) {
        actions.currentProfile()?.let { activeProfile ->
            QuickExerciseHistoryDialog(
                profile = activeProfile,
                exerciseName = name,
                onDismiss = { showingQuickHistory = false }
            )
        }
    }
    if (showingPlateCalc) {
        PlateCalculatorDialog(
            initialWeight = plateCalcWeight,
            exerciseName = name,
            onApplyWeight = { weight ->
                val targetIdx = exercise.sets.indexOfFirst { !it.isDone }.takeIf { it >= 0 } ?: maxOf(0, exercise.sets.size - 1)
                actions.applyExactWeight(index, targetIdx, weight)
            },
            onDismiss = { showingPlateCalc = false }
        )
    }
    if (editingNote) {
        var noteDraft by remember(name, savedNote) { mutableStateOf(savedNote) }
        AlertDialog(
            onDismissRequest = { editingNote = false },
            containerColor = Theme.tone(0xFF1C1C1F),
            title = { Text(L("Заметка к упражнению"), color = Theme.ink, fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(name, color = Theme.ink.copy(alpha = 0.65f), fontSize = 13.sp)
                    OutlinedTextField(
                        value = noteDraft,
                        onValueChange = { if (it.length <= 240) noteDraft = it },
                        placeholder = { Text(L("Хват, высота скамьи, ощущения...")) },
                        minLines = 2,
                        maxLines = 4,
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedTextColor = Theme.ink,
                            unfocusedTextColor = Theme.ink,
                            focusedBorderColor = Theme.accent,
                            unfocusedBorderColor = Theme.ink.copy(alpha = 0.2f)
                        ),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    actions.setExerciseNote(name, noteDraft)
                    editingNote = false
                }) { Text(L("Сохранить"), color = Theme.accent, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                TextButton(onClick = { editingNote = false }) { Text(L("Отмена"), color = Theme.ink.copy(alpha = 0.7f)) }
            }
        )
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Icon(
            Icons.Filled.DragHandle,
            contentDescription = "Удерживайте, чтобы переставить",
            tint = Theme.ink.copy(alpha = if (lifted) 0.9f else 0.3f),
            modifier = Modifier.size(18.dp)
        )
        SessionArtwork(name, if (compact) 48.dp else 52.dp, actions)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(
                text = name,
                color = Theme.ink,
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { actions.chooseArt(name) },
                maxLines = if (compact) 1 else 2,
                overflow = TextOverflow.Ellipsis
            )
            if (existing != null) {
                val caption = exercise.prescription.personal?.caption ?: (L(PersonalRule.title(existing.source)) + " · " + L(if (existing.completed.size >= existing.stages().size) "Цикл завершён" else "Настроить"))
                Text(caption, color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable { showingRule = true })
            }
            if (!compact && exercise.prescription.supersetID != null) {
                val groups = WorkoutSessionManager.exercises.mapNotNull { it.prescription.supersetID }.distinct()
                Text("Суперсет ${groups.indexOf(exercise.prescription.supersetID) + 1}", color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            }
            if (!compact && savedNote.isNotEmpty()) {
                Row(
                    Modifier
                        .pressable { editingNote = true }
                        .background(Theme.accent.copy(alpha = 0.14f), RoundedCornerShape(10.dp))
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(Icons.Filled.Notes, null, tint = Theme.accent, modifier = Modifier.size(12.dp))
                    RawText(savedNote, color = Theme.ink.copy(alpha = 0.85f), fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
            if (!compact) {
                // Отдых — под названием.
                Row(
                    Modifier
                        .pressable { actions.chooseRest(index) }
                        .background(Theme.ink.copy(alpha = 0.07f), RoundedCornerShape(9.dp))
                        .clip(RoundedCornerShape(9.dp))
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Icon(Icons.Filled.Timer, "Время отдыха", tint = Theme.ink.copy(alpha = 0.85f), modifier = Modifier.size(13.dp))
                    Text(
                        text = String.format(Locale.US, "%02d:%02d", exercise.restSeconds / 60, exercise.restSeconds % 60),
                        color = Theme.ink.copy(alpha = 0.85f),
                        style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")
                    )
                }
            }
            if (compact) {
                Text(
                    text = "${exercise.doneCount} из ${RuPlural.sets(exercise.sets.size)}",
                    color = Theme.ink.copy(alpha = 0.45f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium
                )
            }
        }

        if (!compact) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Box(
                    Modifier
                        .size(32.dp)
                        .clip(CircleShape)
                        .background(Theme.ink.copy(alpha = 0.08f))
                        .pressable { showingQuickHistory = true },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        Icons.Filled.BarChart,
                        L("История и рекорд упражнения"),
                        tint = Theme.ink.copy(alpha = 0.7f),
                        modifier = Modifier.size(16.dp)
                    )
                }
                Box(
                    Modifier
                        .size(32.dp)
                        .clip(CircleShape)
                        .background(Theme.ink.copy(alpha = 0.08f))
                        .pressable { actions.chooseSwap(index) },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        Icons.Filled.SwapHoriz,
                        L("Заменить упражнение"),
                        tint = Theme.ink.copy(alpha = 0.7f),
                        modifier = Modifier.size(16.dp)
                    )
                }
                if (canCollapse) {
                    Box(
                        Modifier
                            .size(30.dp)
                            .pressable(onClick = onCollapse),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Filled.KeyboardArrowUp, L("Свернуть упражнение"), tint = Theme.ink.copy(alpha = 0.5f), modifier = Modifier.size(18.dp))
                    }
                }
                Box {
                    Box(
                        Modifier
                            .size(30.dp)
                            .pressable { menuExpanded = true },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Filled.MoreHoriz, "Действия с упражнением", tint = Theme.ink.copy(alpha = 0.5f), modifier = Modifier.size(18.dp))
                    }
                DropdownMenu(
                    expanded = menuExpanded,
                    onDismissRequest = { menuExpanded = false },
                    modifier = Modifier.background(Theme.tone(0xFF1C1C1F))
                ) {
                    val workout = WorkoutSessionManager.activeWorkout
                    val canEditPlan = workout != null && workout.week != ProgramProfile.FREE_WEEK &&
                        actions.currentProfile()?.isCompleted(workout.week, workout.day.number) == false
                    if (canEditPlan) {
                        if (exercise.prescription.supersetID != null || exercise.prescription.splitNames.size >= 2) {
                            DropdownMenuItem(
                                text = { Text(if (exercise.prescription.supersetID == null && exercise.doneCount > 0)
                                    "Разделить до выполнения подходов" else "Разделить суперсет") },
                                enabled = exercise.prescription.supersetID != null || exercise.doneCount == 0,
                                onClick = { menuExpanded = false; actions.splitSuperset(index) }
                            )
                        } else {
                            MenuItem("Объединить в суперсет", Icons.Filled.Add) {
                                menuExpanded = false
                                grouping = true
                            }
                        }
                    }
                    MenuItem("Добавить подход", Icons.Filled.Add) {
                        menuExpanded = false
                        actions.addSet(index)
                    }
                    MenuItem("Калькулятор блинов", Icons.Filled.Scale) {
                        menuExpanded = false
                        val active = exercise.sets.firstOrNull { !it.isDone } ?: exercise.sets.lastOrNull()
                        plateCalcWeight = active?.weight ?: 60.0
                        showingPlateCalc = true
                    }
                    MenuItem(if (savedNote.isEmpty()) "Заметка к упражнению" else "Изменить заметку", Icons.Filled.Notes) {
                        menuExpanded = false
                        editingNote = true
                    }
                    // Тренажёр занят — похожее упражнение с весом по истории.
                    MenuItem("Заменить упражнение", Icons.Filled.SwapHoriz) {
                        menuExpanded = false
                        actions.chooseSwap(index)
                    }
                    MenuItem("Техника", Icons.Filled.Info) {
                        menuExpanded = false
                        actions.chooseArt(name)
                    }
                    if (lift != null) {
                        MenuItem(L("Программа нагрузки"), Icons.Filled.Scale) {
                            menuExpanded = false
                            showingRule = true
                        }
                    }
                    // Шаг прибавки этого движения: у кого есть блины 1,25 — 2,5 кг,
                    // у кого нет — 5; на блоке бывает и 1 кг.
                    MenuItem("Шаг прибавки: ${formatWeight(actions.step(name))} кг", Icons.Filled.Scale) {
                        menuExpanded = false
                        stepMenuExpanded = true
                    }
                    if (index > 0) {
                        MenuItem("Переместить выше", Icons.Filled.ArrowUpward) {
                            menuExpanded = false
                            actions.move(index, index - 1)
                        }
                    }
                    if (index < count - 1) {
                        MenuItem("Переместить ниже", Icons.Filled.ArrowDownward) {
                            menuExpanded = false
                            actions.move(index, index + 1)
                        }
                    }
                }
                if (stepMenuExpanded) {
                    WeightStepMenu(
                        expanded = true,
                        current = actions.step(name),
                        onDismiss = { stepMenuExpanded = false }
                    ) { step ->
                        stepMenuExpanded = false
                        actions.changeStep(index, step)
                    }
                }
            }
            }
        }
    }
}

@Composable
private fun MenuItem(title: String, icon: ImageVector, color: Color = Theme.ink, onClick: () -> Unit) {
    DropdownMenuItem(
        text = { Text(title, color = color) },
        leadingIcon = { Icon(icon, null, tint = color) },
        onClick = onClick
    )
}

// MARK: - Подходы

@Composable
private fun SetsTable(
    exercise: ActiveExerciseState,
    exIndex: Int,
    actions: SessionActions,
    onFocusChange: (FocusedWorkoutField, Boolean) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            ColumnTitle("#", Modifier.width(38.dp))
            ColumnTitle("БЫЛО", Modifier.width(62.dp))
            // Поля ввода — в килограммах, как и вся арифметика программы.
            ColumnTitle("КГ", Modifier.weight(1f))
            ColumnTitle("ПОВТ", Modifier.weight(1f))
            Spacer(Modifier.width(40.dp))
        }

        // Только что добавленный подход: его номер пару секунд пульсирует, а под
        // кнопкой — подсказка, как убрать лишний (первые три раза).
        val context = LocalContext.current
        var justAdded by remember { mutableStateOf<Long?>(null) }
        var showsHint by remember { mutableStateOf(false) }
        LaunchedEffect(justAdded) {
            if (justAdded == null) return@LaunchedEffect
            delay(3_000)
            justAdded = null
            showsHint = false
        }

        val sets = exercise.sets
        sets.forEachIndexed { position, set ->
            androidx.compose.runtime.key(set.id) {
                SetRow(
                    set = set,
                    position = position,
                    exIndex = exIndex,
                    isCurrent = !set.isDone && (0 until position).all { sets[it].isDone },
                    canDelete = sets.size > 1,
                    highlighted = set.id == justAdded,
                    actions = actions,
                    onFocusChange = onFocusChange
                )
            }
        }

        Row(
            Modifier
                .padding(top = 4.dp)
                .fillMaxWidth()
                .pressable {
                    actions.addSet(exIndex)
                    justAdded = WorkoutSessionManager.exercises.getOrNull(exIndex)?.sets?.lastOrNull()?.id
                    val hints = context.getSharedPreferences(HINTS, Context.MODE_PRIVATE)
                    val shown = hints.getInt(HINT_DELETE_SET, 0)
                    if (shown < 3) {
                        showsHint = true
                        hints.edit().putInt(HINT_DELETE_SET, shown + 1).apply()
                    }
                }
                .background(FieldColor, RoundedCornerShape(14.dp))
                .clip(RoundedCornerShape(14.dp))
                .padding(vertical = 11.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(Icons.Filled.Add, null, tint = Theme.ink.copy(alpha = 0.85f), modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(6.dp))
            Text("Добавить подход", color = Theme.ink.copy(alpha = 0.85f), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }

        AnimatedVisibility(
            visible = showsHint,
            enter = fadeIn(tween(220)) + expandVertically(Motion.snappy()),
            exit = fadeOut(tween(180)) + shrinkVertically(Motion.snappy())
        ) {
            Text(
                "Лишний подход? Смахни его влево или нажми на номер",
                color = Theme.ink.copy(alpha = 0.55f),
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 2.dp)
            )
        }
    }
}

private const val HINTS = "strain_hints"
private const val HINT_DELETE_SET = "delete_set"

@Composable
private fun ColumnTitle(text: String, modifier: Modifier) {
    Text(
        text = text,
        color = Theme.ink.copy(alpha = 0.4f),
        fontSize = 11.sp,
        fontWeight = FontWeight.Bold,
        textAlign = TextAlign.Center,
        modifier = modifier
    )
}

@Composable
private fun SetRow(
    set: ActiveSetState,
    position: Int,
    exIndex: Int,
    isCurrent: Boolean,
    canDelete: Boolean,
    highlighted: Boolean,
    actions: SessionActions,
    onFocusChange: (FocusedWorkoutField, Boolean) -> Unit
) {
    val wave = remember(set.id) { Animatable(0f) }
    var showWave by remember(set.id) { mutableStateOf(false) }
    val prBurst = remember(set.id) { Animatable(0f) }
    var showPRBurst by remember(set.id) { mutableStateOf(false) }
    var wasDone by remember(set.id) { mutableStateOf(set.isDone) }

    LaunchedEffect(set.isDone) {
        if (!wasDone && set.isDone) {
            if (set.isRecord) {
                showPRBurst = true
                prBurst.snapTo(0f)
            }
            showWave = true
            wave.snapTo(0f)
            wave.animateTo(1f, tween(550))
            showWave = false
            if (showPRBurst) {
                prBurst.animateTo(1f, tween(450))
                showPRBurst = false
            }
        }
        wasDone = set.isDone
    }

    val rowShape = RoundedCornerShape(14.dp)
    val marker by animateFloatAsState(if (isCurrent) 1f else 0f, Motion.snappy(), label = "currentSet")
    val markerColor = Theme.accent
    val rowAlpha by animateFloatAsState(if (!set.isDone && !isCurrent) 0.56f else 1f, Motion.snappy(), label = "rowAlpha")
    val rowBg = when {
        set.isDone -> Theme.success.copy(alpha = 0.06f)
        isCurrent -> Theme.accent.copy(alpha = 0.08f)
        else -> Color.Transparent
    }
    SwipeToDelete(
        enabled = canDelete,
        onDelete = {
            // По идентификатору: пока строка уезжала, номера могли сдвинуться.
            val at = WorkoutSessionManager.exercises.getOrNull(exIndex)?.sets?.indexOfFirst { it.id == set.id } ?: -1
            if (at >= 0) actions.delete(exIndex, at)
        }
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .clip(rowShape)
                .background(rowBg)
                .drawBehind {
                    if (marker > 0f) {
                        val half = 13.dp.toPx() * marker
                        drawLine(markerColor, Offset(2.dp.toPx(), center.y - half),
                            Offset(2.dp.toPx(), center.y + half), strokeWidth = 3.dp.toPx(),
                            cap = androidx.compose.ui.graphics.StrokeCap.Round, alpha = marker.coerceIn(0f, 1f))
                    }
                    if (showWave) {
                        val bandWidth = maxOf(80.dp.toPx(), size.width * 0.45f)
                        val startX = -bandWidth + wave.value * (size.width + bandWidth * 2f)
                        drawRect(
                            brush = Brush.horizontalGradient(
                                colors = listOf(Color.Transparent, Theme.accent.copy(alpha = 0.28f), Color.Transparent),
                                startX = startX,
                                endX = startX + bandWidth
                            ),
                            topLeft = Offset(startX, 0f),
                            size = Size(bandWidth, size.height)
                        )
                    }
                    if (showPRBurst) {
                        val p = prBurst.value
                        val radius = CornerRadius(14.dp.toPx())
                        drawRoundRect(
                            color = Theme.accent.copy(alpha = ((1f - p) * 0.9f).coerceIn(0f, 1f)),
                            cornerRadius = radius,
                            style = Stroke(width = 1.5.dp.toPx())
                        )
                        val cx = size.width - 24.dp.toPx()
                        val cy = size.height / 2f
                        val dist = 8.dp.toPx() + p * 26.dp.toPx()
                        val sparkRadius = maxOf(1.5f, 3.5.dp.toPx() * (1f - p))
                        for (i in 0 until 8) {
                            val angle = i * (Math.PI / 4.0) + p * 0.35
                            val px = cx + (cos(angle) * dist).toFloat()
                            val py = cy + (sin(angle) * dist).toFloat()
                            val color = if (i % 2 == 0) Theme.accent else Color(0xFFFFD159)
                            drawCircle(color.copy(alpha = (1f - p).coerceIn(0f, 1f)), radius = sparkRadius, center = Offset(px, py))
                        }
                    }
                }
                .padding(horizontal = 4.dp, vertical = 3.dp)
                .graphicsLayer { alpha = rowAlpha }
        ) {
            SetRowContent(set, position, exIndex, isCurrent, canDelete, highlighted, actions, onFocusChange)
        }
    }
}

@Composable
private fun SetRowContent(
    set: ActiveSetState,
    position: Int,
    exIndex: Int,
    isCurrent: Boolean,
    canDelete: Boolean,
    highlighted: Boolean,
    actions: SessionActions,
    onFocusChange: (FocusedWorkoutField, Boolean) -> Unit
) {
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val compact = maxWidth < 300.dp || density.fontScale > 1.3f
        if (compact) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    SetNumber(set, position, exIndex, isCurrent, canDelete, highlighted, actions)
                    PreviousSetButton(set, exIndex, position, actions)
                    Spacer(Modifier.weight(1f))
                    CheckButton(done = set.isDone, isCurrent = isCurrent) { actions.toggle(exIndex, position) }
                }
                SetInputPair(set, exIndex, position, isCurrent, actions, showLabels = true, onFocusChange = onFocusChange)
            }
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SetNumber(set, position, exIndex, isCurrent, canDelete, highlighted, actions)
                PreviousSetButton(set, exIndex, position, actions)
                SetInputPair(set, exIndex, position, isCurrent, actions, Modifier.weight(1f), onFocusChange = onFocusChange)
                CheckButton(done = set.isDone, isCurrent = isCurrent) { actions.toggle(exIndex, position) }
            }
        }
    }
}

@Composable
private fun PreviousSetButton(set: ActiveSetState, exIndex: Int, position: Int, actions: SessionActions) {
    var expanded by remember(set.id) { mutableStateOf(false) }
    Box(Modifier.width(62.dp).heightIn(min = 48.dp)
        .pressable(enabled = set.previous != null) { expanded = true }
        .clip(RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
        Text(set.previousText, color = Theme.ink.copy(alpha = if (set.previous == null) 0.25f else 0.45f),
            fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Clip)
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            modifier = Modifier.background(Theme.tone(0xFF1C1C1F))
        ) {
            MenuItem("Как в прошлый раз", Icons.Filled.History) {
                expanded = false
                actions.previous(exIndex, position)
            }
        }
    }
}

@Composable
private fun SetInputPair(
    set: ActiveSetState,
    exIndex: Int,
    position: Int,
    isCurrent: Boolean,
    actions: SessionActions,
    modifier: Modifier = Modifier,
    showLabels: Boolean = false,
    onFocusChange: (FocusedWorkoutField, Boolean) -> Unit
) {
    val repsFocus = remember(set.id) { FocusRequester() }
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f)) {
            if (showLabels) Text("Вес, кг", color = Theme.textSecondary, fontSize = 13.sp)
            SetNumberField(
                value = set.weight,
                decimal = true,
                isDone = set.isDone,
                isCurrent = isCurrent,
                label = "Вес, подход ${position + 1}",
                nextFocus = repsFocus,
                modifier = Modifier.fillMaxWidth(),
                onFocusChange = { onFocusChange(FocusedWorkoutField(exIndex, position, isWeight = true), it) }
            ) { actions.weight(exIndex, position, it) }
        }
        Column(Modifier.weight(1f)) {
            if (showLabels) Text("Повторы", color = Theme.textSecondary, fontSize = 13.sp)
            SetNumberField(
                value = set.reps.toDouble(),
                decimal = false,
                isDone = set.isDone,
                isCurrent = isCurrent,
                label = "Повторы, подход ${position + 1}",
                focus = repsFocus,
                modifier = Modifier.fillMaxWidth(),
                onFocusChange = { onFocusChange(FocusedWorkoutField(exIndex, position, isWeight = false), it) }
            ) { actions.reps(exIndex, position, it.toInt()) }
        }
    }
}

/// Номер подхода: оранжевая подсветка у текущего, кубок у рекорда. Нажатие — меню подхода.
@Composable
private fun SetNumber(
    set: ActiveSetState,
    position: Int,
    exIndex: Int,
    isCurrent: Boolean,
    canDelete: Boolean,
    highlighted: Boolean,
    actions: SessionActions
) {
    var menuExpanded by remember { mutableStateOf(false) }
    val fill by animateColorAsState(
        when {
            set.isRecord -> Theme.accent
            highlighted -> Theme.accent.copy(alpha = 0.35f)
            isCurrent -> Theme.accent.copy(alpha = 0.18f)
            else -> Theme.tone(0xFF262626)
        },
        Motion.fade(220),
        label = "setNumber"
    )
    val recordScale by animateFloatAsState(if (set.isRecord) 1f else 0f, Motion.bouncy(), label = "record")
    val hasMenu = set.previous != null || canDelete

    Box(Modifier.width(38.dp).height(44.dp), contentAlignment = Alignment.Center) {
        if (highlighted) NewSetRing()
        Box(
            Modifier
                .size(34.dp)
                .pressable(enabled = hasMenu) { menuExpanded = true }
                .background(fill, CircleShape)
                .border(1.2.dp, if (isCurrent && !set.isRecord) Theme.accent.copy(alpha = 0.55f) else Color.Transparent, CircleShape)
                .clip(CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "${position + 1}",
                color = if (set.isRecord) Theme.canvas else if (isCurrent) Theme.accent else Theme.ink,
                style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")
            )
        }
        if (recordScale > 0.01f) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .offset(x = 2.dp, y = 2.dp)
                    .graphicsLayer {
                        scaleX = recordScale
                        scaleY = recordScale
                        alpha = recordScale.coerceIn(0f, 1f)
                    }
                    .size(16.dp)
                    .background(Theme.canvas, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.EmojiEvents, null, tint = Theme.ink, modifier = Modifier.size(10.dp))
            }
        }

        DropdownMenu(
            expanded = menuExpanded,
            onDismissRequest = { menuExpanded = false },
            modifier = Modifier.background(Theme.tone(0xFF1C1C1F))
        ) {
            if (set.previous != null) {
                MenuItem("Как в прошлый раз", Icons.Filled.History) {
                    menuExpanded = false
                    actions.previous(exIndex, position)
                }
            }
            if (canDelete) {
                MenuItem("Удалить подход", Icons.Filled.Delete, Color(0xFFFF5252)) {
                    menuExpanded = false
                    actions.delete(exIndex, position)
                }
            }
        }
    }
}

/// Кольцо, что расходится от номера только что добавленного подхода: «вот он, новый».
@Composable
private fun NewSetRing() {
    val pulse = rememberInfiniteTransition(label = "newSet")
    val progress by pulse.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(900, easing = LinearOutSlowInEasing)),
        label = "newSetRing"
    )
    Box(
        Modifier
            .size(34.dp)
            .graphicsLayer {
                val scale = 1f + 0.4f * progress
                scaleX = scale
                scaleY = scale
                alpha = 1f - progress
            }
            .border(2.dp, Theme.accent, CircleShape)
    )
}

/// Смахни подход влево — справа проступает красное «Удалить». Дотянул до
/// порога — короткий щелчок, отпустил — подход уезжает и удаляется. Не
/// дотянул — строка с пружиной возвращается. Прокрутку списка жест не трогает:
/// он берёт только движение по горизонтали.
@Composable
private fun SwipeToDelete(
    enabled: Boolean,
    onDelete: () -> Unit,
    content: @Composable () -> Unit
) {
    val haptics = rememberHapticEngine()
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val touchSlop = LocalViewConfiguration.current.touchSlop
    val offset = remember { Animatable(0f) }
    var animJob by remember { mutableStateOf<Job?>(null) }
    var width by remember { mutableIntStateOf(0) }
    var armed by remember { mutableStateOf(false) }
    val currentOnDelete by rememberUpdatedState(onDelete)
    val iconScale by animateFloatAsState(if (armed) 1.12f else 0.9f, Motion.bouncy(), label = "deleteIcon")
    val red = Theme.record
    val minThreshold = with(density) { 90.dp.toPx() }
    val radius = with(density) { 12.dp.toPx() }
    val labelStart = with(density) { 28.dp.toPx() }
    val labelFade = with(density) { 40.dp.toPx() }

    Box(Modifier.fillMaxWidth().onSizeChanged { width = it.width }) {
        // Красная полоса — ровно на открытую часть, от правого края.
        Box(
            Modifier
                .matchParentSize()
                .drawBehind {
                    val revealed = -offset.value
                    if (revealed <= 0f) return@drawBehind
                    drawRoundRect(
                        red.copy(alpha = if (armed) 1f else 0.78f),
                        topLeft = Offset(size.width - revealed, 0f),
                        size = Size(revealed, size.height),
                        cornerRadius = CornerRadius(radius)
                    )
                },
            contentAlignment = Alignment.CenterEnd
        ) {
            Row(
                Modifier
                    .padding(end = 16.dp)
                    .graphicsLayer {
                        alpha = ((-offset.value - labelStart) / labelFade).coerceIn(0f, 1f)
                        scaleX = iconScale
                        scaleY = iconScale
                    },
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Filled.Delete, null, tint = Theme.ink, modifier = Modifier.size(17.dp))
                Spacer(Modifier.width(6.dp))
                Text("Удалить", color = Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
        }
        Box(
            Modifier
                .graphicsLayer { translationX = offset.value }
                .then(
                    if (enabled) Modifier.pointerInput(touchSlop) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            animJob?.cancel()
                            var currentOffset = offset.value
                            var totalX = 0f
                            var totalY = 0f
                            var locked = currentOffset < 0f
                            var aborted = false
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) break
                                if (change.isConsumed) {
                                    aborted = true
                                    break
                                }
                                val delta = change.position - change.previousPosition
                                if (!locked) {
                                    totalX += delta.x
                                    totalY += delta.y
                                    if (abs(totalX) > touchSlop || abs(totalY) > touchSlop) {
                                        if (totalX < 0f && abs(totalX) > abs(totalY) * 1.2f) {
                                            locked = true
                                        } else {
                                            break
                                        }
                                    }
                                }
                                if (locked) {
                                    change.consume()
                                    val next = (currentOffset + delta.x).coerceIn(-width.toFloat(), 0f)
                                    currentOffset = next
                                    scope.launch { offset.snapTo(next) }
                                    val nowArmed = -next > maxOf(width * 0.38f, minThreshold)
                                    if (nowArmed != armed) {
                                        armed = nowArmed
                                        if (nowArmed) haptics.medium() else haptics.light()
                                    }
                                }
                            }
                            if (!aborted && armed) {
                                animJob = scope.launch {
                                    offset.animateTo(-width.toFloat(), tween(170))
                                    currentOnDelete()
                                    // Удалённая строка уйдёт вместе с этой корутиной; если
                                    // подход почему-то остался — вернём строку на место.
                                    delay(400)
                                    armed = false
                                    offset.animateTo(0f, Motion.bouncy())
                                }
                            } else {
                                armed = false
                                if (currentOffset != 0f || offset.value != 0f) {
                                    animJob = scope.launch { offset.animateTo(0f, Motion.bouncy()) }
                                }
                            }
                        }
                    } else Modifier
                )
        ) { content() }
    }
}

@Composable
private fun CheckButton(done: Boolean, isCurrent: Boolean = false, onClick: () -> Unit) {
    val progress by animateFloatAsState(if (done) 1f else 0f, Motion.bouncy(), label = "check")
    Box(
        Modifier
            .width(40.dp)
            .height(44.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClickLabel = if (done) "Снять отметку" else "Отметить подход",
                onClick = onClick
            )
            .semantics { contentDescription = if (done) "Подход сделан" else "Отметить подход" },
        contentAlignment = Alignment.Center
    ) {
        Box(
            Modifier
                .size(30.dp)
                .graphicsLayer { alpha = 1f - progress.coerceIn(0f, 1f) }
                .border(2.dp, if (isCurrent) Theme.accent.copy(alpha = 0.85f) else Theme.ink.copy(alpha = 0.32f), CircleShape)
        )
        Box(
            Modifier
                .size(30.dp)
                .graphicsLayer {
                    val s = 0.4f + 0.6f * progress
                    scaleX = s
                    scaleY = s
                    alpha = progress.coerceIn(0f, 1f)
                }
                .background(Theme.accent, CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Filled.Check, contentDescription = if (done) "Выполнен" else "Отметить", tint = Color.White, modifier = Modifier.size(17.dp))
        }
    }
}

// MARK: - Поле веса / повторов

/// Ячейка подхода с вводом с клавиатуры.
///
/// Текст живёт в своём состоянии, а не вычисляется из модели: иначе стёртое
/// поле сразу заполнялось бы старым числом и вписать новое было нельзя.
/// В модель уходит каждое число, которое удалось разобрать.
@Composable
private fun SetNumberField(
    value: Double,
    decimal: Boolean,
    isDone: Boolean,
    isCurrent: Boolean = false,
    label: String,
    nextFocus: FocusRequester? = null,
    focus: FocusRequester? = null,
    modifier: Modifier = Modifier,
    onFocusChange: (Boolean) -> Unit = {},
    onCommit: (Double) -> Unit
) {
    val focusManager = LocalFocusManager.current
    var text by remember { mutableStateOf(TextFieldValue(formatNumber(value, decimal))) }
    var lastEmitted by remember { mutableStateOf<Double?>(value) }
    var focused by remember { mutableStateOf(false) }
    val currentValue by rememberUpdatedState(value)

    LaunchedEffect(value) {
        val formatted = formatNumber(value, decimal)
        val externalChange = lastEmitted == null || kotlin.math.abs(value - lastEmitted!!) > 1e-6
        if (!focused || externalChange) {
            if (formatted != text.text) text = TextFieldValue(formatted, TextRange(formatted.length))
        }
        lastEmitted = value
    }

    val shape = RoundedCornerShape(12.dp)
    BasicTextField(
        value = text,
        onValueChange = { next ->
            val raw = next.text
            val allowed = raw.all { it in '0'..'9' || (decimal && (it == '.' || it == ',')) }
            val separators = raw.count { it == '.' || it == ',' }
            if (!allowed || separators > 1 || raw.length > 6) return@BasicTextField
            val number = raw.replace(',', '.').toDoubleOrNull()
            if (number != null && (!number.isFinite() || number > (if (decimal) 1000.0 else 999.0))) return@BasicTextField
            text = next
            parseNumber(raw, decimal)?.let {
                lastEmitted = it
                if (it != currentValue) onCommit(it)
            }
        },
        singleLine = true,
        textStyle = TextStyle(fontFamily = Theme.fontFamily,
            // План — приглушённым, текущий и факт — белым.
            color = if (isDone || isCurrent || focused) Theme.ink else Theme.ink.copy(alpha = 0.55f),
            fontSize = 17.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
            fontFeatureSettings = "tnum"
        ),
        keyboardOptions = KeyboardOptions(
            keyboardType = if (decimal) KeyboardType.Decimal else KeyboardType.Number,
            imeAction = if (nextFocus != null) ImeAction.Next else ImeAction.Done
        ),
        keyboardActions = KeyboardActions(onNext = { nextFocus?.requestFocus() }, onDone = { focusManager.clearFocus() }),
        cursorBrush = SolidColor(Theme.accent),
        modifier = modifier
            .heightIn(min = 48.dp)
            .then(if (focus != null) Modifier.focusRequester(focus) else Modifier)
            .semantics { contentDescription = label }
            .background(
                when {
                    focused -> FieldFocused
                    isCurrent -> Theme.tone(0xFF28282B)
                    else -> FieldColor
                },
                shape
            )
            .border(1.5.dp, if (focused) Theme.accent else Color.Transparent, shape)
            .onFocusChanged { state ->
                if (!focused && state.isFocused) text = text.copy(selection = TextRange(0, text.text.length))
                if (focused && !state.isFocused) {
                    // Ушли из поля пустым — показываем то, что в модели.
                    val formatted = formatNumber(currentValue, decimal)
                    text = TextFieldValue(formatted, TextRange(formatted.length))
                }
                focused = state.isFocused
                onFocusChange(state.isFocused)
            },
        decorationBox = { inner ->
            Box(Modifier.fillMaxWidth().padding(vertical = 10.dp), contentAlignment = Alignment.Center) { inner() }
        }
    )
}

private fun formatNumber(value: Double, decimal: Boolean): String =
    if (decimal) formatWeight(value) else value.toInt().toString()

private fun parseNumber(text: String, decimal: Boolean): Double? {
    val cleaned = text.replace(',', '.').trim()
    if (cleaned.isEmpty() || cleaned == ".") return null
    val number = cleaned.toDoubleOrNull() ?: return null
    if (!number.isFinite() || number < 0) return null
    return if (decimal) minOf(number, 1000.0) else minOf(kotlin.math.floor(number), 999.0)
}

// MARK: - Плашка рекорда

@Composable
private fun RecordBanner(record: RecordNotice?, modifier: Modifier = Modifier) {
    // Последний показанный рекорд держим, пока плашка уезжает.
    val shown = remember { arrayOfNulls<RecordNotice>(1) }
    if (record != null) shown[0] = record

    if (record != null) {
        LaunchedEffect(record.id) {
            delay(2600)
            if (WorkoutSessionManager.lastRecord?.id == record.id) WorkoutSessionManager.lastRecord = null
        }
    }

    AnimatedVisibility(
        visible = record != null,
        enter = slideInVertically(Motion.sheet()) { -it } + fadeIn() + scaleIn(initialScale = 0.9f),
        exit = slideOutVertically(Motion.sheet()) { -it } + fadeOut() + scaleOut(targetScale = 0.9f),
        modifier = modifier
    ) {
        val notice = shown[0] ?: return@AnimatedVisibility
        val shape = RoundedCornerShape(50)
        Row(
            Modifier
                .padding(horizontal = 24.dp)
                .fillMaxWidth()
                .pressable { WorkoutSessionManager.lastRecord = null }
                .graphicsLayer {
                    shadowElevation = 16.dp.toPx()
                    this.shape = shape
                    clip = true
                    spotShadowColor = Theme.accent
                    ambientShadowColor = Theme.accent
                }
                .background(Theme.tone(0xFF1F1F1F))
                .border(1.dp, Theme.accent.copy(alpha = 0.6f), shape)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(Modifier.size(30.dp).background(Theme.accent, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.EmojiEvents, null, tint = Theme.canvas, modifier = Modifier.size(17.dp))
            }
            Column {
                Text("Новый рекорд", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.Black)
                val detail = buildString {
                    append(notice.exercise)
                    append(" · ")
                    append(formatWeight(notice.weight))
                    if (notice.reps > 0) {
                        append(" × ")
                        append(notice.reps)
                    } else {
                        append(" ")
                        append(L("кг"))
                    }
                    if (notice.estimate > 0) {
                        append(" · ~")
                        append(formatWeight(notice.estimate))
                        append(" 1RM")
                    }
                }
                Text(
                    detail,
                    color = Theme.ink.copy(alpha = 0.65f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun LiveCheerHost(hasRecord: Boolean, modifier: Modifier = Modifier) {
    val haptics = rememberHapticEngine()
    val queue = remember { mutableStateListOf<com.texasprogram.app.model.SocialLiveCheer>() }
    var current by remember { mutableStateOf<com.texasprogram.app.model.SocialLiveCheer?>(null) }
    val token = com.texasprogram.app.service.SocialService.token

    LaunchedEffect(token) {
        if (token == null) return@LaunchedEffect
        while (true) {
            val incoming = com.texasprogram.app.service.SocialService.pollCheers()
            if (incoming.isNotEmpty()) {
                val known = (queue.map { it.id } + listOfNotNull(current?.id)).toSet()
                incoming.filter { it.id !in known }.forEach { queue.add(it) }
            }
            delay(12_000)
        }
    }

    LaunchedEffect(hasRecord, current, queue.size) {
        if (!hasRecord && current == null && queue.isNotEmpty()) {
            current = queue.removeAt(0)
            haptics.light()
        }
    }

    val shown = remember { arrayOfNulls<com.texasprogram.app.model.SocialLiveCheer>(1) }
    if (current != null && !hasRecord) shown[0] = current

    val active = current
    if (active != null && !hasRecord) {
        LaunchedEffect(active.id) {
            delay(3200)
            if (current?.id == active.id) current = null
        }
    }

    AnimatedVisibility(
        visible = active != null && !hasRecord,
        enter = slideInVertically(Motion.sheet()) { -it } + fadeIn() + scaleIn(initialScale = 0.9f),
        exit = slideOutVertically(Motion.sheet()) { -it } + fadeOut() + scaleOut(targetScale = 0.9f),
        modifier = modifier
    ) {
        val cheer = shown[0] ?: return@AnimatedVisibility
        val preset = cheer.presetValue
        val shape = RoundedCornerShape(50)
        Row(
            Modifier
                .padding(horizontal = 24.dp)
                .fillMaxWidth()
                .pressable { current = null }
                .graphicsLayer {
                    shadowElevation = 14.dp.toPx()
                    this.shape = shape
                    clip = true
                    spotShadowColor = Theme.success
                    ambientShadowColor = Theme.success
                }
                .background(Theme.tone(0xFF1F1F1F))
                .border(1.dp, Theme.success.copy(alpha = 0.55f), shape)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(
                Modifier.size(30.dp).background(Theme.success.copy(alpha = 0.2f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Text(preset.emoji, fontSize = 15.sp)
            }
            Column {
                Text("@${cheer.sender.username}", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.Black)
                Text(L(preset.title), color = Theme.ink.copy(alpha = 0.7f), fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

// MARK: - Окно «Ни одного подхода не отмечено» / отмена тренировки

@Composable
private fun ZeroSetsAlertOverlay(onConfirm: () -> Unit, onDismiss: () -> Unit) {
    var slideProgress by remember { mutableFloatStateOf(0f) }
    val red = Theme.record
    val borderColor = if (slideProgress > 0.05f) red.copy(alpha = 0.15f + 0.45f * slideProgress) else Theme.ink.copy(alpha = 0.1f)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.76f))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { onDismiss() },
        contentAlignment = Alignment.Center
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 28.dp)
                .popIn()
                .background(Theme.tone(0xFF1F1F1F), RoundedCornerShape(26.dp))
                .border(1.dp, borderColor, RoundedCornerShape(26.dp))
                // Нажатие по самой карточке не закрывает окно.
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // Живая иконка корзины: реагирует масштабом, наклоном и пульсом на движение ползунка
            Box(
                modifier = Modifier.size(74.dp),
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(74.dp)
                        .graphicsLayer {
                            val s = 0.92f + 0.22f * slideProgress
                            scaleX = s
                            scaleY = s
                        }
                        .background(red.copy(alpha = 0.10f + 0.22f * slideProgress), CircleShape)
                )
                Icon(
                    Icons.Filled.Delete,
                    contentDescription = null,
                    tint = red,
                    modifier = Modifier
                        .size(38.dp)
                        .graphicsLayer {
                            val s = 1f + 0.22f * slideProgress
                            scaleX = s
                            scaleY = s
                            rotationZ = -12f * slideProgress
                        }
                )
            }
            Text(
                text = if (WorkoutSessionManager.totalCompletedSets == 0) "Ни одного подхода не отмечено" else "Отменить тренировку?",
                color = Theme.ink,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center
            )
            Text(
                text = "Тренировка удалится вместе с введёнными значениями и счётчиком времени.",
                color = Theme.ink.copy(alpha = 0.65f),
                fontSize = 14.sp,
                textAlign = TextAlign.Center,
                lineHeight = 20.sp
            )
            SlideToConfirm(
                title = "УДАЛИТЬ",
                onProgress = { slideProgress = it },
                onConfirmed = onConfirm
            )
            Text(
                text = "Вернуться к тренировке",
                color = Theme.ink.copy(alpha = 0.85f),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .pressable { onDismiss() }
                    .padding(horizontal = 12.dp, vertical = 8.dp)
            )
        }
    }
}

@Composable
private fun FinishWorkoutPrompt(cancel: () -> Unit, proceed: () -> Unit) {
    var progress by remember { mutableFloatStateOf(0f) }
    androidx.compose.ui.window.Dialog(onDismissRequest = cancel) {
        Column(
            modifier = Modifier.fillMaxWidth().popIn()
                .background(Theme.tone(0xFF151515), RoundedCornerShape(26.dp)).padding(22.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = Theme.accent,
                modifier = Modifier.size(30.dp).graphicsLayer {
                    scaleX = 1f + progress * 0.22f
                    scaleY = scaleX
                })
            Text(if (L10n.isEnglish) "Finish workout?" else "Завершить тренировку?",
                color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Box(Modifier.semantics { onClick { proceed(); true } }) {
                SlideToConfirm(
                    title = L("Завершить").uppercase(), finishing = true,
                    onProgress = { progress = it }, onConfirmed = proceed
                )
            }
            TextButton(onClick = cancel) { Text(L("Отмена"), color = Theme.ink) }
        }
    }
}

@Composable
private fun SlideToConfirm(
    title: String,
    finishing: Boolean = false,
    onProgress: (Float) -> Unit = {},
    onConfirmed: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val haptics = rememberHapticEngine()
    val density = LocalDensity.current
    val drag = remember { Animatable(0f) }
    var dragging by remember { mutableStateOf(false) }
    var armed by remember { mutableStateOf(false) }
    // Срабатывает один раз: раньше вызов повторялся на каждый кадр у края.
    var confirmed by remember { mutableStateOf(false) }
    val red = if (finishing) Theme.accent else Theme.record

    val infinite = rememberInfiniteTransition(label = "slideIdle")
    val shimmer by infinite.animateFloat(
        initialValue = -0.35f,
        targetValue = 1.35f,
        animationSpec = infiniteRepeatable(tween(1850, easing = LinearOutSlowInEasing), RepeatMode.Restart),
        label = "shimmer"
    )
    val chevronNudge by infinite.animateFloat(
        initialValue = 0f,
        targetValue = 3.5f,
        animationSpec = infiniteRepeatable(tween(900), RepeatMode.Reverse),
        label = "chevronNudge"
    )

    val thumbBg by animateColorAsState(if (armed || confirmed) red else Theme.ink, Motion.bouncy(), label = "thumbBg")
    val thumbScale by animateFloatAsState(if (dragging) (if (armed) 1.05f else 1.02f) else 1f, Motion.snappy(), label = "thumbScale")
    val trackShape = RoundedCornerShape(22.dp)
    val thumbShape = RoundedCornerShape(18.dp)

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .height(58.dp)
            .clip(trackShape)
            .background(Theme.tone(0xFF28282B), trackShape)
    ) {
        val insetPx = with(density) { 4.dp.toPx() }
        val thumbWidthDp = 82.dp
        val thumbWidthPx = with(density) { thumbWidthDp.toPx() }
        val maxDrag = (constraints.maxWidth - thumbWidthPx - insetPx * 2f).coerceAtLeast(1f)
        val progress = (drag.value / maxDrag).coerceIn(0f, 1f)
        val borderColor = if (progress > 0.02f) red.copy(alpha = 0.18f + 0.62f * progress) else Theme.ink.copy(alpha = 0.08f)

        LaunchedEffect(progress) { onProgress(progress) }

        // Растущая красная полоса подтверждения вслед за ползунком
        if (progress > 0.005f) {
            val fillWidthDp = with(density) { (thumbWidthPx + drag.value + insetPx).coerceAtMost(constraints.maxWidth.toFloat()).toDp() }
            Box(
                modifier = Modifier
                    .width(fillWidthDp)
                    .height(58.dp)
                    .background(red.copy(alpha = 0.20f + 0.68f * progress), trackShape)
            )
        }

        // Текст с бегущим бликом в покое и плавным растворением при сдвиге
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(start = thumbWidthDp + 4.dp)
                .graphicsLayer {
                    translationX = drag.value * 0.14f
                    alpha = (1f - progress * 2.3f).coerceIn(0f, 1f)
                },
            contentAlignment = Alignment.Center
        ) {
            val shimmerBrush = if (!dragging && !confirmed) {
                Brush.linearGradient(
                    colors = listOf(Theme.ink.copy(alpha = 0.50f), Theme.ink, Theme.ink.copy(alpha = 0.50f)),
                    start = Offset((shimmer - 0.28f) * 320f, 0f),
                    end = Offset((shimmer + 0.28f) * 320f, 0f)
                )
            } else {
                SolidColor(Theme.ink.copy(alpha = 0.72f))
            }
            Text(
                text = title,
                fontSize = if (finishing) 13.sp else 15.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = if (finishing) 0.6.sp else 2.sp,
                style = TextStyle(brush = shimmerBrush)
            )
        }

        // Ползунок с живой пружиной
        Box(
            modifier = Modifier
                .align(Alignment.CenterStart)
                .offset { IntOffset((insetPx + drag.value).roundToInt(), 0) }
                .size(width = thumbWidthDp, height = 50.dp)
                .graphicsLayer {
                    scaleX = thumbScale
                    scaleY = thumbScale
                }
                .clip(thumbShape)
                .background(thumbBg, thumbShape)
                .pointerInput(maxDrag) {
                    var currentDrag = 0f
                    detectHorizontalDragGestures(
                        onDragStart = {
                            if (confirmed) return@detectHorizontalDragGestures
                            dragging = true
                            currentDrag = drag.value
                            haptics.light()
                        },
                        onHorizontalDrag = { change, amount ->
                            if (confirmed) return@detectHorizontalDragGestures
                            change.consume()
                            currentDrag = (currentDrag + amount).coerceIn(0f, maxDrag)
                            val target = currentDrag
                            val armedNow = target >= maxDrag * 0.76f
                            if (armedNow != armed) {
                                armed = armedNow
                                if (armedNow) haptics.medium() else haptics.light()
                            }
                            scope.launch { drag.snapTo(target) }
                        },
                        onDragEnd = {
                            if (confirmed) return@detectHorizontalDragGestures
                            dragging = false
                            if (currentDrag >= maxDrag * 0.76f) {
                                confirmed = true
                                armed = true
                                haptics.medium()
                                scope.launch {
                                    drag.animateTo(maxDrag, Motion.bouncy())
                                    onConfirmed()
                                }
                            } else {
                                armed = false
                                scope.launch { drag.animateTo(0f, Motion.bouncy()) }
                            }
                        },
                        onDragCancel = {
                            if (!confirmed) {
                                dragging = false
                                armed = false
                                scope.launch { drag.animateTo(0f, Motion.bouncy()) }
                            }
                        }
                    )
                },
            contentAlignment = Alignment.Center
        ) {
            if (armed || confirmed) {
                Icon(if (finishing) Icons.Filled.Check else Icons.Filled.Delete, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
            } else {
                Text(
                    text = "»",
                    color = Theme.canvas,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.graphicsLayer {
                        translationX = if (!dragging) chevronNudge.dp.toPx() else 0f
                    }
                )
            }
        }

        // Контур поверх трека
        Box(
            modifier = Modifier
                .fillMaxSize()
                .border(1.dp, borderColor, trackShape)
        )
    }
}

// MARK: - Время отдыха

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun RestDurationDialog(
    initial: Int,
    manual: Boolean = false,
    onSelect: (Int) -> Unit,
    onDismiss: () -> Unit
) {
    var duration by remember { mutableIntStateOf(initial.coerceIn(0, 3595) / 5 * 5) }
    val english = L10n.isEnglish
    fun select(value: Int) {
        if (value == duration) return
        duration = value
        if (!manual) onSelect(value)
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        shape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp),
        containerColor = Theme.tone(0xFF0F0F0F),
        contentColor = Theme.ink
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 26.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Text(if (manual) (if (english) "Timer" else "Таймер") else (if (english) "Rest between sets" else "Отдых между подходами"),
                color = Theme.ink.copy(alpha = 0.62f), fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                RestWheel(Modifier.weight(1f), duration / 60, 60, 1, if (english) "min" else "мин") {
                    select(it * 60 + duration % 60)
                }
                RestWheel(Modifier.weight(1f), duration % 60 / 5, 12, 5, if (english) "sec" else "сек") {
                    select(duration / 60 * 60 + it * 5)
                }
            }
            if (manual) {
                androidx.compose.material3.Button(
                    onClick = { onSelect(duration) }, enabled = duration > 0,
                    colors = androidx.compose.material3.ButtonDefaults.buttonColors(containerColor = Theme.ink, contentColor = Theme.canvas),
                    shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth().height(48.dp)
                ) {
                    Text(if (english) "Start" else "Старт", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
            }
        }
    }
}

@Composable
private fun RestWheel(
    modifier: Modifier, initialRow: Int, count: Int, step: Int, unit: String, onSettle: (Int) -> Unit
) {
    val state = rememberLazyListState(initialFirstVisibleItemIndex = initialRow)
    val latest by rememberUpdatedState(onSettle)
    val haptics = rememberHapticEngine()
    val rowHeight = 34.dp
    val scope = rememberCoroutineScope()
    LaunchedEffect(state) {
        var previous = initialRow
        snapshotFlow {
            // Отступы уже центрируют строку с offset = 0. Из-за округления dp
            // на один пиксель предыдущая строка иногда всё ещё видна.
            if (state.isScrollInProgress) null
            else state.layoutInfo.visibleItemsInfo.minByOrNull { abs(it.offset) }?.index
        }
            .collect { row ->
                if (row != null && row != previous) {
                    previous = row
                    haptics.selection()
                    latest(row)
                }
            }
    }
    Box(modifier.height(rowHeight * 5), contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxWidth().height(rowHeight).background(Theme.ink.copy(alpha = 0.075f), CircleShape))
        LazyColumn(
            state = state, modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(vertical = rowHeight * 2),
            flingBehavior = rememberSnapFlingBehavior(lazyListState = state)
        ) {
            items(count) { index ->
                Box(
                    Modifier.fillMaxWidth().height(rowHeight).graphicsLayer {
                        val offset = index - state.firstVisibleItemIndex - state.firstVisibleItemScrollOffset.toFloat() / rowHeight.roundToPx()
                        val distance = abs(offset).coerceAtMost(2.5f)
                        alpha = (1f - 0.40f * distance).coerceAtLeast(0.06f)
                        rotationX = -offset * 17f
                        scaleX = 1f - 0.06f * distance
                        scaleY = scaleX
                    }.clickable { scope.launch { state.animateScrollToItem(index) } },
                    contentAlignment = Alignment.Center
                ) {
                    Text("${index * step} $unit", color = Theme.ink, fontSize = 20.sp,
                        fontWeight = FontWeight.Normal, maxLines = 1)
                }
            }
        }
    }
}

// MARK: - Заметка

@Composable
private fun WorkoutNoteDialog(initialNote: String, onSave: (String) -> Unit, onDismiss: () -> Unit) {
    var text by remember { mutableStateOf(initialNote) }
    AlertDialog(
        modifier = Modifier.popIn(),
        onDismissRequest = onDismiss,
        containerColor = Theme.tone(0xFF1C1C1F),
        title = { Text("Заметка к тренировке", color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Bold) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { text = it },
                placeholder = { Text("Как прошла тренировка? Самочувствие, сон...", color = Color.Gray) },
                colors = OutlinedTextFieldDefaults.colors(
                    focusedTextColor = Theme.ink,
                    unfocusedTextColor = Theme.ink,
                    focusedBorderColor = Theme.accent,
                    unfocusedBorderColor = Theme.ink.copy(alpha = 0.2f),
                    cursorColor = Theme.accent
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(140.dp)
            )
        },
        confirmButton = {
            TextButton(onClick = { onSave(text) }) {
                Text("Готово", color = Theme.accent, fontWeight = FontWeight.Bold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Отмена", color = Theme.ink.copy(alpha = 0.6f)) }
        }
    )
}

@Composable
private fun SupersetSelectionDialog(initialKey: String, actions: SessionActions, onDismiss: () -> Unit) {
    var selected by remember(initialKey) { mutableStateOf(setOf(initialKey)) }
    val candidates = WorkoutSessionManager.exercises.filter { it.prescription.supersetID == null && it.prescription.splitNames.isEmpty() }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Theme.tone(0xFF1C1C1F),
        title = { Text("Объединить в суперсет", color = Theme.ink) },
        text = {
            Column {
                Text("Веса и подходы останутся отдельными. Изменение сохранится для этого дня в следующих неделях плана.", color = Theme.ink.copy(alpha = 0.65f))
                LazyColumn {
                    itemsIndexed(candidates, key = { _, ex -> ex.id }) { _, ex ->
                        Row(Modifier.fillMaxWidth().clickable {
                            if (ex.key != initialKey) selected = if (ex.key in selected) selected - ex.key else selected + ex.key
                        }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            androidx.compose.material3.Checkbox(
                                checked = ex.key in selected,
                                onCheckedChange = if (ex.key == initialKey) null else { checked -> selected = if (checked) selected + ex.key else selected - ex.key }
                            )
                            Text(ex.prescription.name, color = Theme.ink, modifier = Modifier.weight(1f))
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(enabled = selected.size >= 2, onClick = { actions.joinSuperset(selected); onDismiss() }) {
                Text("Объединить", color = if (selected.size >= 2) Theme.accent else Color.Gray)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Отмена", color = Theme.ink) } }
    )
}

@Composable
private fun QuickExerciseHistoryDialog(
    profile: ProgramProfile,
    exerciseName: String,
    onDismiss: () -> Unit
) {
    val points = remember(profile, exerciseName) { profile.fullHistory(exerciseName) }
    val allEntries = remember(points) { points.flatMap { it.entries } }
    val bestSet = remember(allEntries) {
        allEntries.maxWithOrNull(compareBy<com.texasprogram.app.model.SetEntry> { it.weight }.thenBy { it.reps })
    }
    val bestE1RM = remember(allEntries) {
        val top = allEntries.mapNotNull { set ->
            if (set.weight > 0.0 && set.reps > 0) {
                if (set.reps == 1) set.weight else set.weight * (1.0 + set.reps / 30.0)
            } else null
        }.maxOrNull() ?: return@remember null
        kotlin.math.round(top * 2.0) / 2.0
    }
    fun fmtKg(value: Double): String =
        if (value % 1.0 == 0.0) value.toInt().toString() else String.format(Locale.US, "%.1f", value)

    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Theme.canvas)
                .padding(WindowInsets.statusBars.asPaddingValues())
                .padding(WindowInsets.navigationBars.asPaddingValues())
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    exerciseName,
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                Spacer(Modifier.width(8.dp))
                Box(
                    Modifier.size(36.dp).clip(CircleShape).background(Theme.surfaceSoft).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = L("Закрыть"), tint = Theme.ink, modifier = Modifier.size(18.dp))
                }
            }

            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                item(key = "stats") {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        QuickHistoryStatTile(
                            title = L("Личный рекорд"),
                            value = bestSet?.let { s ->
                                if (s.weight > 0.0) "${fmtKg(s.weight)} × ${s.reps}" else "${s.reps} ${L("повт.")}"
                            } ?: "—",
                            accent = true,
                            modifier = Modifier.weight(1f)
                        )
                        QuickHistoryStatTile(
                            title = L("Расч. 1ПМ"),
                            value = bestE1RM?.let { "${fmtKg(it)} ${L("кг")}" } ?: "—",
                            accent = false,
                            modifier = Modifier.weight(1f)
                        )
                        QuickHistoryStatTile(
                            title = L("Сессий"),
                            value = "${points.size}",
                            accent = false,
                            modifier = Modifier.weight(1f)
                        )
                    }
                }

                if (points.isEmpty()) {
                    item(key = "empty") {
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(20.dp))
                                .background(Theme.tone(0xFF161617))
                                .padding(28.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Filled.BarChart, contentDescription = null, tint = Theme.ink.copy(alpha = 0.35f), modifier = Modifier.size(32.dp))
                            Text(L("Пока нет истории"), color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                            Text(
                                L("После первых записанных подходов здесь появятся твои прошлые веса и личный рекорд."),
                                color = Theme.ink.copy(alpha = 0.55f),
                                fontSize = 14.sp,
                                textAlign = TextAlign.Center
                            )
                        }
                    }
                } else {
                    item(key = "label") {
                        Text(
                            L("ПОСЛЕДНИЕ ТРЕНИРОВКИ"),
                            color = Theme.ink.copy(alpha = 0.45f),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = 1.1.sp
                        )
                    }
                    val recent = points.takeLast(5).reversed()
                    itemsIndexed(recent, key = { idx, p -> "${p.archiveKey ?: "${p.week}-${p.day}"}-$idx" }) { _, point ->
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(18.dp))
                                .background(Theme.tone(0xFF161617))
                                .padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (point.week == ProgramProfile.FREE_WEEK) L("Своя тренировка")
                                    else L("Неделя ${point.week} · день ${point.day}"),
                                    color = Theme.ink,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.weight(1f)
                                )
                                if (point.tonnage > 0.0) {
                                    Text("${point.tonnage.toInt()} ${L("кг")}", color = Theme.ink.copy(alpha = 0.5f), fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                            Row(
                                Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                point.entries.forEach { set ->
                                    val label = if (set.weight > 0.0) "${fmtKg(set.weight)} × ${set.reps}" else "${set.reps} ${L("повт.")}"
                                    Text(
                                        label,
                                        color = Theme.ink,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(Theme.surfaceSoft)
                                            .padding(horizontal = 10.dp, vertical = 6.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun QuickHistoryStatTile(title: String, value: String, accent: Boolean, modifier: Modifier = Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.tone(0xFF161617))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(title, color = Theme.ink.copy(alpha = 0.5f), fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(value, color = if (accent) Theme.accent else Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

internal val PersonalStage.position: String
    get() = L("Неделя") + " " + week + " · " + L("День") + " " + day

internal val PersonalStage.detail: String
    get() {
        val first = sets.firstOrNull() ?: return ""
        if (!mixed) return sets.size.toString() + " × " + first.reps + " · " + first.weightText
        return sets.joinToString("\n") { set ->
            val hint = if (set.kind.isSpecial) " · " + L(set.kind.hint) else ""
            set.weightText + " × " + L(set.reps) + hint
        }
    }

private val PersonalStage.caption: String
    get() {
        val reps = sets.firstOrNull()?.reps.orEmpty()
        val info = if (mixed) "\n" + detail else if (reps.contains("RPE")) "\n" + reps else ""
        return L(PersonalRule.title(source)) + "\n" + position + info
    }

@Composable
internal fun PersonalRuleDialog(
    name: String,
    lift: String,
    existing: PersonalRule?,
    editable: Boolean,
    onSave: (PersonalRule?) -> Boolean,
    dismiss: () -> Unit,
    activeProfile: ProgramProfile? = null,
    saveExtended: ((PersonalRule?, Int) -> Boolean)? = null
) {
    var source by remember { mutableStateOf(existing?.source.orEmpty()) }
    var maximum by remember { mutableStateOf(existing?.let { formatWeight(it.maximum) }.orEmpty()) }
    var level by remember { mutableStateOf(existing?.level ?: 0) }
    var restart by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val continues = source == existing?.source && (source != "FULL_BODY" || level == existing?.level)
    val kg = maximum.trim().replace(',', '.').toDoubleOrNull()
    val rule = if (source.isNotEmpty() && kg != null && kg in 20.0..600.0 && (source != "PRO_TEXAS" || kg >= 25.0)) {
        PersonalRule(lift, source, kg, if (source == "FULL_BODY") level else 0,
            if (continues && !restart) existing?.completed.orEmpty() else emptyList())
    } else null
    val target = remember(rule, activeProfile) {
        if (rule != null && rule != existing && editable) activeProfile?.suggestedCycle(rule) else null
    }
    var extend by remember(target) { mutableStateOf(false) }
    val upcoming = remember(rule) { rule?.stages()?.drop(rule.completed.size)?.take(3).orEmpty() }
    AlertDialog(
        onDismissRequest = dismiss,
        containerColor = Theme.tone(0xFF1C1C1F),
        title = { Text(L("Программа нагрузки"), color = Theme.ink, fontWeight = FontWeight.Bold) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(name, color = Theme.ink, fontWeight = FontWeight.Bold)
                (listOf("") + PersonalRule.sources).forEach { code ->
                    RuleChoice(L(PersonalRule.title(code)), source == code, editable) {
                        if ((source == "UPPER_LOWER") != (code == "UPPER_LOWER")) {
                            maximum = existing?.takeIf { it.source == code }?.let { formatWeight(it.maximum) }.orEmpty()
                        }
                        source = code
                        restart = false
                    }
                }
                Text(L("Схема действует во все дни с этим движением. Пропущенная тренировка не сдвигает очередь."),
                    color = Theme.ink.copy(alpha = 0.7f), fontSize = 13.sp)
                if (source.isNotEmpty()) {
                    if (source == "FULL_BODY") {
                        Text(L("Стаж"), color = Theme.ink, fontWeight = FontWeight.Bold)
                        FullBodyLevel.entries.forEachIndexed { index, item ->
                            RuleChoice(L(item.title), index == level, editable) { level = index }
                        }
                    }
                    OutlinedTextField(
                        value = maximum, onValueChange = { maximum = it }, singleLine = true, enabled = editable,
                        label = { Text(L(if (source == "UPPER_LOWER") "1ПМ, кг" else "5ПМ, кг"), color = Theme.ink) },
                        placeholder = { Text(if (source == "PRO_TEXAS") "25–600" else "20–600") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedTextColor = Theme.ink, unfocusedTextColor = Theme.ink, disabledTextColor = Theme.ink,
                            focusedBorderColor = Theme.accent, cursorColor = Theme.accent
                        )
                    )
                    if (maximum.isNotBlank() && rule == null) {
                        Text(if (source == "PRO_TEXAS") "25–600" else "20–600", color = Theme.accent)
                    }
                    Text(L(if (source == "UPPER_LOWER") "Максимальный вес на одно повторение." else "Максимальный вес на пять повторений."),
                        color = Theme.ink.copy(alpha = 0.7f), fontSize = 13.sp)
                    if (continues && !existing?.completed.isNullOrEmpty()) {
                        RuleChoice(L("Начать цикл заново"), restart, editable) { restart = !restart }
                    }
                    if (rule != null) {
                        if (target != null) {
                            Text(L("Есть схемы, которые не успеют завершиться за этот цикл."), color = Theme.warning, fontSize = 13.sp)
                            if (target <= 52) RuleChoice(L("Продлить цикл до недели") + " " + target, extend, true) { extend = !extend }
                            else Text(L("Потребуется ещё один цикл или больше дней с этим упражнением."), color = Theme.textSecondary)
                        }
                        Text(L("Ближайшие тренировки"), color = Theme.ink, fontWeight = FontWeight.Bold)
                        if (upcoming.isEmpty()) Text(L("Цикл завершён. Начни заново или верни свою нагрузку."), color = Theme.accent)
                        upcoming.forEach { stage ->
                            Text(stage.position, color = Theme.ink.copy(alpha = 0.7f), fontSize = 13.sp)
                            Text(stage.detail, color = Theme.ink, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                if (!editable) Text(L("Схему можно менять до первого подхода. В плане должен быть один блок этого движения за день."), color = Theme.accent)
                if (failed) Text(L("Не удалось обновить упражнение. Открой тренировку заново."), color = Theme.accent)
            }
        },
        confirmButton = {
            val enabled = editable && rule != existing && (source.isEmpty() || upcoming.isNotEmpty())
            TextButton(enabled = enabled, onClick = {
                val ok = if (extend && target != null && target <= 52 && saveExtended != null)
                    saveExtended(rule, target) else onSave(rule)
                if (ok) dismiss() else failed = true
            }) {
                Text(L("Готово"), color = Theme.accent.copy(alpha = if (enabled) 1f else 0.4f))
            }
        },
        dismissButton = { TextButton(onClick = dismiss) { Text(L("Отмена"), color = Theme.ink) } }
    )
}

@Composable
private fun RuleChoice(label: String, selected: Boolean, editable: Boolean, choose: () -> Unit) {
    Text(
        (if (selected) "✓  " else "") + label,
        color = if (selected) Theme.accent else Theme.ink,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
            .background(Theme.ink.copy(alpha = 0.06f))
            .clickable(enabled = editable, onClick = choose).padding(10.dp)
    )
}
