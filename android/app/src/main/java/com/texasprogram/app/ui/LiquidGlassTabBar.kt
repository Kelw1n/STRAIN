package com.texasprogram.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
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
import com.texasprogram.app.service.L10n
import kotlin.math.abs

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

private val dockHeight = 54.dp
private val dockSettle = tween<Float>(230, easing = CubicBezierEasing(0.2f, 0.72f, 0.25f, 1f))

/// Одна подложка, один ряд иконок и подсветка, которая следует за пальцем.
@Composable
fun LiquidGlassTabBar(
    selectedTab: MainTabItem,
    onTabSelected: (MainTabItem) -> Unit,
    modifier: Modifier = Modifier,
    badges: Set<MainTabItem> = emptySet(),
    onReselect: (MainTabItem) -> Unit = {}
) {
    val haptics = rememberHapticEngine()
    val density = LocalDensity.current
    val tabs = MainTabItem.entries
    val selectedIndex = selectedTab.ordinal
    val currentSelected by rememberUpdatedState(selectedIndex)
    val currentOnSelect by rememberUpdatedState(onTabSelected)
    val currentOnReselect by rememberUpdatedState(onReselect)

    Box(
        modifier.fillMaxWidth().padding(horizontal = 22.dp).padding(bottom = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        BoxWithConstraints(Modifier.widthIn(max = 440.dp).fillMaxWidth().height(dockHeight)) {
            val widthPx = constraints.maxWidth.toFloat()
            val item = widthPx / tabs.size
            val indicator = remember(widthPx) { Animatable(item * (selectedIndex + 0.5f)) }
            var dragging by remember(widthPx) { mutableStateOf(false) }
            var fingerX by remember(widthPx) { mutableFloatStateOf(Float.NaN) }
            val lift = animateFloatAsState(if (dragging) 1f else 0f, dockSettle, label = "dockHighlight")
            val dark = !Theme.isLight
            val ink = Theme.ink
            val canvas = Theme.canvas
            val badge = Theme.record

            fun center(index: Int) = item * (index + 0.5f)
            fun indexAt(x: Float) = if (item > 0) (x / item).toInt().coerceIn(0, tabs.lastIndex) else 0
            fun activate(index: Int, reselect: Boolean) {
                if (index != currentSelected) {
                    haptics.selection()
                    currentOnSelect(tabs[index])
                } else if (reselect) currentOnReselect(tabs[index])
            }

            LaunchedEffect(selectedIndex, widthPx, dragging) {
                if (!dragging) {
                    if (!fingerX.isNaN()) {
                        indicator.snapTo(fingerX)
                        fingerX = Float.NaN
                    }
                    indicator.animateTo(center(selectedIndex), dockSettle)
                }
            }

            Spacer(
                Modifier.matchParentSize()
                    .shadow(if (dark) 8.dp else 5.dp, CircleShape, clip = false)
                    .background(Theme.tone(0xED1B1B1D), CircleShape)
                    .border(1.dp, Brush.verticalGradient(listOf(glassEdge(0.22f), glassEdge(0.07f))), CircleShape)
                    .drawBehind {
                        val amount = lift.value
                        val pillWidth = (item - (12 - 6 * amount).dp.toPx()).coerceAtLeast(0f)
                        val pillHeight = (42 + 4 * amount).dp.toPx()
                        val inset = minOf(size.width / 2, pillWidth / 2 + 4.dp.toPx())
                        val rawX = if (fingerX.isNaN()) indicator.value else fingerX
                        val x = rawX.coerceIn(inset, size.width - inset)
                        val topLeft = Offset(x - pillWidth / 2, (size.height - pillHeight) / 2)
                        val pillSize = Size(pillWidth, pillHeight)
                        val radius = CornerRadius(pillHeight / 2)
                        val opacity = if (dark) 0.15f + 0.08f * amount else 0.08f + 0.05f * amount
                        drawRoundRect(ink.copy(alpha = opacity), topLeft, pillSize, radius)
                        val edge = 1.dp.toPx()
                        if (pillWidth > edge) {
                            drawRoundRect(
                                ink.copy(alpha = if (dark) 0.09f else 0.05f),
                                topLeft + Offset(edge / 2, edge / 2),
                                Size(pillWidth - edge, pillHeight - edge),
                                radius, style = Stroke(edge)
                            )
                        }
                    }
            )

            Row(
                Modifier.matchParentSize().pointerInput(widthPx, density.density) {
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        var horizontal = false
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (change.isConsumed || event.changes.any { it.id != down.id && it.pressed }) break
                                val travel = change.position - down.position
                                if (!horizontal && maxOf(abs(travel.x), abs(travel.y)) > viewConfiguration.touchSlop) {
                                    if (abs(travel.x) <= abs(travel.y)) break
                                    horizontal = true
                                }
                                val position = change.position
                                if (horizontal) {
                                    fingerX = position.x
                                    dragging = true
                                }
                                if (!change.pressed) {
                                    change.consume()
                                    val tolerance = 16.dp.toPx()
                                    if (position.y in -tolerance..(size.height + tolerance)) {
                                        activate(indexAt(if (horizontal) position.x else down.position.x), !horizontal)
                                    }
                                    break
                                }
                                if (horizontal) change.consume()
                            }
                        } finally {
                            dragging = false
                        }
                    }
                },
                verticalAlignment = Alignment.CenterVertically
            ) {
                tabs.forEachIndexed { index, tab ->
                    val active = index == selectedIndex
                    val name = L10n.tr(tab.title)
                    Box(
                        Modifier.weight(1f).fillMaxHeight().semantics {
                            role = Role.Tab
                            selected = active
                            contentDescription = name
                            onClick { activate(index, true); true }
                        },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            if (active) tab.icon else tab.outlinedIcon,
                            contentDescription = null,
                            tint = ink.copy(alpha = if (active) 1f else 0.68f),
                            modifier = Modifier.size(22.dp)
                        )
                        if (tab in badges) {
                            Spacer(Modifier.matchParentSize().drawBehind {
                                val dot = this.center + Offset(12.dp.toPx(), -10.dp.toPx())
                                drawCircle(canvas, radius = 5.dp.toPx(), center = dot)
                                drawCircle(badge, radius = 3.5.dp.toPx(), center = dot)
                            })
                        }
                    }
                }
            }
        }
    }
}

internal fun glassEdge(alpha: Float): Color =
    if (Theme.isLight) Color.Black.copy(alpha = alpha * 0.35f) else Color.White.copy(alpha = alpha)
