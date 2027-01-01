package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.*
import com.texasprogram.app.service.L
import com.texasprogram.app.service.RuDate
import com.texasprogram.app.service.RuPlural
import java.time.LocalDate

private fun elapsed(seconds: Int): String {
    if (seconds <= 0) return "—"
    val hours = seconds / 3600
    val minutes = seconds / 60 % 60
    return when {
        hours == 0 -> "${maxOf(1, minutes)} " + L("мин")
        minutes == 0 -> "$hours " + L("ч")
        else -> "$hours " + L("ч") + " $minutes " + L("мин")
    }
}

@Composable
internal fun SummaryCard(profile: ProgramProfile, data: ProgressOverview, period: ProgressPeriod,
                         onPeriod: (ProgressPeriod) -> Unit, onWeek: () -> Unit) {
    val today = LocalDate.now()
    var ranges by remember { mutableStateOf(false) }
    var actions by remember { mutableStateOf(false) }
    var recap by remember { mutableStateOf<TrainingRecap?>(null) }
    val periods = remember(profile.completionLog, today) { TrainingRecap.periods(profile.completionLog) }
    recap?.let { TrainingRecapDialog(it) { recap = null } }
    CardView(padding = 15.dp, spacing = 12.dp, corner = 21.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Тренировки", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Theme.ink)
            Box {
                Row(Modifier.clickable { ranges = true }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(period.title, color = Theme.accent, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    Icon(Icons.Filled.KeyboardArrowDown, null, tint = Theme.accent, modifier = Modifier.size(18.dp))
                }
                DropdownMenu(expanded = ranges, onDismissRequest = { ranges = false }, containerColor = Theme.surface, shape = RoundedCornerShape(16.dp)) {
                    ProgressPeriod.entries.forEach { range ->
                        DropdownMenuItem(text = { Text(range.title, color = if (range == period) Theme.accent else Theme.ink) },
                            onClick = { ranges = false; onPeriod(range) })
                    }
                }
            }
            Box {
                IconButton(onClick = { actions = true }) { Icon(Icons.Filled.MoreHoriz, L("Отчёты"), tint = Theme.ink) }
                DropdownMenu(expanded = actions, onDismissRequest = { actions = false }, containerColor = Theme.surface, shape = RoundedCornerShape(16.dp)) {
                    DropdownMenuItem(text = { Text("Итоги недели", color = Theme.ink) }, onClick = { actions = false; onWeek() })
                    if (periods.isNotEmpty()) {
                        Text("Итоги в слайдах", Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                            color = Theme.textSecondary, fontSize = 12.sp)
                    }
                    periods.forEach { p ->
                        DropdownMenuItem(text = { Text(p.title, color = Theme.ink) },
                            onClick = { actions = false; recap = TrainingRecap.build(profile, p) })
                    }
                }
            }
        }
        val count = data.records.size
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            listOf(
                count.toString() to RuPlural.word(count, "тренировка", "тренировки", "тренировок"),
                elapsed(data.seconds) to "время", formatTonnage(data.total) to "объём"
            ).forEach { (value, label) ->
                Column(Modifier.weight(1f)) {
                    Text(value, color = Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                    Text(label, color = Theme.textSecondary, fontSize = 12.sp)
                }
            }
        }
        var metric by rememberSaveable { mutableIntStateOf(1) }
        val labels = listOf("Время", "Объём", "Тренировки")
        val bars = remember(data, metric) {
            if (metric == 1) data.bars else {
                val buckets = data.records.groupBy { data.scale.start(LocalDate.ofEpochDay(it.epochDay)) }
                data.bars.map { (date, _) ->
                    val rows = buckets[data.scale.start(date)].orEmpty()
                    date to if (metric == 0) rows.sumOf { (it.durationSeconds ?: 0).coerceAtLeast(0).toDouble() }
                        else rows.size.toDouble()
                }
            }
        }
        when {
            bars.any { it.second > 0 } -> VolumeBars(data, bars, metric, labels[metric])
            else -> Text(when {
                profile.completionLog.isEmpty() -> "Появятся после первой тренировки"
                data.records.isEmpty() -> "За этот период тренировок нет"
                metric == 0 -> "Нет данных о времени"
                else -> "Запишите вес и повторы, чтобы увидеть график объёма"
            }, color = Theme.textSecondary, fontSize = 13.sp)
        }
        SegmentedControl(labels, metric) { metric = it }
    }
}

