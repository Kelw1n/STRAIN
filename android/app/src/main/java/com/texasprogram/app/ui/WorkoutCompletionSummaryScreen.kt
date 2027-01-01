package com.texasprogram.app.ui

import com.texasprogram.app.service.L
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.PlusOne
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Divider
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.toMutableStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.foundation.Image
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.formatTonnage
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.WorkoutSessionManager
import com.texasprogram.app.model.SocialPostDraft
import com.texasprogram.app.model.SocialChatWorkout
import com.texasprogram.app.model.SocialWorkout
import com.texasprogram.app.service.SocialService
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.PersonAdd


@Composable
fun WorkoutCompletionSummaryScreen(
    profile: ProgramProfile,
    workout: ScheduledWorkout,
    onUpdateProfile: (ProgramProfile) -> Unit,
    onDismiss: () -> Unit
) {
    val haptic = LocalHapticFeedback.current
    val topInset = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()

    var workoutTitle by rememberSaveable { mutableStateOf<String>(L(workout.fullTitle)) }
    val workoutDescription = WorkoutSessionManager.noteText
    /// Оценка усилия 1–10; пусто — не ставили.
    var effortScore by rememberSaveable { mutableStateOf<Int?>(null) }
    // Фото и файл снимка переживают пересоздание экрана, пока открыта камера.
    val selectedImages = rememberSaveable(
        saver = listSaver<SnapshotStateList<Uri>, Uri>(save = { it.toList() }, restore = { it.toMutableStateList() })
    ) { mutableStateListOf() }

    var durationSeconds by rememberSaveable { mutableStateOf(WorkoutSessionManager.suggestedDurationSeconds()) }
    var showingDurationPicker by remember { mutableStateOf(false) }
    var expandedPanel by remember { mutableStateOf<SummaryPanel?>(null) }

    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickMultipleVisualMedia(5)
    ) { uris ->
        // Добавляем к уже выбранным и снятым, а не заменяем их.
        uris.forEach { if (selectedImages.size < 5 && it !in selectedImages) selectedImages.add(it) }
    }
    val context = LocalContext.current
    // Снимок сразу из экрана итогов: не надо выходить в «Камеру» и искать фото в галерее.
    val camera = rememberCameraLauncher { if (selectedImages.size < 5) selectedImages.add(it) }
    fun openCamera() = camera.launch()
    fun openGallery() {
        photoPickerLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    }
    /// Публиковать ли тренировку в ленту — по умолчанию да, если есть профиль.
    val publishToFeed = WorkoutSessionManager.publishToFeed
    /// Кому из друзей отправить тренировку карточкой в переписку.
    val recipients = WorkoutSessionManager.recipients

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Theme.tone(0xFF000000))
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(top = topInset + 8.dp, bottom = 120.dp, start = 16.dp, end = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Шапка: кнопка назад + компактный заголовок
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onDismiss()
                    },
                    modifier = Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(Theme.ink.copy(alpha = 0.12f))
                ) {
                    Icon(
                        imageVector = Icons.Filled.ArrowBack,
                        contentDescription = "Назад",
                        tint = Theme.ink,
                        modifier = Modifier.size(20.dp)
                    )
                }

                Text(
                    text = L("Итоги тренировки"),
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .weight(1f)
                        .padding(horizontal = 12.dp)
                )

                Spacer(Modifier.size(38.dp))
            }

            SummaryHeroSection(
                profile = profile,
                durationSeconds = durationSeconds,
                onEditDuration = {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    showingDurationPicker = true
                }
            )

            // Горизонтальные компактные чипы действий
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SummaryActionChip(
                    icon = Icons.Filled.CameraAlt,
                    label = if (selectedImages.isEmpty()) L("+ Фото") else L("Фото") + " · ${selectedImages.size}",
                    active = expandedPanel == SummaryPanel.PHOTOS || selectedImages.isNotEmpty(),
                    onClick = { expandedPanel = if (expandedPanel == SummaryPanel.PHOTOS) null else SummaryPanel.PHOTOS }
                )
                SummaryActionChip(
                    icon = Icons.Filled.Bolt,
                    label = if (effortScore == null) L("Усилие") else L("Усилие") + " · ${effortScore}/10",
                    active = expandedPanel == SummaryPanel.EFFORT || effortScore != null,
                    onClick = { expandedPanel = if (expandedPanel == SummaryPanel.EFFORT) null else SummaryPanel.EFFORT }
                )
                SummaryActionChip(
                    icon = Icons.Filled.Edit,
                    label = L("Заметка"),
                    active = expandedPanel == SummaryPanel.NOTE || workoutDescription.isNotBlank(),
                    onClick = { expandedPanel = if (expandedPanel == SummaryPanel.NOTE) null else SummaryPanel.NOTE }
                )
                SummaryActionChip(
                    icon = Icons.Filled.Public,
                    label = L("В ленту"),
                    active = expandedPanel == SummaryPanel.PUBLISH || (SocialService.isSignedIn && publishToFeed),
                    onClick = { expandedPanel = if (expandedPanel == SummaryPanel.PUBLISH) null else SummaryPanel.PUBLISH }
                )
                if (SocialService.isSignedIn) {
                    SummaryActionChip(
                        icon = Icons.Filled.PersonAdd,
                        label = if (recipients.isEmpty()) L("Друзьям") else L("Друзьям") + " · ${recipients.size}",
                        active = expandedPanel == SummaryPanel.FRIENDS || recipients.isNotEmpty(),
                        onClick = { expandedPanel = if (expandedPanel == SummaryPanel.FRIENDS) null else SummaryPanel.FRIENDS }
                    )
                }
                SummaryActionChip(
                    icon = Icons.Filled.Share,
                    label = L("Сторис"),
                    active = expandedPanel == SummaryPanel.SHARE,
                    onClick = { expandedPanel = if (expandedPanel == SummaryPanel.SHARE) null else SummaryPanel.SHARE }
                )
            }

            if (expandedPanel == null && SocialService.isSignedIn) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(Theme.tone(0xFF161616))
                        .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(18.dp))
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        L("Опубликовать в ленте STRAIN"),
                        color = Theme.ink,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f)
                    )
                    androidx.compose.material3.Switch(
                        checked = publishToFeed,
                        onCheckedChange = { WorkoutSessionManager.updateSharing(it, recipients) },
                        colors = androidx.compose.material3.SwitchDefaults.colors(checkedTrackColor = Theme.accent)
                    )
                }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.PHOTOS,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "ФОТО (${selectedImages.size}/5)",
                        color = Theme.ink.copy(alpha = 0.45f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(start = 4.dp)
                    )

                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(22.dp))
                            .background(Theme.tone(0xFF161616))
                            .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
                            .padding(16.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        if (selectedImages.isEmpty()) {
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(14.dp)
                            ) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(
                                        text = "Добавь фото к тренировке",
                                        color = Theme.ink,
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    Text(
                                        text = "до 5 штук · первое ляжет на карточку для сторис",
                                        color = Theme.ink.copy(alpha = 0.50f),
                                        fontSize = 13.sp
                                    )
                                }
                                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    PhotoSourceTile(Icons.Filled.CameraAlt, "Снять", large = true, modifier = Modifier.weight(1f), onClick = ::openCamera)
                                    PhotoSourceTile(Icons.Filled.PhotoLibrary, "Галерея", large = true, modifier = Modifier.weight(1f), onClick = ::openGallery)
                                }
                            }
                        } else {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                selectedImages.forEach { uri ->
                                    androidx.compose.runtime.key(uri) {
                                        // Миниатюра 80 dp: 12 Мп целиком в память не тянем — на слабых
                                        // телефонах пять таких фото роняли экран итогов.
                                        var bitmap by remember(uri) { mutableStateOf<android.graphics.Bitmap?>(null) }
                                        LaunchedEffect(uri) {
                                            bitmap = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                                decodeThumbnail(context, uri, 240)
                                            }
                                        }

                                        Box(
                                            modifier = Modifier
                                                .size(80.dp)
                                                .clip(RoundedCornerShape(14.dp))
                                                .background(Theme.tone(0xFF242428))
                                        ) {
                                            if (bitmap != null) {
                                                Image(
                                                    bitmap = bitmap!!.asImageBitmap(),
                                                    contentDescription = null,
                                                    contentScale = ContentScale.Crop,
                                                    modifier = Modifier.fillMaxSize()
                                                )
                                            }
                                            Box(
                                                modifier = Modifier
                                                    .align(Alignment.TopEnd)
                                                    .padding(4.dp)
                                                    .size(22.dp)
                                                    .pressable { selectedImages.remove(uri) }
                                                    .clip(CircleShape)
                                                    .background(Color.Black.copy(alpha = 0.7f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Filled.Close,
                                                    contentDescription = "Удалить",
                                                    tint = Color.White,
                                                    modifier = Modifier.size(14.dp)
                                                )
                                            }
                                        }
                                    }
                                }
                                if (selectedImages.size < 5) {
                                    PhotoSourceTile(Icons.Filled.CameraAlt, "Снять", large = false, onClick = ::openCamera)
                                    PhotoSourceTile(Icons.Filled.PhotoLibrary, "Галерея", large = false, onClick = ::openGallery)
                                }
                            }
                        }
                    }
                }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.NOTE,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Theme.tone(0xFF161616))
                        .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
                ) {
                    Column {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            OutlinedTextField(
                                value = workoutTitle,
                                onValueChange = { workoutTitle = it },
                                placeholder = { Text("Название тренировки", color = Theme.ink.copy(alpha = 0.35f)) },
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedTextColor = Theme.ink,
                                    unfocusedTextColor = Theme.ink,
                                    focusedBorderColor = Color.Transparent,
                                    unfocusedBorderColor = Color.Transparent
                                ),
                                textStyle = androidx.compose.ui.text.TextStyle(fontFamily = Theme.fontFamily,
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.Bold
                                ),
                                modifier = Modifier.weight(1f)
                            )
                            Icon(
                                imageVector = Icons.Filled.Edit,
                                contentDescription = null,
                                tint = Theme.ink.copy(alpha = 0.35f),
                                modifier = Modifier.size(16.dp)
                            )
                        }

                        HorizontalDivider(color = Theme.ink.copy(alpha = 0.08f), thickness = 1.dp)

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 14.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            OutlinedTextField(
                                value = workoutDescription,
                                onValueChange = WorkoutSessionManager::updateNote,
                                placeholder = { Text("Описание", color = Theme.ink.copy(alpha = 0.35f)) },
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedTextColor = Theme.ink,
                                    unfocusedTextColor = Theme.ink,
                                    focusedBorderColor = Color.Transparent,
                                    unfocusedBorderColor = Color.Transparent
                                ),
                                textStyle = androidx.compose.ui.text.TextStyle(fontFamily = Theme.fontFamily, fontSize = 15.sp),
                                minLines = 3,
                                modifier = Modifier.weight(1f)
                            )
                            Icon(
                                imageVector = Icons.Filled.Edit,
                                contentDescription = null,
                                tint = Theme.ink.copy(alpha = 0.35f),
                                modifier = Modifier
                                    .padding(top = 8.dp)
                                    .size(16.dp)
                            )
                        }
                    }
                }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.EFFORT,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "УСИЛИЕ",
                        color = Theme.ink.copy(alpha = 0.45f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                    EffortSlider(score = effortScore, onChange = { effortScore = it })
                }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.PUBLISH,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                PublishSection(publishToFeed) { WorkoutSessionManager.updateSharing(it, recipients) }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.FRIENDS && SocialService.isSignedIn,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                FriendsSection(recipients) { name ->
                    WorkoutSessionManager.updateSharing(publishToFeed, if (name in recipients) recipients - name else recipients + name)
                }
            }

            AnimatedVisibility(
                visible = expandedPanel == SummaryPanel.SHARE,
                enter = expandVertically() + fadeIn(),
                exit = shrinkVertically() + fadeOut()
            ) {
                ShareCardSection(
                    title = workoutTitle.ifBlank { L(workout.fullTitle) },
                    durationSeconds = durationSeconds,
                    photo = selectedImages.firstOrNull()
                )
            }
        }

        // Нижняя фиксированная кнопка «ГОТОВО»
        var finishing by remember { mutableStateOf(false) }
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .background(
                    Brush.verticalGradient(
                        listOf(
                            Color.Transparent,
                            Theme.tone(0xFF000000).copy(alpha = 0.95f),
                            Theme.tone(0xFF000000)
                        )
                    )
                )
                .navigationBarsPadding()
                .padding(horizontal = 16.dp, vertical = 20.dp)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(54.dp)
                    .pressable(enabled = !finishing) {
                        if (finishing || !WorkoutSessionManager.owns(workout, profile)) return@pressable
                        finishing = true
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        // Пост в ленту и карточки друзьям — до завершения: потом подходы сессии уже сброшены.
                        if (SocialService.isSignedIn && (publishToFeed || recipients.isNotEmpty())) {
                            val draft = feedDraft(
                                title = workoutTitle.ifBlank { L(workout.fullTitle) },
                                description = workoutDescription.trim(),
                                durationSeconds = durationSeconds,
                                effort = effortScore,
                                program = profile.programKind.title
                            )
                            if (publishToFeed) SocialService.enqueue(context, draft, selectedImages.toList())
                            val card = SocialChatWorkout(draft.title, draft.durationSeconds, draft.volumeKg, draft.sets, draft.effort, draft.workout)
                            recipients.sorted().forEach { SocialService.send(card, it) }
                        }
                        if (!publishToFeed) SocialService.finishTogether()
                        WorkoutSessionManager.finishWorkout(
                            profile = profile,
                            customDuration = durationSeconds,
                            effort = EffortScale.text(effortScore),
                            onUpdateProfile = onUpdateProfile
                        )
                        WorkoutSessionManager.showingSummary = false
                    }
                    .shadow(12.dp, CircleShape, ambientColor = Theme.ink.copy(alpha = 0.2f))
                    .clip(CircleShape)
                    .background(Theme.ink),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = L("ГОТОВО"),
                    color = Theme.canvas,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Black
                )
            }
        }
    }

    // Диалог редактирования продолжительности тренировки
    if (showingDurationPicker) {
        val maxMinutes = maxOf(240, durationSeconds / 60)
        var tempMinutes by remember { mutableIntStateOf((durationSeconds / 60).coerceAtLeast(1)) }

        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { showingDurationPicker = false },
            title = {
                Text(
                    text = "Время тренировки",
                    color = Theme.ink,
                    fontWeight = FontWeight.Bold
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text(
                        text = "Фактическая длительность: ${formatDurationRu(tempMinutes * 60)}",
                        color = Theme.ink.copy(alpha = 0.85f),
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Medium
                    )

                    Slider(
                        value = tempMinutes.toFloat(),
                        onValueChange = { tempMinutes = kotlin.math.round(it).toInt() },
                        valueRange = 1f..maxMinutes.toFloat(),
                        steps = maxMinutes - 2,
                        colors = SliderDefaults.colors(
                            thumbColor = Theme.accent,
                            activeTrackColor = Theme.accent
                        )
                    )
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        durationSeconds = tempMinutes * 60
                        showingDurationPicker = false
                    }
                ) {
                    Text("Применить", color = Theme.accent, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showingDurationPicker = false }) {
                    Text("Отмена", color = Theme.ink.copy(alpha = 0.6f))
                }
            },
            containerColor = Theme.tone(0xFF1C1C20)
        )
    }
}

