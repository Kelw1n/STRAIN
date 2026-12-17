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
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Restaurant
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.translate
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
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
    WORKOUT("Тренировка", Icons.Filled.FitnessCenter, Icons.Outlined.FitnessCenter),
    PROGRESS("Прогресс", Icons.Filled.BarChart, Icons.Outlined.BarChart),
    NUTRITION("Питание", Icons.Filled.Restaurant, Icons.Outlined.Restaurant),
    COMMUNITY("Сообщество", Icons.Filled.Groups, Icons.Outlined.Groups)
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

private val BAR_HEIGHT = 56.dp
private val REST_LENS_HEIGHT = 50.dp
/// На сколько поднятая линза выходит за верх и низ панели.
private val OVERHANG = 6.dp
private const val MAGNIFICATION = 1.136f

/// Пружины с параметрами iOS-версии: stiffness = (2π / response)².
private fun stiffness(response: Double): Float = ((2 * PI / response) * (2 * PI / response)).toFloat()
/// Посадка на вкладку: быстро и мягко, с едва заметной каплей в конце.
private val settleSpring = spring<Float>(dampingRatio = 0.86f, stiffness = stiffness(0.32))
/// Подъём линзы в момент касания.
private val liftSpring = spring<Float>(dampingRatio = 0.82f, stiffness = stiffness(0.24))
/// Слежение за пальцем: почти без задержки, но не рывками.
private val followSpring = spring<Float>(dampingRatio = 0.96f, stiffness = stiffness(0.095))

/// The lens tracks the finger; only a completed gesture switches screens.
@Composable
internal fun LiquidGlassTabBar(
    selectedTab: MainTabItem,
    onTabSelected: (MainTabItem) -> Unit,
    modifier: Modifier = Modifier,
    backdrop: TabBackdrop? = null,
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
    var hovered by remember { mutableIntStateOf(-1) }

    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp)
            .padding(bottom = 8.dp)
            .height(BAR_HEIGHT)
    ) {
        val widthPx = constraints.maxWidth.toFloat()
        val itemPx = widthPx / tabs.size
        val restLensH = with(density) { REST_LENS_HEIGHT.toPx() }
        val liftedLensH = with(density) { (BAR_HEIGHT + OVERHANG * 2).toPx() }
        val inset = with(density) { 2.dp.toPx() }
        val px = density.density

        fun center(index: Int) = itemPx * (index + 0.5f)
        fun indexAt(x: Float) = (x / itemPx).toInt().coerceIn(0, tabs.lastIndex)

        fun lensRect(heightPx: Float): Rect {
            val l = lift.value.coerceIn(0f, 1.2f)
            val s = stretch.value
            // Поднятая линза шире вкладки, как у REBRN: под её краем видно соседей.
            val w = (lerp(itemPx - inset, itemPx * 1.42f, l)) * (1 + s)
            val h = lerp(restLensH, liftedLensH, l) * (1 - s * 0.4f)
            val half = w / 2
            val raw = lensX.value.takeUnless { it.isNaN() } ?: center(currentSelected)
            val mid = if (widthPx > w + 4) raw.coerceIn(half - 3 * px, widthPx - half + 3 * px) else widthPx / 2
            val cy = heightPx / 2
            return Rect(mid - half, cy - h / 2, mid + half, cy + h / 2)
        }

        // Вкладку сменили не пальцем (кнопкой «Закрыть», ссылкой) — линза едет следом.
        LaunchedEffect(selectedIndex, widthPx) {
            if (touching[0]) return@LaunchedEffect
            if (lensX.value.isNaN()) lensX.snapTo(center(selectedIndex))
            else lensX.animateTo(center(selectedIndex), settleSpring)
        }
        LaunchedEffect(backdrop) {
            if (backdrop == null) return@LaunchedEffect
            snapshotFlow { lift.value > 0.001f || touching[0] }
                .collect { backdrop.active = it }
        }

        // Подложка панели. Тень отдельным слоем: модификатор тени обрезает
        // содержимое по форме, а поднятая линза выходит за край панели.
        Spacer(
            Modifier
                .matchParentSize()
                .background(Color(0x387A7A7A), CircleShape)
                .border(0.7.dp, Color.White.copy(alpha = 0.1f), CircleShape)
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
                        hovered = index
                        haptics.light()
                        val downX = down.position.x
                        scope.launch {
                            if (lensX.value.isNaN()) lensX.snapTo(center(currentSelected))
                            lensX.animateTo(downX, liftSpring)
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
                                scope.launch { stretch.animateTo(minOf(velocity / 4200f, 0.12f), followSpring) }
                                val next = indexAt(lastX)
                                if (next != index) {
                                    index = next
                                    wandered = true
                                    haptics.selection()
                                    hovered = next
                                }
                            }
                        } finally {
                            touching[0] = false
                            val target = if (released) indexAt(lastX) else currentSelected
                            hovered = -1
                            if (released && target != currentSelected) {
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
            if (backdrop != null) {
                RefractedBackdrop(backdrop, ::lensRect, { lift.value },
                    Modifier.align(Alignment.Center).fillMaxWidth().requiredHeight(BAR_HEIGHT + OVERHANG * 2))
            }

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
                selectedIndex = hovered.takeIf { it >= 0 } ?: selectedIndex,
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
                                drawCircle(Theme.record, radius = 3 * px, center = dot)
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
                    imageVector = if (filled && index == selectedIndex) tab.icon else tab.outlinedIcon,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = if (filled) 1f else 0.94f),
                    modifier = Modifier.size(22.dp)
                )
            }
        }
    }
}

