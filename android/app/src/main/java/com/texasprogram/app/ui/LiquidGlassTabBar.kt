package com.texasprogram.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountCircle
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Restaurant
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import com.texasprogram.app.service.L10n
import kotlin.math.PI
import kotlin.math.abs

/// Вкладки. Залитая иконка видна сквозь линзу, контурная — вне её, как в iOS-версии.
enum class MainTabItem(val title: String, val icon: ImageVector, val outlinedIcon: ImageVector) {
    TODAY("Главное", Icons.Filled.Home, Icons.Outlined.Home),
    WORKOUT("Тренировка", Icons.Filled.FitnessCenter, Icons.Outlined.FitnessCenter),
    PROGRESS("Активность", Icons.Filled.BarChart, Icons.Outlined.BarChart),
    NUTRITION("Питание", Icons.Filled.Restaurant, Icons.Outlined.Restaurant),
    COMMUNITY("Друзья", Icons.Filled.Groups, Icons.Outlined.Groups),
    PROFILE("Профиль", Icons.Filled.AccountCircle, Icons.Outlined.AccountCircle)
}

/// Повторное нажатие на открытую вкладку, как в iOS-версии: открытый внутри
/// экран закрывается, а начальный экран едет наверх. Вкладки слушают свой
/// счётчик и сами решают, что для них «начало».
object TabReselect {
    private val counts = mutableStateMapOf<MainTabItem, Int>()

    fun fire(tab: MainTabItem) {
        counts[tab] = (counts[tab] ?: 0) + 1
    }

    fun count(tab: MainTabItem): Int = counts[tab] ?: 0
}

/// Повторное нажатие на эту вкладку. Первый показ экрана — не нажатие.
@Composable
fun OnTabReselect(tab: MainTabItem, action: suspend () -> Unit) {
    val count = TabReselect.count(tab)
    val handled = remember { intArrayOf(count) }
    val current by rememberUpdatedState(action)
    LaunchedEffect(count) {
        if (count == handled[0]) return@LaunchedEffect
        handled[0] = count
        current()
    }
}

/// Наверх даже из глубины ленты: прыжок поближе, а последние экраны — плавно.
/// Иначе прокрутка с сотого поста собирала бы по пути все промежуточные.
suspend fun androidx.compose.foundation.lazy.LazyListState.scrollToTop() {
    if (firstVisibleItemIndex > 4) scrollToItem(4)
    animateScrollToItem(0)
}

private val BAR_HEIGHT = 62.dp
private val REST_LENS_HEIGHT = 48.dp
/// На сколько поднятая линза выходит за верх и низ панели.
private val OVERHANG = 7.dp
private const val MAGNIFICATION = 1.28f

/// Пружины с параметрами iOS-версии: stiffness = (2π / response)².
private fun stiffness(response: Double): Float = ((2 * PI / response) * (2 * PI / response)).toFloat()
/// Посадка на вкладку: быстро и мягко, с едва заметной каплей в конце.
private val settleSpring = spring<Float>(dampingRatio = 0.82f, stiffness = stiffness(0.34))
/// Подъём линзы в момент касания.
private val liftSpring = spring<Float>(dampingRatio = 0.88f, stiffness = stiffness(0.22))
/// Слежение за пальцем: почти без задержки, но не рывками.
private val followSpring = spring<Float>(dampingRatio = 0.86f, stiffness = stiffness(0.18))

