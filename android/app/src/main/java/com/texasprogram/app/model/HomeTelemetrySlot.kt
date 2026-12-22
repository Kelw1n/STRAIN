package com.texasprogram.app.model

import android.content.Context

// Настраиваемые 3 верхних виджета на главном экране (симметрично с iOS).

enum class HomeTelemetrySlot(
    val key: String,
    val shortLabel: String,
    val fullTitle: String
) {
    STEPS("steps", "ШАГИ", "Шаги"),
    PLAN("plan", "ПЛАН", "Недельный план"),
    VOLUME("volume", "ТОННАЖ", "Тоннаж недели"),
    PROTEIN("protein", "БЕЛОК", "Белок за день"),
    READINESS("readiness", "ГОТОВ", "Готовность дня"),
    STREAK("streak", "СЕРИЯ", "Серия недель");

    companion object {
        const val PREFS = "workout_hub"
        const val STORAGE_KEY = "home_telemetry_slots_v1"

        private val fallbackOrder = listOf(PLAN, VOLUME, STEPS, PROTEIN, READINESS, STREAK)
        private val byKey = entries.associateBy { it.key }

        fun fromKey(raw: String): HomeTelemetrySlot? = byKey[raw.trim().lowercase()]

        fun resolve(raw: String?, hasProteinToday: Boolean): List<HomeTelemetrySlot> {
            val trimmed = raw?.trim().orEmpty()
            if (trimmed.isEmpty()) {
                return listOf(PLAN, VOLUME, if (hasProteinToday) PROTEIN else READINESS)
            }
            val result = mutableListOf<HomeTelemetrySlot>()
            for (token in trimmed.split(',')) {
                val slot = fromKey(token) ?: continue
                if (slot !in result) result.add(slot)
                if (result.size == 3) return result
            }
            for (candidate in fallbackOrder) {
                if (candidate !in result) result.add(candidate)
                if (result.size == 3) break
            }
            return result
        }

        fun assign(
            current: List<HomeTelemetrySlot>,
            position: Int,
            choice: HomeTelemetrySlot
        ): List<HomeTelemetrySlot> {
            val next = resolve(current.joinToString(",") { it.key }, hasProteinToday = false).toMutableList()
            if (position !in 0..2) return next
            val existingIdx = next.indexOf(choice)
            if (existingIdx == position) return next
            if (existingIdx >= 0) {
                val previous = next[position]
                next[position] = choice
                next[existingIdx] = previous
            } else {
                next[position] = choice
            }
            return next
        }

        fun encode(slots: List<HomeTelemetrySlot>): String =
            resolve(slots.joinToString(",") { it.key }, hasProteinToday = false)
                .joinToString(",") { it.key }

        fun loadRaw(context: Context): String =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(STORAGE_KEY, "").orEmpty()

        fun saveRaw(context: Context, raw: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putString(STORAGE_KEY, raw).apply()
        }
    }
}
