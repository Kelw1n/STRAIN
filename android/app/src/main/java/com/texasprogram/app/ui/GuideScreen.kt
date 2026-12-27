package com.texasprogram.app.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccessibilityNew
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.HourglassEmpty
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.PauseCircle
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.Scale
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material.icons.filled.Terrain
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.TrainingProgramKind

private data class GuideItem(
    val id: String,
    val icon: ImageVector,
    val title: String,
    val text: String
)

@Composable
fun GuideScreen(programKind: TrainingProgramKind, contentPadding: PaddingValues) {
    var opened by remember { mutableStateOf<String?>(null) }

    val items = buildList {
        add(
            GuideItem(
                "start", Icons.Filled.Flag, "Как начать",
                // Фулбади и продвинутый техас тоже считаются от 5ПМ.
                if (programKind.usesFiveRepMax)
                    "Протестируй настоящий пятиповторный максимум в приседаниях, жиме лёжа и становой тяге. Введи именно проверенные значения — программа рассчитает рабочие веса и постепенное увеличение нагрузки."
                else
                    "Протестируй 1ПМ в приседаниях, жиме лёжа и становой тяге. Программа рассчитает базовые веса с округлением к 5 кг. Для остальных упражнений подбирай вес по указанному RPE."
            )
        )
        if (programKind == TrainingProgramKind.TEXAS) {
            add(
                GuideItem(
                    "extra", Icons.Filled.Add, "Дополнительные упражнения",
                    "Дополнительные упражнения необязательны, но выбранное упражнение следует выполнять на протяжении всего цикла. Растянутый суперсет рук означает чередование бицепса и трицепса с полноценным отдыхом после каждого подхода."
                )
            )
        }
        add(
            GuideItem(
                "rest", Icons.Filled.HourglassEmpty, "Отдых",
                "Отдыхай до полного восстановления. Минимум — 3 минуты; при необходимости отдых может занимать 10 минут и больше."
            )
        )
        if (programKind == TrainingProgramKind.TEXAS) {
            add(
                GuideItem(
                    "peak", Icons.Filled.Terrain, "Пикирование",
                    "Пикирование — необязательная часть после основной 12-недельной программы. Используй его только если хочешь проверить 1ПМ или подготовиться к соревнованиям. Перед запуском внеси свежие 5ПМ."
                )
            )
        }
        if (programKind == TrainingProgramKind.UPPER_LOWER) {
            add(
                GuideItem(
                    "bench14", Icons.Filled.MonitorHeart, "Жим 14",
                    "Волновая прогрессия из 14 жимовых тренировок вынесена в отдельный раздел: там весь цикл по подходам, проценты от 1ПМ и своя отметка выполнения. Негативные повторы выполняй только со страхующим и заранее оговорённой подачей штанги."
                )
            )
        }
    }

    val appGuideItems = listOf(
        GuideItem(
            "app-body", Icons.Filled.AccessibilityNew, "Где карта тела и журнал?",
            "Карта восстановления мышц, замеры и фото тела находятся в разделе «Прогресс → Тело». В журнале можно найти тренировку по упражнению или заметке, отредактировать или удалить запись. История упражнений и восстановление дат доступны в меню «…»."
        ),
        GuideItem(
            "app-weights", Icons.Filled.Scale, "Как работают веса и автоприбавка?",
            "В готовых программах базовые веса считаются от 5ПМ/1ПМ. В упражнениях со своим весом STRAIN предлагает прибавку (+2,5 кг) после 3 тренировок подряд с выполненной верхней границей повторений. При усилии 9–10/10 или перерыве дольше 3 недель прибавка пропускается специально — это не баг."
        ),
        GuideItem(
            "app-pause", Icons.Filled.PauseCircle, "Пропустил день или заболел?",
            "Нажми «Не смог пойти / Пауза» под кнопкой старта. Можно пропустить один день, поставить серию на паузу на время болезни или отпуска и вернуться с неделей разгрузки −20%. Тренировку с пометкой «Завтра» можно начать сразу сегодня — расписание подстроится."
        ),
        GuideItem(
            "app-workout", Icons.Filled.FitnessCenter, "Фишки во время тренировки",
            "Стрелка ↓ сверху сворачивает тренировку — таймер и подходы сохраняются. Иконка графика показывает прошлые подходы и твой рекорд, кнопка замены подбирает аналог занятому тренажёру, а в «…» лежат суперсеты, заметки и калькулятор блинов. Зажми название упражнения, чтобы поменять порядок."
        ),
        GuideItem(
            "app-nutrition", Icons.Filled.Restaurant, "Питание и «Неделя наблюдения»",
            "По методу Лимара первые 7 дней без цели — это нормально: приложение узнаёт твою реальную поддержку по еде и утреннему весу. Если свою норму калорий уже знаешь — нажми «Уже знаю норму — задать цель» прямо на карточке."
        ),
        GuideItem(
            "app-chats", Icons.Filled.Forum, "Чаты, голосовые и кружки",
            "Короткий тап по 🎤/🎥 переключает голос и кружок, удержание — записывает (вверх ↑ — замок, влево ← — отмена). Свайп влево по сообщению — ответ, двойной тап — 🔥, долгое нажатие — правка, пересылка или удаление."
        )
    )

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") { ScreenTitle("Гид по STRAIN") }

        item(key = "app-section") {
            Text(
                "КАК ВСЁ УСТРОЕНО В STRAIN",
                color = Theme.textSecondary,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.sp,
                modifier = Modifier.padding(start = 4.dp)
            )
        }

        items(appGuideItems, key = { it.id }) { item ->
            GuideCard(
                item = item,
                isOpen = opened == item.id
            ) { opened = if (opened == item.id) null else item.id }
        }

        item(key = "program-section") {
            Text(
                "О ПРОГРАММЕ",
                color = Theme.textSecondary,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.sp,
                modifier = Modifier.padding(start = 4.dp, top = 6.dp)
            )
        }

        items(items, key = { it.id }) { item ->
            GuideCard(
                item = item,
                isOpen = opened == item.id
            ) { opened = if (opened == item.id) null else item.id }
        }

        item(key = "rpe") {
            CardView(Modifier.appearIn(items.size)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Speed, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(8.dp))
                    Text("RPE", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                }
                Text(
                    "RPE — субъективная оценка оставшихся повторов в запасе. Записывай ощущения и регулируй нагрузку, если восстановление отличается от обычного.",
                    color = Theme.textSecondary,
                    fontSize = 14.sp
                )
                RpeRow("RPE 7", "3 повтора в запасе", 0.7f)
                RpeRow("RPE 8", "2 повтора в запасе", 0.8f)
                RpeRow("RPE 9", "1 повтор в запасе", 0.9f)
                RpeRow("RPE 10", "предел", 1f)
            }
        }
    }
}