/// Плавающая панель вкладок с линзой из жидкого стекла.
///
/// Палец можно поставить и вести: линза поднимается над панелью, едет за ним,
/// тянется по скорости и увеличивает иконки под собой. Вкладка под пальцем
/// открывается сразу, пока ведёшь; отпустил — линза садится на неё.
///
/// Иконки нарисованы дважды: нижний слой контурный, в линзе в нём дырка;
/// верхний залитый, виден только сквозь линзу и увеличен вокруг её центра.
///
/// Вся анимация — в фазе отрисовки: положение линзы читается только в
/// `draw`-лямбдах, поэтому ведение пальцем не перекомпоновывает ничего.
@Composable
fun LiquidGlassTabBar(
    selectedTab: MainTabItem,
    onTabSelected: (MainTabItem) -> Unit,
    modifier: Modifier = Modifier,
    /// Вкладки с красной точкой: например, «Друзья» с непрочитанными сообщениями.
    badges: Set<MainTabItem> = emptySet(),
    /// Нажали на уже открытую вкладку — вернуть её к началу.
    onReselect: (MainTabItem) -> Unit = {}
) {
    val haptics = rememberHapticEngine()
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val tabs = remember { MainTabItem.entries.toList() }
    val selectedIndex = tabs.indexOf(selectedTab).coerceAtLeast(0)
    val currentSelected by rememberUpdatedState(selectedIndex)
    val currentOnSelect by rememberUpdatedState(onTabSelected)
    val currentOnReselect by rememberUpdatedState(onReselect)

    val lensX = remember { Animatable(Float.NaN) }
    val lift = remember { Animatable(0f) }
    val stretch = remember { Animatable(0f) }
    val touching = remember { BooleanArray(1) }
    val clip = remember { Path() }

    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp)
            .padding(bottom = 8.dp)
            .height(BAR_HEIGHT)
    ) {
        val widthPx = constraints.maxWidth.toFloat()
        val itemPx = widthPx / tabs.size
        val restLensH = with(density) { REST_LENS_HEIGHT.toPx() }
        val liftedLensH = with(density) { (BAR_HEIGHT + OVERHANG * 2).toPx() }
        val inset = with(density) { 8.dp.toPx() }
        val px = density.density

        fun center(index: Int) = itemPx * (index + 0.5f)
        fun indexAt(x: Float) = (x / itemPx).toInt().coerceIn(0, tabs.lastIndex)

        fun lensRect(heightPx: Float): Rect {
            val l = lift.value.coerceIn(0f, 1.2f)
            val s = stretch.value
            // Поднятая линза шире вкладки, как у REBRN: под её краем видно соседей.
            val w = (lerp(itemPx - inset, itemPx * 1.24f, l)) * (1 + s)
            val h = lerp(restLensH, liftedLensH, l) * (1 - s * 0.4f)
            val half = w / 2
            val raw = lensX.value.takeUnless { it.isNaN() } ?: center(currentSelected)
            val mid = if (widthPx > w + 4) raw.coerceIn(half + 2, widthPx - half - 2) else widthPx / 2
            val cy = heightPx / 2
            return Rect(mid - half, cy - h / 2, mid + half, cy + h / 2)
        }

        // Вкладку сменили не пальцем (кнопкой «Закрыть», ссылкой) — линза едет следом.
        LaunchedEffect(selectedIndex, widthPx) {
            if (touching[0]) return@LaunchedEffect
            if (lensX.value.isNaN()) lensX.snapTo(center(selectedIndex))
            else lensX.animateTo(center(selectedIndex), settleSpring)
        }

        // Подложка панели. Тень отдельным слоем: модификатор тени обрезает
        // содержимое по форме, а поднятая линза выходит за край панели.
        Spacer(
            Modifier
                .matchParentSize()
                .shadow(if (Theme.isLight) 14.dp else 22.dp, CircleShape, clip = false, ambientColor = Color.Black, spotColor = Color.Black)
                .background(Theme.tone(0xF0141417), CircleShape)
                .border(
                    1.dp,
                    Brush.verticalGradient(
                        0f to glassEdge(0.28f),
                        0.35f to glassEdge(0.06f),
                        0.65f to Color.Transparent,
                        1f to glassEdge(0.14f)
                    ),
                    CircleShape
                )
        )

        Box(
            Modifier
                .fillMaxSize()
                .pointerInput(tabs.size, widthPx) {
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        touching[0] = true
                        val tracker = VelocityTracker()
                        tracker.addPosition(down.uptimeMillis, down.position)
                        var index = indexAt(down.position.x)
                        // Нажали на открытую вкладку и не уводили палец — это «к началу».
                        val startIndex = index
                        val startedOnSelected = startIndex == currentSelected
                        var wandered = false
                        var released = false
                        var lastX = down.position.x
                        // Какую вкладку уже открыли этим жестом: ведёшь пальцем —
                        // вкладки листаются сразу, а не после того, как отпустишь.
                        var shown = currentSelected
                        haptics.light()
                        scope.launch {
                            if (lensX.value.isNaN()) lensX.snapTo(center(currentSelected))
                            lensX.animateTo(lastX, liftSpring)
                        }
                        scope.launch { lift.animateTo(1f, liftSpring) }
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) {
                                    lastX = change.position.x
                                    released = true
                                    break
                                }
                                change.consume()
                                tracker.addPosition(change.uptimeMillis, change.position)
                                lastX = change.position.x
                                val target = lastX
                                scope.launch { lensX.animateTo(target, followSpring) }
                                // Растяжение по скорости: быстро ведёшь — капля вытягивается.
                                val velocity = abs(tracker.calculateVelocity().x) / px
                                scope.launch { stretch.animateTo(minOf(velocity / 2600f, 0.24f), followSpring) }
                                val next = indexAt(lastX)
                                if (next != index) {
                                    index = next
                                    wandered = true
                                    haptics.selection()
                                    if (next != shown) {
                                        shown = next
                                        currentOnSelect(tabs[next])
                                    }
                                }
                            }
                        } finally {
                            touching[0] = false
                            val target = indexAt(lastX)
                            if (target != shown) {
                                haptics.medium()
                                currentOnSelect(tabs[target])
                            }
                            scope.launch { lensX.animateTo(center(target), settleSpring) }
                            scope.launch { lift.animateTo(0f, settleSpring) }
                            scope.launch { stretch.animateTo(0f, settleSpring) }
                            if (released && startedOnSelected && !wandered && target == startIndex) {
                                currentOnReselect(tabs[target])
                            }
                        }
                    }
                }
        ) {
            // Нижний слой: контурные иконки с дыркой там, где линза.
            IconRow(
                tabs = tabs,
                filled = false,
                selectedIndex = selectedIndex,
                onSelect = { if (it == tabs[currentSelected]) currentOnReselect(it) else currentOnSelect(it) },
                modifier = Modifier
                    .matchParentSize()
                    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                    .drawWithContent {
                        drawContent()
                        val r = lensRect(size.height)
                        drawRoundRect(
                            color = Theme.canvas,
                            topLeft = r.topLeft,
                            size = r.size,
                            cornerRadius = CornerRadius(r.height / 2),
                            blendMode = BlendMode.Clear
                        )
                    }
            )

            // Тело линзы.
            Spacer(
                Modifier
                    .matchParentSize()
                    .drawBehind { drawLens(lensRect(size.height), lift.value.coerceIn(0f, 1f)) }
            )

            // Верхний слой: залитые иконки, видны только сквозь линзу и увеличены.
            IconRow(
                tabs = tabs,
                filled = true,
                selectedIndex = selectedIndex,
                onSelect = null,
                modifier = Modifier
                    .matchParentSize()
                    .drawWithContent {
                        val r = lensRect(size.height)
                        clip.reset()
                        clip.addRoundRect(RoundRect(r, CornerRadius(r.height / 2)))
                        val magnify = 1f + (MAGNIFICATION - 1f) * lift.value.coerceIn(0f, 1f)
                        clipPath(clip) {
                            scale(magnify, Offset(r.center.x, size.height / 2)) {
                                this@drawWithContent.drawContent()
                            }
                        }
                    }
            )

            // Красные точки поверх иконок.
            if (badges.isNotEmpty()) {
                Spacer(
                    Modifier
                        .matchParentSize()
                        .drawBehind {
                            tabs.forEachIndexed { index, tab ->
                                if (tab !in badges) return@forEachIndexed
                                val dot = Offset(center(index) + 14 * px, size.height / 2 - 12 * px)
                                drawCircle(Theme.canvas, radius = 7 * px, center = dot)
                                drawCircle(Theme.record, radius = 5 * px, center = dot)
                            }
                        }
                )
            }
        }
    }
}

