package com.texasprogram.app.ui

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import com.texasprogram.app.BuildConfig

@Composable
internal fun StoreInfoCard(modifier: Modifier) {
    val context = LocalContext.current
    var showPolicy by remember { mutableStateOf(false) }
    CardView(modifier) {
        SectionLabel("Версия")
        Text("STRAIN ${BuildConfig.VERSION_NAME} · RuStore", color = Theme.textSecondary, fontSize = 13.sp)
        Text("Обновления доступны в RuStore", color = Theme.textSecondary, fontSize = 13.sp)
        TextButton(onClick = { showPolicy = true }) {
            Text("Политика конфиденциальности", color = Theme.accent)
        }
    }
    if (showPolicy) {
        val policy = remember(context) {
            context.assets.open("privacy-ru.txt").bufferedReader().use { it.readText() }
        }
        AlertDialog(
            onDismissRequest = { showPolicy = false },
            title = { Text("Политика конфиденциальности", color = Theme.textPrimary) },
            text = { Text(policy, modifier = Modifier.verticalScroll(rememberScrollState()), color = Theme.textPrimary) },
            containerColor = Theme.dialog,
            confirmButton = {
                TextButton(onClick = { showPolicy = false }) { Text("Закрыть", color = Theme.accent) }
            }
        )
    }
}