private fun formatDurationRu(seconds: Int): String {
    val hours = seconds / 3600
    val mins = (seconds % 3600) / 60
    return if (hours > 0) {
        if (mins == 0) "${hours}ч" else "${hours}ч ${mins}м"
    } else {
        "${maxOf(1, mins)}м"
    }
}

/// Фото из галереи, уменьшенное при чтении до стороны не меньше `target` пикселей.
private fun decodeThumbnail(context: android.content.Context, uri: Uri, target: Int): android.graphics.Bitmap? = runCatching {
    val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
    context.contentResolver.openInputStream(uri)?.use { android.graphics.BitmapFactory.decodeStream(it, null, bounds) }
    var sample = 1
    // Ограничиваем длинную сторону панорам, даже если короткая уже меньше target.
    while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= target ||
        maxOf(bounds.outWidth, bounds.outHeight) / sample > target * 4) sample *= 2
    context.contentResolver.openInputStream(uri)?.use {
        android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
    }
}.getOrNull()

@Composable
private fun PhotoSourceTile(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
    large: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Column(
        modifier
            .then(if (large) Modifier.height(76.dp) else Modifier.size(80.dp))
            .pressable(onClick = onClick)
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.ink.copy(alpha = 0.07f)),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(icon, contentDescription = null, tint = Theme.ink.copy(alpha = 0.9f), modifier = Modifier.size(if (large) 24.dp else 20.dp))
        Text(title, color = Theme.ink.copy(alpha = if (large) 0.9f else 0.6f), fontSize = if (large) 14.sp else 11.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun PublishSection(checked: Boolean, onChange: (Boolean) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = "ЛЕНТА",
            color = Theme.ink.copy(alpha = 0.45f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(start = 4.dp)
        )
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(22.dp))
                .background(Theme.tone(0xFF161616))
                .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (SocialService.isSignedIn) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("Опубликовать в ленте STRAIN", color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    Text(
                        "Фото, время, объём и все подходы с весами. Друзья смогут поставить лайк и написать комментарий.",
                        color = Theme.ink.copy(alpha = 0.5f),
                        fontSize = 12.sp
                    )
                }
                androidx.compose.material3.Switch(
                    checked = checked,
                    onCheckedChange = onChange,
                    colors = androidx.compose.material3.SwitchDefaults.colors(checkedTrackColor = Theme.accent)
                )
            } else {
                Icon(Icons.Filled.PersonAdd, contentDescription = null, tint = Theme.accent)
                Spacer(Modifier.width(12.dp))
                Text(
                    "Создай профиль через аватар вверху главного экрана, чтобы публиковать тренировки в ленте.",
                    color = Theme.ink.copy(alpha = 0.6f),
                    fontSize = 13.sp
                )
            }
        }
    }
}