@Composable
private fun IconRow(
    tabs: List<MainTabItem>,
    filled: Boolean,
    selectedIndex: Int,
    onSelect: ((MainTabItem) -> Unit)?,
    modifier: Modifier
) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        tabs.forEachIndexed { index, tab ->
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .then(
                        if (onSelect != null) {
                            // Нажатия ловит панель целиком; здесь — только для экранного диктора.
                            Modifier.semantics {
                                role = Role.Tab
                                selected = index == selectedIndex
                                contentDescription = L10n.tr(tab.title)
                                onClick { onSelect(tab); true }
                            }
                        } else Modifier
                    ),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (filled) tab.icon else tab.outlinedIcon,
                    contentDescription = null,
                    tint = if (filled) Theme.ink else Theme.ink.copy(alpha = 0.5f),
                    modifier = Modifier.size(24.dp)
                )
            }
        }
    }
}

private val rimColors = listOf(
    Color(0xFFFF7A7A), Color(0xFFFFD27A), Color(0xFF7AFFC0),
    Color(0xFF7AC8FF), Color(0xFFC77AFF), Color(0xFFFF7A7A)
)

/// Кромка стекла: белый блик на тёмной теме, тонкая тень на светлой —
/// белое на светлом не видно.
internal fun glassEdge(alpha: Float): Color =
    if (Theme.isLight) Color.Black.copy(alpha = alpha * 0.35f) else Color.White.copy(alpha = alpha)