@Composable
private fun VolumeBars(data: ProgressOverview, bars: List<Pair<LocalDate, Double>>, metric: Int, label: String) {
    fun value(amount: Double) = when (metric) {
        0 -> if (amount > 0) elapsed(amount.toInt()) else "0"
        1 -> formatTonnage(amount)
        else -> amount.toInt().toString()
    }
    val peak = bars.indices.maxBy { bars[it].second }
    var selected by remember(data, metric) { mutableStateOf<Int?>(null) }
    val focus = selected ?: peak
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(if (metric == 1) data.scale.title else label, Modifier.weight(1f), color = Theme.textSecondary, fontSize = 12.sp)
        Text(data.scale.label(bars[focus].first) + " · " + value(bars[focus].second),
            color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
    Row(Modifier.fillMaxWidth().height(104.dp), verticalAlignment = Alignment.Bottom) {
        bars.forEachIndexed { index, (date, volume) ->
            val summary = data.scale.label(date) + " · " + value(volume)
            Box(Modifier.weight(1f).fillMaxHeight().semantics { contentDescription = summary }
                .clickable { selected = if (selected == index) null else index }
                .padding(horizontal = 2.dp), contentAlignment = Alignment.BottomCenter) {
                Box(Modifier.fillMaxWidth().fillMaxHeight((volume / bars[peak].second).toFloat().coerceIn(0f, 1f))
                    .background(Theme.accent.copy(alpha = if (index == focus) 1f else .62f), RoundedCornerShape(5.dp)))
            }
        }
    }
    val last = bars.lastIndex
    val ticks = if (last < 5) bars.indices.toList() else listOf(0, last / 3, last * 2 / 3, last)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        ticks.forEach { Text(data.scale.label(bars[it].first), color = Theme.textSecondary, fontSize = 10.sp) }
    }
}

@Composable
internal fun JournalSearch(query: String, onChange: (String) -> Unit, history: () -> Unit,
                           notes: () -> Unit, restore: (() -> Unit)?) {
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(value = query, onValueChange = onChange, modifier = Modifier.weight(1f), singleLine = true,
            shape = RoundedCornerShape(16.dp),
            placeholder = { Text("Упражнение или заметка", color = Theme.textSecondary, fontSize = 13.sp) },
            leadingIcon = { Icon(Icons.Filled.Search, null, tint = Theme.textSecondary) },
            trailingIcon = if (query.isEmpty()) null else ({
                IconButton(onClick = { onChange("") }) {
                    Icon(Icons.Filled.Close, L("Очистить"), tint = Theme.textSecondary)
                }
            }),
            colors = OutlinedTextFieldDefaults.colors(focusedTextColor = Theme.ink, unfocusedTextColor = Theme.ink,
                focusedBorderColor = Theme.accent, unfocusedBorderColor = Theme.hairline, cursorColor = Theme.accent))
        Box {
            IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreHoriz, L("Действия журнала"), tint = Theme.ink) }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, containerColor = Theme.surface, shape = RoundedCornerShape(16.dp)) {
                DropdownMenuItem(text = { Text("История упражнений", color = Theme.ink) }, onClick = { menu = false; history() })
                DropdownMenuItem(text = { Text("Заметки", color = Theme.ink) }, onClick = { menu = false; notes() })
                if (restore != null) {
                    DropdownMenuItem(text = { Text("Указать даты тренировок", color = Theme.ink) }, onClick = { menu = false; restore() })
                }
            }
        }
    }
}

@Composable
internal fun JournalRow(entry: JournalEntry, term: String, edit: () -> Unit) {
    val record = entry.record
    val match = entry.exercises.firstOrNull { it.contains(term, true) } ?: entry.exercises.firstOrNull()
    val details = listOfNotNull(record.durationSeconds?.let(::elapsed), match).joinToString(" · ")
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(15.dp)).background(Theme.surface)
        .clickable(onClickLabel = L("Редактировать тренировку"), onClick = edit).padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(RuDate.shortDayMonth(LocalDate.ofEpochDay(record.epochDay)), Modifier.width(48.dp),
            color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.Bold)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            RawText(entry.title, color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (details.isNotBlank()) RawText(details, color = Theme.textSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (entry.note.isNotBlank()) RawText(entry.note, color = Theme.textSecondary, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.Filled.Edit, L("Редактировать тренировку"), tint = Theme.textSecondary, modifier = Modifier.size(15.dp))
    }
}