/// Друзья, которым тренировка уйдёт карточкой в личные сообщения.
@Composable
private fun FriendsSection(selected: Set<String>, onToggle: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = if (selected.isEmpty()) "ОТПРАВИТЬ ДРУГУ" else "ОТПРАВИТЬ ДРУГУ · ${selected.size}",
            color = Theme.ink.copy(alpha = 0.45f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(start = 4.dp)
        )
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(22.dp))
                .background(Theme.tone(0xFF161616))
                .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                "Отметь друзей — тренировка уйдёт им в переписку карточкой со всеми подходами.",
                color = Theme.ink.copy(alpha = 0.5f),
                fontSize = 12.sp
            )
            WorkoutRecipientsPicker(selected, onToggle)
        }
    }
}

/// Пост собирается до finishWorkout: после него менеджер сбрасывает подходы.
private fun feedDraft(title: String, description: String, durationSeconds: Int, effort: Int?, program: String): SocialPostDraft {
    val exercises = WorkoutSessionManager.exercises.mapNotNull { exercise ->
        val done = exercise.sets.filter { it.isDone && !it.countOnly }
        if (done.isEmpty()) null
        else SocialWorkout.Exercise(exercise.prescription.name, done.map { SocialWorkout.SetLine(it.reps, it.weight, it.isRecord) })
    }
    return SocialPostDraft(
        clientId = SocialService.newClientId(),
        createdAtMillis = System.currentTimeMillis(),
        title = title,
        description = description,
        durationSeconds = durationSeconds,
        volumeKg = WorkoutSessionManager.totalTonnage,
        sets = WorkoutSessionManager.totalCompletedSets,
        effort = effort,
        workout = SocialWorkout(program, exercises),
        // Тренировались вместе — пост выйдет «вместе с» напарником.
        together = SocialService.together.active?.id
    )
}