@Composable
private fun RpeRow(label: String, detail: String, value: Float) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = Theme.textPrimary, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.width(58.dp))
        Box(Modifier.weight(1f)) {
            LineMeter(
                value = value,
                gradient = if (value >= 0.95f) Theme.recordGradient else Theme.accentGradient,
                height = 6.dp
            )
        }
        Spacer(Modifier.width(10.dp))
        Text(detail, color = Theme.textSecondary, fontSize = 12.sp, modifier = Modifier.width(120.dp))
    }
}

@Composable
private fun GuideCard(
    item: GuideItem,
    isOpen: Boolean,
    modifier: Modifier = Modifier,
    onTap: () -> Unit
) {
    val rotation by animateFloatAsState(if (isOpen) 180f else 0f, Motion.snappy(), label = "guide")
    CardView(modifier, padding = 16.dp) {
        Row(
            Modifier.fillMaxWidth().pressable(onClick = onTap),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                Modifier
                    .size(36.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(Theme.accentGradient),
                contentAlignment = Alignment.Center
            ) {
                Icon(item.icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
            }
            Spacer(Modifier.width(13.dp))
            Text(item.title, color = Theme.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.weight(1f))
            Icon(
                Icons.Filled.ExpandMore,
                contentDescription = null,
                tint = Theme.textSecondary,
                modifier = Modifier.size(18.dp).graphicsLayer { rotationZ = rotation }
            )
        }
        AnimatedVisibility(
            visible = isOpen,
            enter = fadeIn(Motion.fade()) + expandVertically(Motion.card()),
            exit = fadeOut(Motion.fade(180)) + shrinkVertically(Motion.card())
        ) {
            Text(item.text, color = Theme.textSecondary, fontSize = 14.sp)
        }
    }
}
