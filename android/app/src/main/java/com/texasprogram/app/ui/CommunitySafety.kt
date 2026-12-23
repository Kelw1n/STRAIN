package com.texasprogram.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.service.SocialService
import com.texasprogram.app.service.SocialException
import kotlinx.coroutines.launch

internal const val rules = "Публикуй только материалы, на которые у тебя есть права. Запрещены травля, угрозы, спам, чужие личные данные без согласия и незаконный контент. Нарушения могут привести к удалению публикации. Модерация и обращения по авторским правам — @kelw1n в STRAIN."

@Composable
internal fun CommunityConsent(accepted: Boolean, change: (Boolean) -> Unit) {
    var show by remember { mutableStateOf(false) }
    Column {
        Text(rules, color = Theme.textSecondary, fontSize = 14.sp)
        TextButton(onClick = { show = true }) { Text("Политика конфиденциальности", color = Theme.accent) }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(checked = accepted, onCheckedChange = change)
            Text("Согласен на обработку данных профиля и моих материалов для работы сообщества STRAIN", color = Theme.ink, fontSize = 14.sp)
        }
    }
    if (show) PolicyDialog { show = false }
}

@Composable
internal fun PolicyDialog(close: () -> Unit) {
    val context = LocalContext.current
    val policy = remember(context) { context.assets.open("privacy-ru.txt").bufferedReader().use { it.readText() } }
    AlertDialog(
        onDismissRequest = close, containerColor = Theme.dialog,
        title = { Text("Политика конфиденциальности", color = Theme.textPrimary) },
        text = { RawText(policy, modifier = Modifier.verticalScroll(rememberScrollState()), color = Theme.textPrimary) },
        confirmButton = { TextButton(onClick = close) { Text("Закрыть", color = Theme.accent) } }
    )
}

@Composable
internal fun ReportDialog(target: String, close: () -> Unit) {
    val scope = rememberCoroutineScope()
    var reason by remember(target) { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val clientId = remember(target) { SocialService.newClientId() }
    AlertDialog(onDismissRequest = { if (!busy) close() }, containerColor = Theme.dialog,
        title = { Text(if (sent) "Жалоба отправлена" else "Пожаловаться", color = Theme.ink) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                RawText(target, color = Theme.textSecondary)
                if (sent) Text("Ответ придёт в чат с @kelw1n.", color = Theme.ink)
                else {
                    Text("Модератор @kelw1n получит личное сообщение от твоего профиля. Укажи причину без личных данных. Содержимое переписки не пересылается.", color = Theme.ink)
                    if (SocialService.isSignedIn) OutlinedTextField(
                        value = reason, onValueChange = { reason = it.take(500) },
                        enabled = !busy, label = { Text("Причина") }, maxLines = 5
                    ) else Text("Для отправки войди в профиль сообщества.", color = Theme.accent)
                    error?.let { RawText(it, color = Theme.warning) }
                }
            }
        },
        confirmButton = {
            if (!sent && SocialService.isSignedIn) TextButton(enabled = !busy && reason.isNotBlank(), onClick = {
                busy = true
                error = null
                scope.launch {
                    try {
                        SocialService.reportContent(target, reason.trim(), clientId)
                        sent = true
                    } catch (e: SocialException) {
                        error = e.message
                    } finally { busy = false }
                }
            }) { Text(if (busy) "Отправка…" else "Отправить", color = Theme.accent) }
        },
        dismissButton = { TextButton(enabled = !busy, onClick = close) { Text("Закрыть", color = Theme.ink) } }
    )
}

@Composable
internal fun ProfileSafety(id: String, name: String) {
    var report by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    Row {
        TextButton(onClick = { report = true }) { Text("Пожаловаться", color = Theme.accent) }
        TextButton(onClick = { confirm = true }) { Text("Заблокировать", color = Theme.record) }
    }
    if (report) ReportDialog("Профиль @$name · $id") { report = false }
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false }, containerColor = Theme.dialog,
        title = { Text("Заблокировать @$name?", color = Theme.ink) },
        text = { Text("Профиль, публикации, комментарии и чат скроются на этом устройстве. Сервер продолжит принимать сообщения. Снять блокировку можно в настройках STRAIN.", color = Theme.ink) },
        confirmButton = { TextButton(onClick = {
            SocialService.setBlocked(id, name, true)
            confirm = false
        }) { Text("Заблокировать", color = Theme.record) } },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("Отмена", color = Theme.ink) } }
    )
}

@Composable
internal fun BlockedNotice(padding: PaddingValues, back: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(padding).padding(16.dp)) {
        SocialTopBar("Пользователь заблокирован", onBack = back)
        Text("Снять блокировку можно в настройках STRAIN.", color = Theme.textSecondary)
    }
}