/// Кромка стекла: белый блик на тёмной теме, тонкая тень на светлой —
/// белое на светлом не видно.
internal fun glassEdge(alpha: Float): Color =
    if (Theme.isLight) Color.Black.copy(alpha = alpha * 0.35f) else Color.White.copy(alpha = alpha)

/// В покое линза — тёмная таблетка, как у REBRN; поднятая — прозрачное
/// стекло с бликом сверху и радужной каймой по краю, как стекло iOS 26.
private fun DrawScope.drawLens(r: Rect, l: Float) {
    val radius = CornerRadius(r.height / 2)
    drawRoundRect(Color.Black.copy(alpha = 0.44f * (1f - l)), r.topLeft, r.size, radius)
    if (l <= 0f) return
    val stroke = 0.8.dp.toPx()
    drawRoundRect(
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.65f * l),
            Color.Black.copy(alpha = 0.10f * l), Color.White.copy(alpha = 0.30f * l)), r.top, r.bottom),
        Offset(r.left + stroke / 2, r.top + stroke / 2),
        Size((r.width - stroke).coerceAtLeast(0f), (r.height - stroke).coerceAtLeast(0f)),
        radius, style = Stroke(stroke)
    )
}

private fun lerp(a: Float, b: Float, t: Float): Float = a + (b - a) * t

// Record the content before the dock is drawn, so the lens cannot sample itself.
internal class TabBackdrop(val layer: GraphicsLayer) {
    var origin by mutableStateOf(Offset.Zero)
        private set
    var active by mutableStateOf(false)

    fun source(): Modifier = Modifier.onGloballyPositioned { origin = it.positionInRoot() }
        .drawWithContent {
            if (!active) {
                this@drawWithContent.drawContent()
            } else {
                layer.record { this@drawWithContent.drawContent() }
                drawLayer(layer)
            }
        }
}

@Composable
internal fun rememberTabBackdrop(): TabBackdrop {
    val layer = rememberGraphicsLayer()
    return remember(layer) { TabBackdrop(layer) }
}

@Composable
private fun RefractedBackdrop(backdrop: TabBackdrop, rect: (Float) -> Rect, lift: () -> Float, modifier: Modifier) {
    var origin by remember { mutableStateOf(Offset.Zero) }
    val path = remember { Path() }
    val optics = if (Build.VERSION.SDK_INT >= 33) remember { TabLensShader() } else null
    Spacer(modifier.onGloballyPositioned { origin = it.positionInRoot() }
        .graphicsLayer {
            val height = size.height
            val amount = lift().coerceIn(0f, 1f)
            alpha = amount
            if (Build.VERSION.SDK_INT >= 33 && optics != null) {
                renderEffect = if (amount > 0f) optics.effect(rect(height), density) else null
            }
        }
        .drawBehind {
            if (lift() <= 0f) return@drawBehind
            val delta = backdrop.origin - origin
            val r = rect(size.height)
            if (optics == null) {
                path.reset()
                path.addRoundRect(RoundRect(r, CornerRadius(r.height / 2)))
                clipPath(path) {
                    scale(1.12f, r.center) { translate(delta.x, delta.y) { drawLayer(backdrop.layer) } }
                }
            } else {
                translate(delta.x, delta.y) { drawLayer(backdrop.layer) }
            }
        })
}

@RequiresApi(33)
private class TabLensShader {
    private val shader = android.graphics.RuntimeShader("""
        uniform shader scene;
        uniform float2 center;
        uniform float2 extent;
        uniform float pixelScale;
        half4 main(float2 xy) {
            float2 p = xy - center;
            float radius = min(extent.x, extent.y);
            float2 axis = sign(p) * min(abs(p), extent - radius);
            float2 normal = p - axis;
            float distance = length(normal);
            float inside = radius - distance;
            if (inside <= 0.0) return half4(0);
            float edge = 1.0 - smoothstep(0.0, 12.0 * pixelScale, inside);
            float2 bend = normal / max(distance, 1.0);
            float2 sampleAt = xy - p * 0.12 - bend * edge * 8.5 * pixelScale;
            float2 dispersion = bend * edge * 3.0 * pixelScale;
            half4 base = scene.eval(sampleAt);
            base.r = scene.eval(sampleAt - dispersion).r;
            base.b = scene.eval(sampleAt + dispersion).b;
            return base * half(smoothstep(0.0, 0.65 * pixelScale, inside));
        }
    """.trimIndent())

    fun effect(r: Rect, pixelScale: Float): androidx.compose.ui.graphics.RenderEffect {
        shader.setFloatUniform("pixelScale", pixelScale)
        shader.setFloatUniform("center", r.center.x, r.center.y)
        shader.setFloatUniform("extent", r.width / 2f, r.height / 2f)
        return android.graphics.RenderEffect.createRuntimeShaderEffect(shader, "scene").asComposeRenderEffect()
    }
}