private enum class SummaryPanel { PHOTOS, EFFORT, NOTE, PUBLISH, FRIENDS, SHARE }

@Composable
private fun SummaryActionChip(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    active: Boolean,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .pressable(onClick = onClick)
            .clip(CircleShape)
            .background(if (active) Theme.accent.copy(alpha = 0.16f) else Theme.tone(0xFF161616))
            .border(
                1.dp,
                if (active) Theme.accent.copy(alpha = 0.5f) else Theme.ink.copy(alpha = 0.08f),
                CircleShape
            )
            .padding(horizontal = 13.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = if (active) Theme.accent else Theme.ink.copy(alpha = 0.72f),
            modifier = Modifier.size(15.dp)
        )
        Text(
            text = label,
            color = if (active) Theme.ink else Theme.ink.copy(alpha = 0.85f),
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1
        )
    }
}

@Composable
private fun SummaryHeroSection(
    profile: ProgramProfile,
    durationSeconds: Int,
    onEditDuration: () -> Unit
) {
    val tonnage = WorkoutSessionManager.totalTonnage
    val sets = WorkoutSessionManager.totalCompletedSets
    val records = WorkoutSessionManager.exercises.mapNotNull { ex ->
        val best = ex.sets.filter { it.isDone && it.isRecord }.maxByOrNull { it.weight } ?: return@mapNotNull null
        ex.prescription.name to best
    }
    val prevTonnage = remember(profile) { profile.lastWorkoutTonnage }
    val delta = prevTonnage?.takeIf { it > 0 && tonnage > 0 }?.let { tonnage - it }
    var revealed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(80)
        revealed = true
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161616))
            .border(1.dp, Theme.ink.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(
                Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .background(Theme.ink.copy(alpha = 0.08f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.EmojiEvents, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(22.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(L("Тренировка завершена!"), color = Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.Black)
                Text(
                    if (records.isNotEmpty()) L("Новых рекордов:") + " ${records.size}" else L("Отличная работа"),
                    color = if (records.isNotEmpty()) Theme.accent else Theme.ink.copy(alpha = 0.55f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                )
            }
            if (delta != null && kotlin.math.abs(delta) >= 50) {
                val sign = if (delta > 0) "+" else "−"
                Text(
                    text = "$sign${formatTonnage(kotlin.math.abs(delta))}",
                    color = if (delta > 0) Theme.accent else Theme.ink.copy(alpha = 0.6f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Theme.ink.copy(alpha = 0.08f))
                        .padding(horizontal = 10.dp, vertical = 5.dp)
                )
            }
        }

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SummaryMetricTile(
                label = L("ТОННАЖ"),
                value = if (!revealed) "0" else if (tonnage > 0) formatTonnage(tonnage) else "—",
                modifier = Modifier.weight(1f)
            )
            SummaryMetricTile(
                label = L("ПОДХОДЫ"),
                value = if (!revealed) "0" else "$sets",
                modifier = Modifier.weight(1f)
            )
            SummaryMetricTile(
                label = L("ВРЕМЯ"),
                value = if (!revealed) "00:00" else formatClock(durationSeconds),
                modifier = Modifier.weight(1f),
                editable = true,
                onClick = onEditDuration
            )
        }

        if (WorkoutSessionManager.isStale()) {
            Text(
                L("Время посчитано по последнему подходу"),
                color = Theme.ink.copy(alpha = 0.6f),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold
            )
        }

        if (records.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                records.take(3).forEach { (name, set) ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(Theme.ink.copy(alpha = 0.06f))
                            .padding(horizontal = 10.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            "PR",
                            color = Theme.canvas,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Black,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(Theme.accent)
                                .padding(horizontal = 6.dp, vertical = 2.dp)
                        )
                        Text(
                            name,
                            color = Theme.ink,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                        )
                        Text(
                            "${formatWeight(set.weight)} × ${set.reps}",
                            color = Theme.accent,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SummaryMetricTile(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    editable: Boolean = false,
    onClick: (() -> Unit)? = null
) {
    val base = modifier
        .let { if (onClick != null) it.pressable(onClick = onClick) else it }
        .clip(RoundedCornerShape(14.dp))
        .background(Theme.tone(0xFF1F1F22))
        .padding(vertical = 10.dp, horizontal = 8.dp)
    Column(
        base,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        RollingText(
            text = value,
            style = androidx.compose.ui.text.TextStyle(
                color = Theme.ink,
                fontSize = 15.sp,
                fontWeight = FontWeight.Black
            )
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            Text(label, color = Theme.ink.copy(alpha = 0.45f), fontSize = 10.sp, fontWeight = FontWeight.Bold)
            if (editable) {
                Icon(
                    imageVector = Icons.Filled.Edit,
                    contentDescription = null,
                    tint = Theme.ink.copy(alpha = 0.45f),
                    modifier = Modifier.size(10.dp)
                )
            }
        }
    }
}
