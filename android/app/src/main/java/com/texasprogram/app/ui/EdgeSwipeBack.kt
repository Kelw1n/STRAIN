package com.texasprogram.app.ui

import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import kotlin.math.abs

/** The system gesture dispatches Back itself. This covers touches delivered to the app,
 * including devices using on-screen navigation buttons. */
@Composable
internal fun rememberEdgeSwipeBack(): Modifier {
    val back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher ?: return Modifier
    val ime = WindowInsets.ime
    return Modifier.pointerInput(back, ime) {
        val edge = 26.dp.toPx()
        val edgeTravel = 65.dp.toPx()
        val centerTravel = 90.dp.toPx()
        val slop = viewConfiguration.touchSlop
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            // A drag that starts during input must never navigate, even if the IME
            // disappears before the finger lifts.
            if (ime.getBottom(this) > 0 || !back.hasEnabledCallbacks()) return@awaitEachGesture
            val fromEdge = down.position.x in 0f..edge
            val requiredTravel = if (fromEdge) edgeTravel else centerTravel
            // A child pager, slider or horizontal list gets first refusal away from the edge.
            val pass = if (fromEdge) PointerEventPass.Initial else PointerEventPass.Main
            var claimed = false
            while (true) {
                val event = awaitPointerEvent(pass)
                if (event.changes.any { it.id != down.id && it.pressed }) break
                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                if (change.isConsumed || ime.getBottom(this) > 0 || !back.hasEnabledCallbacks()) break
                val travel = change.position - down.position
                if (!claimed && maxOf(abs(travel.x), abs(travel.y)) > slop) {
                    if (travel.x <= 0 || travel.x <= abs(travel.y) * 1.5f) break
                    claimed = true
                }
                if (claimed) change.consume()
                if (!change.pressed) {
                    if (claimed && travel.x >= requiredTravel && travel.x > abs(travel.y) * 1.5f) {
                        back.onBackPressed()
                    }
                    break
                }
            }
        }
    }
}
