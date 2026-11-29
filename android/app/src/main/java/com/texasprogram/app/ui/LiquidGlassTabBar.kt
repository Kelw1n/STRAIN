package com.texasprogram.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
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
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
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
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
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
private val REST_LENS_HEIGHT = 51.dp
/// На сколько поднятая линза выходит за верх и низ панели.
private val OVERHANG = 2.dp
private const val MAGNIFICATION = 1.13f

/// Пружины с параметрами iOS-версии: stiffness = (2π / response)².
private fun stiffness(response: Double): Float = ((2 * PI / response) * (2 * PI / response)).toFloat()
/// Посадка на вкладку: быстро и мягко, с едва заметной каплей в конце.
private val settleSpring = spring<Float>(dampingRatio = 1f, stiffness = stiffness(0.32))
/// Подъём линзы в момент касания.
private val liftSpring = spring<Float>(dampingRatio = 0.95f, stiffness = stiffness(0.19))

/// Плавающая панель вкладок с линзой из жидкого стекла.
///
/// Линза следует за пальцем. Выбранный экран меняется при отпускании.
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
    val density = LocalDensity.current
    val tabs = remember { MainTabItem.entries.toList() }
    val selectedIndex = tabs.indexOf(selectedTab).coerceAtLeast(0)
    val currentSelected by rememberUpdatedState(selectedIndex)
    val currentOnSelect by rememberUpdatedState(onTabSelected)
    val currentOnReselect by rememberUpdatedState(onReselect)

    var dragging by remember { mutableStateOf(false) }
    val lift = animateFloatAsState(if (dragging) 1f else 0f, if (dragging) liftSpring else settleSpring, label = "glassLift")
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
        val inset = with(density) { 4.dp.toPx() }
        val px = density.density
        val lensX = remember(widthPx) { Animatable(itemPx * (selectedIndex + 0.5f)) }
        var fingerX by remember(widthPx) { mutableFloatStateOf(Float.NaN) }

        fun center(index: Int) = itemPx * (index + 0.5f)
        fun indexAt(x: Float) = (x / itemPx).toInt().coerceIn(0, tabs.lastIndex)

        fun lensRect(heightPx: Float): Rect {
            val l = lift.value.coerceIn(0f, 1f)
            val w = lerp((itemPx - inset).coerceAtLeast(0f), itemPx * 1.16f, l)
            val h = lerp(restLensH, liftedLensH, l)
            val half = w / 2
            val raw = if (fingerX.isNaN()) lensX.value else fingerX
            val mid = if (widthPx > w + 4) raw.coerceIn(half + 2, widthPx - half - 2) else widthPx / 2
            val cy = heightPx / 2
            return Rect(mid - half, cy - h / 2, mid + half, cy + h / 2)
        }

        LaunchedEffect(selectedIndex, widthPx, dragging) {
            if (!dragging) {
                if (!fingerX.isNaN()) {
                    lensX.snapTo(fingerX)
                    if (dragging) return@LaunchedEffect
                    fingerX = Float.NaN
                }
                lensX.animateTo(center(selectedIndex), settleSpring)
            }
        }

        // Подложка панели. Тень отдельным слоем: модификатор тени обрезает
        // содержимое по форме, а поднятая линза выходит за край панели.
        Spacer(
            Modifier
                .matchParentSize()
                .shadow(if (Theme.isLight) 8.dp else 14.dp, CircleShape, clip = false)
                .background(Theme.tone(0xD21C1C20), CircleShape)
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
                .pointerInput(tabs.size, widthPx, px) {
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        var index = indexAt(down.position.x)
                        val startIndex = index
                        val touchSlop = viewConfiguration.touchSlop
                        haptics.light()
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (change.isConsumed || event.changes.any { it.id != down.id && it.pressed }) break
                                val position = change.position
                                val next = indexAt(position.x)
                                val travel = position - down.position
                                if (!dragging && maxOf(abs(travel.x), abs(travel.y)) > touchSlop) {
                                    if (abs(travel.x) <= abs(travel.y)) break
                                    dragging = true
                                }
                                if (!change.pressed) {
                                    change.consume()
                                    if (position.y in (-20 * px)..(size.height + 20 * px)) {
                                        val target = if (dragging) next else startIndex
                                        if (target != currentSelected) currentOnSelect(tabs[target])
                                        else if (!dragging) currentOnReselect(tabs[target])
                                    }
                                    break
                                }
                                if (dragging) {
                                    change.consume()
                                    fingerX = position.x
                                    if (next != index) {
                                        index = next
                                        haptics.selection()
                                    }
                                }
                            }
                        } finally {
                            dragging = false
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
                                contentDescription = tab.title
                                onClick { onSelect(tab); true }
                            }
                        } else Modifier
                    ),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (filled) tab.icon else tab.outlinedIcon,
                    contentDescription = null,
                    tint = if (filled) Theme.ink else Theme.ink.copy(alpha = 0.76f),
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
        drawRoundRect(Color.Black.copy(alpha = (if (Theme.isLight) 0.11f else 0.48f) * (1f - l)), r.topLeft, r.size, radius)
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
            brush = Brush.sweepGradient(rimColors.map { it.copy(alpha = 0.16f * l) }, center = r.center),
            topLeft = Offset(r.left + rim / 2, r.top + rim / 2),
            size = Size(r.width - rim, r.height - rim),
            cornerRadius = CornerRadius((r.height - rim) / 2),
            style = Stroke(rim)
        )
    }
    val stroke = lerp(1.dp.toPx(), 1.2.dp.toPx(), l)
    drawRoundRect(
        brush = Brush.verticalGradient(
            0f to glassEdge(lerp(0.14f, 0.52f, l)),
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