/// В покое линза — тёмная таблетка, как у REBRN; поднятая — прозрачное
/// стекло с бликом сверху и радужной каймой по краю, как стекло iOS 26.
private fun DrawScope.drawLens(r: Rect, l: Float) {
    val radius = CornerRadius(r.height / 2)
    if (l < 1f) {
        drawRoundRect(Color.Black.copy(alpha = (if (Theme.isLight) 0.07f else 0.55f) * (1f - l)), r.topLeft, r.size, radius)
    }
    if (l > 0f) {
        drawRoundRect(Theme.ink.copy(alpha = 0.07f * l), r.topLeft, r.size, radius)
        val pad = 2.dp.toPx()
        drawRoundRect(
            brush = Brush.verticalGradient(
                listOf(Color.White.copy(alpha = 0.24f * l), Color.Transparent),
                startY = r.top,
                endY = r.center.y
            ),
            topLeft = Offset(r.left + pad, r.top + pad),
            size = Size(r.width - pad * 2, r.height - pad * 2),
            cornerRadius = CornerRadius((r.height - pad * 2) / 2)
        )
        val rim = 2.dp.toPx()
        drawRoundRect(
            brush = Brush.sweepGradient(rimColors.map { it.copy(alpha = 0.32f * l) }, center = r.center),
            topLeft = Offset(r.left + rim / 2, r.top + rim / 2),
            size = Size(r.width - rim, r.height - rim),
            cornerRadius = CornerRadius((r.height - rim) / 2),
            style = Stroke(rim)
        )
    }
    val stroke = lerp(1.dp.toPx(), 1.2.dp.toPx(), l)
    drawRoundRect(
        brush = Brush.verticalGradient(
            0f to glassEdge(lerp(0.12f, 0.75f, l)),
            0.45f to glassEdge(lerp(0.04f, 0.12f, l)),
            1f to glassEdge(lerp(0.06f, 0.35f, l)),
            startY = r.top,
            endY = r.bottom
        ),
        topLeft = Offset(r.left + stroke / 2, r.top + stroke / 2),
        size = Size(r.width - stroke, r.height - stroke),
        cornerRadius = CornerRadius((r.height - stroke) / 2),
        style = Stroke(stroke)
    )
}

private fun lerp(a: Float, b: Float, t: Float): Float = a + (b - a) * t
